#!/usr/bin/env python3
"""rigtune - inspect and tune NVIDIA GPUs through the driver's NVML library.

Single file, standard library only. Linux and Windows. Writes need root/admin.

  rigtune list                                 one line per GPU
  rigtune show -g 0                            everything readable, with limits
  rigtune clocks -g 0                          clocks the driver will accept
  rigtune set -g 0 core=2960 core-offset=+475 mem=405
  rigtune set -g 0 -n power=90%                -n checks and prints, writes nothing
  rigtune apply rig.ini                        settings per GPU from a file
  rigtune reset [-g 0]                         back to driver defaults, fans untouched
  rigtune reset --fans                         ... and fans back to automatic
  rigtune reset --power 150 0 1 320            ... own power limits for GPU 0, 1, 2, 3:
                                               watts, 0 = stock, - = leave alone
  rigtune watch -i 2                           live table (--json for telemetry)
  rigtune fan-curve -g all 45:35 60:55 70:80   hold a curve until stopped
  rigtune fabric -g 0                          XBAR clock and voltage rails (read-only)
  rigtune xbar -g 0 ratio=0.60                 EXPERIMENTAL: preview a lower XBAR clock
  rigtune xbar -g 0 ratio=0.60 --test 30       ... try it for 30 seconds, then undo it
  rigtune voltage -g 0 offset=-5 --test 60     EXPERIMENTAL: 5 mV less core voltage, then undo
  rigtune health                               lost, passed-through or driverless GPUs

Choosing GPUs (-g): all | 0 | 0,2 | 1-3 | 2b:00.0 | GPU-<uuid> | "5070 Ti"

Settings:
  core=MHZ | LOW-HIGH | 0          lock the core clock;  0 = unlock
  core-offset=MHZ                  shift the voltage/frequency curve
  core-offset-delay=SECONDS        wait this long after the locks before raising core-offset
  xbar=RATIO | -MHZ | 0            EXPERIMENTAL: XBAR ratio (0.60), or clock offset (-300), 0 = factory;
                                   set after the core offset (after the delay too)
  voltage=MV | 0                   EXPERIMENTAL: core voltage offset in mV (-5), 0 = none; a voltage
                                   offset still on is cleared first, then XBAR back to factory,
                                   then the core offset; the new ones go on last
  mem=MHZ | LOW-HIGH | 0           lock the memory clock;  0 = unlock
  mem-offset=MHZ                   memory offset, in driver units
  power=WATTS | PERCENT% | 0       power limit;  0 = stock limit
  fan=PERCENT | 0                  every fan;  0 = automatic;  fan.0=PERCENT for one fan
  temp-target=CELSIUS              temperature the driver tries to hold
  persistence=on | off
  compute=default | exclusive | prohibited

A set that names any clock setting puts the other clock settings back to default
(core, core-offset, mem, mem-offset, xbar, voltage); power, fan, temp-target,
persistence and compute change only when named, so power=300 alone only sets power.

One value goes to every chosen GPU. Commas give one value per GPU, in GPU order,
and "-" leaves that GPU alone:  core=2960,3015,2960  core-offset=490,-,475

Profile file: one section per GPU selector, later sections win.
  [all]
  persistence = on
  [5070 Ti]
  core = 2960
  core-offset = +475
  core-offset-delay = 5
  mem = 405

Exit codes:
  0 fine   1 other failure   2 bad setting, nothing changed   3 GPU lost or needs a reset
  4 GPU in passthrough   5 driver missing or not working   6 needs root/administrator
"""
import argparse
import configparser
import ctypes as C
import ctypes.util
import json
import os
import re
import signal
import struct
import subprocess
import sys
import time

__version__ = "1.29"

# ---------------------------------------------------------------- driver layer

GRAPHICS, MEMORY = 0, 2                 # nvmlClockType_t
PSTATE_UNKNOWN = 32
ACOUSTIC_MIN, ACOUSTIC_CURRENT, ACOUSTIC_MAX = 4, 5, 6
NOT_SUPPORTED, NO_PERMISSION, NO_LIBRARY, NO_FUNCTION = 3, 4, 12, 13
GPU_LOST, RESET_REQUIRED, UNKNOWN = 15, 16, 999
NO_DRIVER = (9, NO_LIBRARY, 18)         # not loaded, library missing, version mismatch

EXIT_OK, EXIT_FAILED, EXIT_USAGE, EXIT_LOST = 0, 1, 2, 3
EXIT_PASSTHROUGH, EXIT_DRIVER, EXIT_DENIED = 4, 5, 6
COMPUTE = {"default": 0, "prohibited": 2, "exclusive": 3}
THROTTLE = {0x1: "idle", 0x4: "power-cap", 0x8: "hw-slowdown", 0x20: "thermal",
            0x40: "hw-thermal", 0x80: "power-brake", 0x200: "board-limit",
            0x400: "reliability"}


class DriverError(Exception):
    def __init__(self, call, code, text):
        self.code = code
        hint = " (run as root/administrator)" if code == NO_PERMISSION else ""
        super().__init__(f"{call}: {text}{hint}")


def exit_code(code):
    if code in (GPU_LOST, RESET_REQUIRED):
        return EXIT_LOST
    if code in NO_DRIVER:
        return EXIT_DRIVER
    return EXIT_DENIED if code == NO_PERMISSION else EXIT_FAILED


class SettingError(Exception):
    """A requested value is malformed or outside what the GPU accepts."""


class ClockOffset(C.Structure):
    _fields_ = [("version", C.c_uint), ("clock", C.c_uint), ("pstate", C.c_uint),
                ("mhz", C.c_int), ("low", C.c_int), ("high", C.c_int)]


class TemperatureReading(C.Structure):
    _fields_ = [("version", C.c_uint), ("sensor", C.c_uint), ("celsius", C.c_int)]


class PciAddress(C.Structure):
    _fields_ = [("legacy", C.c_char * 16), ("domain", C.c_uint), ("bus", C.c_uint),
                ("device", C.c_uint), ("ids", C.c_uint), ("subsystem", C.c_uint),
                ("text", C.c_char * 32)]


class MemoryUse(C.Structure):
    _fields_ = [("total", C.c_ulonglong), ("free", C.c_ulonglong), ("used", C.c_ulonglong)]


class Utilization(C.Structure):
    _fields_ = [("gpu", C.c_uint), ("memory", C.c_uint)]


def versioned(struct_type, **fields):
    """NVML structs carry their size plus a revision number in 'version'."""
    return struct_type(version=C.sizeof(struct_type) | (1 << 24), **fields)


class Driver:
    """Open NVML session. Use as a context manager."""

    def __init__(self, path=None):
        candidates = [path or os.environ.get("RIGTUNE_NVML")]
        if not candidates[0]:
            if os.name == "nt":
                root = os.environ.get("SystemRoot", r"C:\Windows")
                candidates = [os.path.join(root, "System32", "nvml.dll")]
            else:
                candidates = ["libnvidia-ml.so.1", ctypes.util.find_library("nvidia-ml")]
        self.lib = None
        self.seen = set()                       # NVML error codes met so far
        self.failed = {}                        # index -> DriverError, GPUs that won't open
        for name in filter(None, candidates):
            try:
                self.lib = C.CDLL(name)
                break
            except OSError:
                continue
        if self.lib is None:
            raise DriverError("load NVML", NO_LIBRARY, "NVIDIA driver library not found")

    def __enter__(self):
        self.call("Init_v2")
        return self

    def __exit__(self, *_):
        try:
            self.call("Shutdown")
        except DriverError:
            pass

    def call(self, name, *args):
        try:
            function = getattr(self.lib, "nvml" + name)
        except AttributeError:
            raise DriverError(name, NO_FUNCTION, "not offered by this driver") from None
        function.restype = C.c_int
        code = function(*args)
        if code:
            self.seen.add(code)
            describe = self.lib.nvmlErrorString
            describe.restype = C.c_char_p
            raise DriverError(name, code, (describe(code) or b"unknown error").decode())

    def fetch(self, name, *args, kind=C.c_uint, count=1):
        """Call a getter whose trailing parameters are 'count' output values."""
        out = [kind() for _ in range(count)]
        self.call(name, *args, *(C.byref(item) for item in out))
        values = [item.value if hasattr(item, "value") else item for item in out]
        return values[0] if count == 1 else tuple(values)

    def text(self, name, *args):
        buffer = C.create_string_buffer(96)
        self.call(name, *args, buffer, C.c_uint(96))
        return buffer.value.decode(errors="replace")

    def gpus(self):
        """Every GPU that opens. One dead card must not hide the others."""
        found = []
        for index in range(self.fetch("DeviceGetCount_v2")):
            try:
                found.append(Gpu(self, index))
            except DriverError as error:
                self.failed[index] = error
        self.found = found
        return found


def maybe(function, *args, default=None, **kwargs):
    """Read something optional: cards differ in what they expose."""
    try:
        return function(*args, **kwargs)
    except DriverError:
        return default


class Gpu:
    def __init__(self, driver, index):
        self.driver, self.index = driver, index
        self.handle = C.c_void_p()
        driver.call("DeviceGetHandleByIndex_v2", C.c_uint(index), C.byref(self.handle))
        self.name = driver.text("DeviceGetName", self.handle)
        self.uuid = driver.text("DeviceGetUUID", self.handle)
        address = PciAddress()
        driver.call("DeviceGetPciInfo_v3", self.handle, C.byref(address))
        self.bus = f"{address.bus:02x}:{address.device:02x}.0"
        self.pci = (address.domain, address.bus, address.device)

    def get(self, name, *args, **kwargs):
        return self.driver.fetch("DeviceGet" + name, self.handle, *args, **kwargs)

    def put(self, name, *args):
        self.driver.call("Device" + name, self.handle, *args)

    # -- clocks

    def clock(self, domain):
        return self.get("ClockInfo", C.c_uint(domain))

    def supported_memory_clocks(self):
        return self._clock_table("DeviceGetSupportedMemoryClocks")

    def supported_core_clocks(self, memory_mhz):
        return self._clock_table("DeviceGetSupportedGraphicsClocks", C.c_uint(memory_mhz))

    def _clock_table(self, name, *args):
        size = C.c_uint(1024)
        table = (C.c_uint * size.value)()
        self.driver.call(name, self.handle, *args, C.byref(size), table)
        return sorted(set(table[:size.value]))

    def pstates(self):
        table = (C.c_uint * 16)(*([PSTATE_UNKNOWN] * 16))
        self.put("GetSupportedPerformanceStates", table, C.c_uint(C.sizeof(table)))
        return [state for state in table if state < 16]

    def offsets(self, domain):
        """{pstate: (current, low, high)}; key None means the older global call."""
        found = {}
        for state in maybe(self.pstates, default=[]):
            query = versioned(ClockOffset, clock=domain, pstate=state)
            try:
                self.put("GetClockOffsets", C.byref(query))
            except DriverError:
                continue
            if query.low or query.high:
                found[state] = (query.mhz, query.low, query.high)
        if not found:
            prefix = "GpcClk" if domain == GRAPHICS else "MemClk"
            now = maybe(self.get, prefix + "VfOffset", kind=C.c_int)
            if now is not None:
                low, high = maybe(self.get, prefix + "MinMaxVfOffset", kind=C.c_int,
                                  count=2, default=(None, None))
                found[None] = (now, low, high)
        return found

    def set_offset(self, domain, state, mhz):
        if state is None:
            prefix = "GpcClk" if domain == GRAPHICS else "MemClk"
            self.put(f"Set{prefix}VfOffset", C.c_int(mhz))
        else:
            change = versioned(ClockOffset, clock=domain, pstate=state, mhz=mhz)
            self.put("SetClockOffsets", C.byref(change))

    # -- power, heat, fans

    def temperature(self):
        reading = versioned(TemperatureReading, sensor=0)
        try:
            self.put("GetTemperatureV", C.byref(reading))
            return reading.celsius
        except DriverError:
            return self.get("Temperature", C.c_uint(0))

    def power_range(self):
        low, high = self.get("PowerManagementLimitConstraints", count=2)
        return low / 1000, high / 1000

    def fan_count(self):
        return maybe(self.get, "NumFans", default=0)

    def fan_range(self):
        return maybe(self.get, "MinMaxFanSpeed", count=2, default=(0, 100))

    def fan_auto(self, fan):
        self.put("SetDefaultFanSpeed_v2", C.c_uint(fan))

    def fan_fixed(self, fan, percent):
        self.put("SetFanSpeed_v2", C.c_uint(fan), C.c_uint(percent))

    # -- summaries

    def sample(self):
        """Fast-changing readings; None where the card does not report one."""
        state = maybe(self.get, "PerformanceState")
        offsets = {}
        for key, domain in (("core", GRAPHICS), ("mem", MEMORY)):
            table = self.offsets(domain)
            entry = table.get(state) or table.get(None)
            offsets[key] = entry[0] if entry else None
        milliwatts = maybe(self.get, "PowerUsage")
        limit = maybe(self.get, "PowerManagementLimit")
        load = maybe(self.get, "UtilizationRates", kind=Utilization)
        reasons = maybe(self.get, "CurrentClocksEventReasons", kind=C.c_ulonglong)
        if reasons is None:
            reasons = maybe(self.get, "CurrentClocksThrottleReasons", kind=C.c_ulonglong)
        return {
            "index": self.index, "bus": self.bus, "name": self.name, "uuid": self.uuid,
            "temp_c": maybe(self.temperature),
            "fan_pct": [maybe(self.get, "FanSpeed_v2", C.c_uint(f))
                        for f in range(self.fan_count())],
            "power_w": None if milliwatts is None else round(milliwatts / 1000, 1),
            "power_limit_w": None if limit is None else round(limit / 1000, 1),
            "core_mhz": maybe(self.clock, GRAPHICS), "core_offset_mhz": offsets["core"],
            "mem_mhz": maybe(self.clock, MEMORY), "mem_offset_mhz": offsets["mem"],
            "load_pct": load.gpu if load else None, "pstate": state,
            "limited_by": None if reasons is None else
                          [text for bit, text in THROTTLE.items() if reasons & bit],
        }

    def details(self):
        """sample() plus limits and slower-changing state."""
        info = self.sample()
        memory = maybe(self.get, "MemoryInfo", kind=MemoryUse)
        span = maybe(self.power_range)
        default = maybe(self.get, "PowerManagementDefaultLimit")
        policy = [maybe(self.get, "FanControlPolicy_v2", C.c_uint(f))
                  for f in range(self.fan_count())]
        energy = maybe(self.get, "TotalEnergyConsumption", kind=C.c_ulonglong)
        info.update({
            "vram_mib": memory and {"used": memory.used >> 20, "total": memory.total >> 20},
            "power_range_w": span, "power_default_w": default and default / 1000,
            "energy_kwh_since_driver_load": energy and round(energy / 3.6e9, 3),
            "fan_mode": [{0: "auto", 1: "manual"}.get(p) for p in policy],
            "fan_range_pct": self.fan_range() if policy else None,
            "temp_target_c": maybe(self.get, "TemperatureThreshold",
                                   C.c_uint(ACOUSTIC_CURRENT)),
            "core_max_mhz": maybe(self.get, "MaxClockInfo", C.c_uint(GRAPHICS)),
            "core_offsets": label_offsets(self.offsets(GRAPHICS)),
            "mem_offsets": label_offsets(self.offsets(MEMORY)),
            "pcie": {"gen": maybe(self.get, "CurrPcieLinkGeneration"),
                     "width": maybe(self.get, "CurrPcieLinkWidth")},
            "persistence": {0: "off", 1: "on"}.get(maybe(self.get, "PersistenceMode")),
            "compute": {v: k for k, v in COMPUTE.items()}.get(maybe(self.get, "ComputeMode")),
        })
        return info


def label_offsets(table):
    return {"all" if state is None else f"P{state}": {"now": now, "min": low, "max": high}
            for state, (now, low, high) in table.items()}


# ------------------------------------------------------------ choosing the GPUs

def select(gpus, expression):
    chosen = []
    for token in (part.strip() for part in expression.split(",")):
        lowered = token.lower()
        span = re.fullmatch(r"(\d{1,2})-(\d{1,2})", token)
        if lowered == "all":
            hits = gpus
        elif re.fullmatch(r"\d{1,2}", token):       # short numbers are only ever indexes
            hits = [g for g in gpus if g.index == int(token)]
        elif span:
            wanted = range(int(span[1]), int(span[2]) + 1)
            hits = [g for g in gpus if g.index in wanted]
            if not wanted or len(hits) != len(wanted):
                hits = []
        elif ":" in token:
            hits = [g for g in gpus if lowered.endswith(g.bus)]
        elif lowered.startswith("gpu-"):
            hits = [g for g in gpus if g.uuid.lower().startswith(lowered)]
        else:
            hits = [g for g in gpus if lowered and lowered in g.name.lower()]
        if not hits:
            raise SettingError(f"no GPU matches '{token}'")
        chosen += [g for g in hits if g not in chosen]
    return sorted(chosen, key=lambda g: g.index)


def asks_for(expression, index):
    """Whether -g names this index, directly or through 'all' or a range."""
    for token in (part.strip().lower() for part in expression.split(",")):
        span = re.fullmatch(r"(\d{1,2})(?:-(\d{1,2}))?", token)
        if token == "all" or span and int(span[1]) <= index <= int(span[2] or span[1]):
            return True
    return False


# ------------------------------------------------- turning settings into writes

class Step:
    """One driver write. 'check' reads the result back when NVML allows it."""

    def __init__(self, text, write, check=None):
        self.text, self.write, self.check = text, write, check
        self.settle = 0                 # seconds to wait before the next write
        self.unlocks = None             # "core" or "memory" if this step releases a lock
        self.late = False               # first step that core-offset-delay holds back


def whole(text, what):
    if not re.fullmatch(r"[+-]?\d+", text):
        raise SettingError(f"{what}: '{text}' is not a whole number")
    return int(text)


def within(value, low, high, what, unit, force):
    if not force and low is not None and high is not None and not low <= value <= high:
        raise SettingError(f"{what}: {value:g} {unit} is outside {low:g}..{high:g} {unit}")


KNOWN = {"core", "core-offset", "core-offset-delay", "mem", "mem-offset", "power", "fan", "temp-target",
         "persistence", "compute", "xbar", "voltage"}


def parse_settings(pairs):
    settings = {}
    for pair in pairs:
        key, equals, value = pair.partition("=")
        key, value = key.strip().lower(), value.strip().lower()
        if not equals or not value:
            raise SettingError(f"'{pair}' should look like name=value")
        if key not in KNOWN and not re.fullmatch(r"fan\.\d+", key):
            raise SettingError(f"unknown setting '{key}' (known: {', '.join(sorted(KNOWN))}, fan.N)")
        settings[key] = value
    return settings


def zero_is_stock(key, value):
    """0 means stock everywhere. The words auto and default still work too."""
    if not re.fullmatch(r"[+-]?0+%?", value):
        return value
    if key in ("core", "mem") or key.split(".")[0] == "fan":
        return "auto"
    return "default" if key == "power" else value


def per_gpu(gpus, expression, settings):
    """{GPU index: its settings}, splitting comma lists over the GPUs 'expression' picks.

    A list must have exactly one entry per GPU. A lost GPU still takes up its
    place, so the values after it never slide onto the wrong card.
    """
    lost = [i for i in gpus[0].driver.failed if asks_for(expression, i)]
    places = sorted([gpu.index for gpu in gpus] + lost)
    shares = {index: {} for index in places}
    for key, value in settings.items():
        values = [part.strip() for part in value.split(",")]
        if len(values) == 1:
            values *= len(places)
        elif len(values) != len(places):
            raise SettingError(f"{key}: {len(values)} values for {len(places)} GPU(s) "
                               f"({', '.join(map(str, places))}) - nothing was changed")
        elif "" in values:
            raise SettingError(f"{key}: empty value in '{value}'; use - to leave a GPU alone "
                               "- nothing was changed")
        for index, one in zip(places, values):
            if one != "-":
                shares[index][key] = zero_is_stock(key, one)
    return {gpu.index: shares[gpu.index] for gpu in gpus}


SETTLE = 1.0


def lock_step(gpu, domain, value, force):
    word, call = (("core", "GpuLockedClocks") if domain == GRAPHICS
                  else ("mem", "MemoryLockedClocks"))
    if value == "auto":
        step = Step(f"{word} clock unlocked", lambda: gpu.put("Reset" + call))
        step.unlocks = "core" if domain == GRAPHICS else "memory"
        return step
    ends = [whole(part, word) for part in value.split("-", 1)]
    low, high = ends[0], ends[-1]
    if low <= 0 or low > high:
        raise SettingError(f"{word}: '{value}' is not a valid clock or LOW-HIGH range")
    if not force:
        if domain == MEMORY:
            table = maybe(gpu.supported_memory_clocks)
            wrong = [mhz for mhz in (low, high) if table and mhz not in table]
            if wrong:
                raise SettingError(f"mem: driver does not list {wrong[0]} MHz "
                                   f"(choices: {', '.join(map(str, table))})")
        else:
            within(high, 0, maybe(gpu.get, "MaxClockInfo", C.c_uint(GRAPHICS)), word, "MHz", force)
    shown = f"{low} MHz" if low == high else f"{low}-{high} MHz"
    return Step(f"{word} clock locked to {shown}",
                lambda: gpu.put("Set" + call, C.c_uint(low), C.c_uint(high)))


def offset_steps(gpu, domain, value, force):
    """Returns (steps, raises) - 'raises' is true if any p-state's offset goes up."""
    word = "core-offset" if domain == GRAPHICS else "mem-offset"
    mhz = whole(value, word)
    table = gpu.offsets(domain)
    if not table:
        raise SettingError(f"{word}: this GPU or driver does not support offsets")
    steps = []
    # Locking memory to 405/810 moves the card out of P0, so cover every p-state.
    for state, (_, low, high) in table.items():
        label = "" if state is None else f" P{state}"
        within(mhz, low, high, word + label, "MHz", force)
        steps.append(Step(
            f"{word}{label} {mhz:+d} MHz",
            lambda state=state: gpu.set_offset(domain, state, mhz),
            lambda state=state: gpu.offsets(domain)[state][0] == mhz))
    return steps, any(mhz > now for now, _, _ in table.values())


def clock_steps(gpu, domain, lock, offset, force):
    """Order lock and offset so no in-between state is harsher than both ends.

    A higher offset means less voltage at a given clock. When it goes up, lock
    first; when it goes down (or the lock is being released), offset first.
    """
    locks = [lock_step(gpu, domain, lock, force)] if lock else []
    if offset is None:
        return locks
    offsets, raises = offset_steps(gpu, domain, offset, force)
    first, second = ((locks, offsets) if raises and lock != "auto" else (offsets, locks))
    offsets[0].late = domain == GRAPHICS and raises and offsets is second
    if first and second:
        first[-1].settle = SETTLE       # let the clock really move before the next change
    return first + second


def active_offset(gpu, domain=GRAPHICS):
    return max((entry[0] for entry in gpu.offsets(domain).values()), default=0)


def memory_steps(gpu, lock, offset, force):
    """Never move or release the memory lock with a raised memory offset on.

    The offset comes off first and goes on last. It returns by itself only when
    memory ends up locked again; after mem=0 it has to be asked for.
    """
    if not lock:
        return clock_steps(gpu, MEMORY, None, offset, force)
    now = active_offset(gpu, MEMORY)
    target = whole(offset, "mem-offset") if offset is not None else 0 if lock == "auto" else now
    groups = []
    if now > 0:
        groups.append(offset_steps(gpu, MEMORY, "0", force)[0])
        if offset is None and not target:
            groups[0][-1].text += "  (staying off: memory is being unlocked)"
    groups.append([lock_step(gpu, MEMORY, lock, force)])
    if target or (offset is not None and now <= 0):
        groups.append(offset_steps(gpu, MEMORY, str(target), force)[0])
    for group in groups[:-1]:
        group[-1].settle = SETTLE
    return [step for group in groups for step in group]


def changes_memory(settings):
    return "mem" in settings or "mem-offset" in settings


def all_clock_steps(gpu, settings, force):
    """Core offset off, core lock on, memory, core offset on. The reverse of reset.

    A memory change can move the card to another performance state, and the core
    can jump during that switch. So it happens with no core offset and with the
    core already locked. A core lock being released comes off last instead.
    After mem=0 the old core offset stays off unless a new one was given.
    """
    lock, offset = settings.get("core"), settings.get("core-offset")
    memory = memory_steps(gpu, settings.get("mem"), settings.get("mem-offset"), force)
    if not memory:
        return clock_steps(gpu, GRAPHICS, lock, offset, force)
    now = active_offset(gpu)
    groups = []
    if now > 0:
        groups.append(offset_steps(gpu, GRAPHICS, "0", force)[0])
    target = (whole(offset, "core-offset") if offset is not None
              else 0 if settings.get("mem") == "auto" or now <= 0 else now)
    if now > 0 and offset is None and not target:
        groups[0][-1].text += "  (staying off: memory is being unlocked)"
    held = [lock_step(gpu, GRAPHICS, lock, force)] if lock else []
    if held and lock != "auto":
        groups.append(held)
    groups.append(memory)
    if target or (offset is not None and now <= 0):
        groups.append(offset_steps(gpu, GRAPHICS, str(target), force)[0])
        groups[-1][0].late = target > 0
    if lock == "auto":
        groups.append(held)
    for group in groups[:-1]:
        group[-1].settle = SETTLE
    return [step for group in groups for step in group]


def guard_offset(gpu, settings):
    """Refuse a raised core offset with no clock lock.

    Without a lock the card boosts to its top clock at far too little voltage,
    which can hang it until a reset. NVML cannot say whether a lock is active,
    so the lock has to come in the same command.
    """
    lock, offset = settings.get("core"), settings.get("core-offset")
    now = active_offset(gpu)
    after = whole(offset, "core-offset") if offset is not None else now
    if settings.get("mem") == "auto" and offset is None:
        after = 0
    if lock == "auto" and after > 0:
        raise SettingError(f"core=0 would leave a {after:+d} MHz offset with no clock lock, "
                           "which can hang the GPU; add core-offset=0 (or use --force)")
    undervolt = low_voltage(gpu) if lock == "auto" or changes_memory(settings) else 0
    if undervolt:
        raise SettingError(f"a {undervolt:+g} mV core voltage offset is on, so unlocking the core or "
                           "changing memory can hang the GPU; stop the miner and run "
                           f"'rigtune voltage -g {gpu.index} reset' first (or use --force)")
    dropping = settings.get("mem") == "auto" and offset is None     # offset will stay off
    if lock is None and changes_memory(settings) and now > 0 and not dropping:
        raise SettingError(f"changing memory while a {now:+d} MHz core offset is active can throw "
                           "the core past its limit and hang the GPU; add core=MHZ to the same "
                           "command (or use --force)")
    if lock is None and offset is not None and after > max(now, 0):
        raise SettingError(f"core-offset={after:+d} needs a clock lock or it can hang the GPU; "
                           "add core=MHZ to the same command (or use --force)")


def fan_steps(gpu, settings, force):
    count = gpu.fan_count()
    wanted = {}
    if "fan" in settings:
        if not count:
            raise SettingError("fan: this GPU reports no controllable fans")
        wanted = {fan: settings["fan"] for fan in range(count)}
    for key, value in settings.items():
        if key.startswith("fan."):
            fan = int(key[4:])
            if fan >= count:
                raise SettingError(f"{key}: this GPU has {count} fan(s), numbered from 0")
            wanted[fan] = value
    steps = []
    for fan, value in sorted(wanted.items()):
        if value == "auto":
            steps.append(Step(f"fan {fan} automatic", lambda fan=fan: gpu.fan_auto(fan)))
            continue
        percent = whole(value.rstrip("%"), "fan")
        within(percent, 0, 100, "fan", "%", False)
        within(percent, *gpu.fan_range(), "fan", "%", force)
        steps.append(Step(
            f"fan {fan} fixed at {percent}%",
            lambda fan=fan, percent=percent: gpu.fan_fixed(fan, percent),
            lambda fan=fan, percent=percent:
                gpu.get("TargetFanSpeed", C.c_uint(fan)) == percent))
    return steps


def power_step(gpu, value, force):
    default = gpu.get("PowerManagementDefaultLimit") / 1000
    try:
        if value == "default":
            watts = default
        elif value.endswith("%"):
            watts = round(default * float(value[:-1]) / 100)
        else:
            watts = float(value.rstrip("w"))
    except ValueError:
        raise SettingError(f"power: '{value}' is not watts, a percentage or 0 for stock") from None
    if not 0 < watts < 5000:
        raise SettingError(f"power: '{value}' is not a sensible limit")
    within(watts, *maybe(gpu.power_range, default=(None, None)), "power", "W", force)
    milliwatts = round(watts * 1000)
    return Step(f"power limit {watts:g} W",
                lambda: gpu.put("SetPowerManagementLimit", C.c_uint(milliwatts)),
                lambda: gpu.get("PowerManagementLimit") == milliwatts)


LONGEST_DELAY = 600


def offset_delay(settings):
    delay = whole(settings.get("core-offset-delay", "0"), "core-offset-delay")
    within(delay, 0, LONGEST_DELAY, "core-offset-delay", "seconds", False)
    return delay


def split_late(gpu, settings, steps, force):
    """(steps now, steps after core-offset-delay). The second part is often empty.

    The core lock is sent again right before the offset: a stop script may have
    released it during the wait, and an offset with no lock can hang the GPU.
    """
    cut = next((i for i, step in enumerate(steps) if step.late), None)
    if cut is None or not offset_delay(settings):
        return steps, []
    now, late = steps[:cut], steps[cut:]
    if now:
        now[-1].settle = 0                      # the delay takes its place
    if settings.get("core", "auto") != "auto":
        again = lock_step(gpu, GRAPHICS, settings["core"], force)
        again.text += "  (again, before the offset)"
        again.settle = SETTLE
        late = [again] + late
    return now, late


def private_step(gpu, kind, text):
    """XBAR ratio / XBAR offset / core voltage offset (text None = factory) through the private interface."""
    label = {"ratio": "XBAR ratio", "offset": "XBAR clock offset", "voltage": "core voltage offset"}[kind]

    def write():
        try:
            with PrivateSession(gpu) as session:
                control = PrivateControl(session)
                value = control.parse(kind, "0" if text is None else text)
                # Less voltage goes in small steps, so a hang shows how far it got.
                while kind == "voltage" and control.values[kind] - value > VOLTAGE_STEP:
                    control.put(kind, control.values[kind] - VOLTAGE_STEP)
                    time.sleep(VOLTAGE_WAIT)
                control.put(kind, value)        # reads back, or raises
        except (LayoutError, SettingError, OSError, ImportError) as error:
            raise DriverError(label, 0, str(error)) from None
    return Step(f"{label} {'factory' if text is None else text}", write, lambda: True)


def xbar_clear_step(gpu):
    """XBAR ratio and clock offset back to factory before a new apply. Never fatal: a card without XBAR control just skips it."""
    def write():
        try:
            with PrivateSession(gpu) as session:
                control = PrivateControl(session)
                for kind in ("ratio", "offset"):
                    if kind in control.factory:
                        control.put(kind, control.factory[kind])
        except (LayoutError, SettingError, DriverError, OSError, ImportError) as error:
            print(f"  skipped    xbar clear: {error}")
    return Step("XBAR back to factory", write, lambda: True)


def xbar_request(text):
    """('ratio' | 'offset', value text or None for factory) from xbar=..."""
    if text in ("reset", "factory", "default") or re.fullmatch(r"0*\.?0*", text):
        return "ratio", None
    match = re.fullmatch(r"(-\d+)(?:mhz)?", text)
    if match:
        return "offset", match.group(1)
    try:
        float(text)
    except ValueError:
        raise SettingError(f"xbar: '{text}' is not a ratio (0.60), a clock offset (-300) or 0") from None
    return "ratio", text


CLOCK_KEYS = {"core", "core-offset", "mem", "mem-offset", "xbar", "voltage"}


def private_steps(gpu, settings, force=False):
    """(first steps, last steps). First, in this order: a core voltage offset still on goes off, XBAR goes back to factory,
    a core offset still on goes off. Then the clocks, then the new XBAR and the new voltage offset"""
    first, last = [], []
    if not CLOCK_KEYS & set(settings):
        return first, last                      # power, fan ... only: the clocks are left alone
    xbar = xbar_request(settings["xbar"]) if "xbar" in settings else ("ratio", None)
    asked = xbar[1] is not None                 # xbar=0 / voltage=0 only clear, and the clear is always done
    volts = 0.0
    if "voltage" in settings:
        try:
            volts = float(settings["voltage"])
        except ValueError:
            raise SettingError(f"voltage: '{settings['voltage']}' is not a number of mV") from None
    asked = asked or bool(volts)
    version = gpu.driver.text("SystemGetDriverVersion")
    private = branch_ok(version)
    if asked and not private:
        raise SettingError(f"xbar / voltage: driver {version} is too old, needs {OLDEST_BRANCH} or newer")
    if private:                                 # always: whatever an earlier apply or a miner left on
        now = low_voltage(gpu)
        if now:
            first.append(voltage_reset_step(gpu, now))
        first.append(xbar_clear_step(gpu))
    if active_offset(gpu) > 0:
        first.extend(offset_steps(gpu, GRAPHICS, "0", force)[0])
    for step in first:
        step.settle = SETTLE
    if xbar[1] is not None:
        last.append(private_step(gpu, *xbar))
    if volts:
        last.append(private_step(gpu, "voltage", settings["voltage"]))
    for step in last[:-1]:
        step.settle = SETTLE
    return first, last


def plan(gpu, settings, force=False):
    """Validate every setting for one GPU, then return its ordered writes."""
    steps = []
    offset_delay(settings)
    before, after = private_steps(gpu, settings, force)
    steps += before
    if not force:
        guard_offset(gpu, settings)
    if "persistence" in settings:
        value = settings["persistence"]
        if value not in ("on", "off"):
            raise SettingError("persistence: use on or off")
        flag = int(value == "on")
        steps.append(Step(f"persistence {value}",
                          lambda: gpu.put("SetPersistenceMode", C.c_uint(flag)),
                          lambda: gpu.get("PersistenceMode") == flag))
    if "compute" in settings:
        if settings["compute"] not in COMPUTE:
            raise SettingError(f"compute: use {', '.join(COMPUTE)}")
        mode = COMPUTE[settings["compute"]]
        steps.append(Step(f"compute mode {settings['compute']}",
                          lambda: gpu.put("SetComputeMode", C.c_uint(mode)),
                          lambda: gpu.get("ComputeMode") == mode))
    if "power" in settings:
        steps.append(power_step(gpu, settings["power"], force))
    if "temp-target" in settings:
        celsius = whole(settings["temp-target"], "temp-target")
        low = maybe(gpu.get, "TemperatureThreshold", C.c_uint(ACOUSTIC_MIN))
        high = maybe(gpu.get, "TemperatureThreshold", C.c_uint(ACOUSTIC_MAX))
        within(celsius, low, high, "temp-target", "C", force)
        steps.append(Step(f"temperature target {celsius} C",
                          lambda: gpu.put("SetTemperatureThreshold", C.c_uint(ACOUSTIC_CURRENT),
                                          C.byref(C.c_int(celsius))),
                          lambda: gpu.get("TemperatureThreshold",
                                          C.c_uint(ACOUSTIC_CURRENT)) == celsius))
    # Cooling goes before clocks so a hotter profile never starts with slow fans.
    steps += fan_steps(gpu, settings, force)
    clocks = all_clock_steps(gpu, settings, force)
    if clocks and after:
        clocks[-1].settle = SETTLE
    steps += clocks + after
    return steps


def reset_power(gpu, wanted):
    """(steps, ok) for 'default', 'keep' or watts. A bad value never blocks the reset."""
    if wanted == "keep":
        print(f"GPU {gpu.index}: power limit left alone, as asked", file=sys.stderr)
        return [], True
    if wanted != "default":
        try:
            return [power_step(gpu, wanted, False)], True
        except (SettingError, DriverError) as error:
            print(f"GPU {gpu.index}: power limit left alone: {error}", file=sys.stderr)
            return [], False
    default = maybe(gpu.get, "PowerManagementDefaultLimit")
    low, high = maybe(gpu.power_range, default=(None, None))
    if default and (low is None or low <= default / 1000 <= high):
        return [power_step(gpu, "default", True)], True
    # Never write a default that makes no sense.
    why = f"{default / 1000:g} W is outside {low:g}..{high:g} W" if default else "not reported"
    print(f"GPU {gpu.index}: power limit left alone, stock value {why}", file=sys.stderr)
    return [], True


def power_choice(values, index):
    """What --power asks for on this GPU: one per GPU number, the last one carries on."""
    if not values:
        return "default"
    value = values[min(index, len(values) - 1)]
    # 1 is what older stop scripts pass for "leave alone"; no card has a 1 W limit.
    return {"0": "default", "-": "keep", "1": "keep", "stock": "default", "skip": "keep"}.get(value, value)


def reset_steps(gpu, fans=False, power=()):
    """Core offset, memory offset, memory lock, core lock - in that order.

    The core offset matters most, so it goes first. The core lock goes last: it
    is what stops the core jumping while memory changes performance state.
    """
    groups = [offset_steps(gpu, domain, "0", True)[0]
              for domain in (GRAPHICS, MEMORY) if gpu.offsets(domain)]
    groups += [[lock_step(gpu, domain, "auto", True)] for domain in (MEMORY, GRAPHICS)]
    for group in groups[:-1]:
        group[-1].settle = SETTLE
    # An undervolt is as risky as a high offset. Undoing it only adds voltage back.
    now = low_voltage(gpu)
    if now:
        groups.insert(0, [voltage_reset_step(gpu, now)])
    steps = [step for group in groups for step in group]
    steps += power
    if fans and gpu.fan_count():
        steps += fan_steps(gpu, {"fan": "auto"}, True)
    return steps


def execute(gpu, steps, dry_run=False, keep_going=False):
    """Run the writes. Stops this GPU at the first failure unless keep_going."""
    ok = True
    print(f"GPU {gpu.index} {gpu.bus} {gpu.name}")
    for position, step in enumerate(steps):
        if dry_run:
            print(f"  would set  {step.text}")
            continue
        if step.unlocks and not ok and (active_offset(gpu) > 0 or step.unlocks == "memory"
                                        and active_offset(gpu, MEMORY) > 0 or low_voltage(gpu)):
            print(f"  KEPT       {step.unlocks} clock lock: an offset could not be cleared, "
                  "and unlocking now could hang the GPU")
            continue
        try:
            step.write()
            if step.check is None:
                status = "accepted "
            else:
                verdict = maybe(step.check)
                status = {True: "verified ", None: "accepted ", False: "MISMATCH "}[verdict]
                ok = ok and verdict is not False
            print(f"  {status}  {step.text}", flush=True)
            time.sleep(step.settle)
        except DriverError as error:
            if keep_going and error.code in (NOT_SUPPORTED, NO_FUNCTION):
                print(f"  skipped    {step.text}: not supported")
                continue
            ok = False
            print(f"  FAILED     {step.text}: {error}")
            if not keep_going:
                left = len(steps) - position - 1
                if left:
                    print(f"  stopped    {left} later change(s) not attempted")
                break
    return ok


# ------------------------------------------------------- private driver interface

# NVML has no XBAR or voltage-rail calls. The driver does, through /dev/nvidiactl,
# but NVIDIA publishes neither the command numbers nor the layouts below. They come
# from interoperability work by LACT PR #1158, pantsoftime/LACT and nvoc (all MIT),
# checked there on an RTX 5090 with drivers 610, 615 and 620. Every block is
# checked before it is decoded. The only private writes are the XBAR ratio, the XBAR
# clock offset and the core voltage offset, used by 'xbar', 'voltage' and 'reset'.
# None of them can go above stock.

DOMAINS_INFO, DOMAINS_CONTROL = (0x20809019, 0x3030), (0x2080901B, 0x083C)
RELATIONS_INFO, RELATIONS_CONTROL = (0x20809081, 0x1518), (0x20809083, 0x0C18)
TOPOLOGY_INFO, TOPOLOGY_STATUS = (0x2080907D, 0x5F14), (0x2080907E, 0x002C)
RAILS_INFO, RAILS_STATUS = (0x2080B201, 0x098C), (0x2080B202, 0x0D20)
RAILS_CONTROL = (0x2080B213, 0x040C)
SENSORS_INFO, SENSORS_STATUS = (0x208090A0, 0x06A8), (0x208090A1, 0x040C)
MEASURE_CLOCK = 0x20809006
SET_DOMAINS, SET_RELATIONS = 0x2080D01C, 0x2080D084

OLDEST_BRANCH = 595                             # older drivers are refused
CHECKED_BRANCHES = ("610", "615", "620")        # others work too, with a note and a trial write
DOMAIN_NAMES = {0x1: "core", 0x2: "xbar", 0x4: "sys", 0x10: "memory", 0x100000: "video"}
RAIL_NAMES = ("NVVDD core", "MSVDD fabric")
BLACKWELL_DOMAIN, OLDER_DOMAIN, KNOWN_RAIL = 0x10, 0x0B, 5


def branch_ok(version):
    major = version.split(".")[0]
    return major.isdigit() and int(major) >= OLDEST_BRANCH


def branch_note(version):
    """What to say about a driver that is accepted but not one the layouts were checked on."""
    if version.split(".")[0] in CHECKED_BRANCHES:
        return None
    return (f"driver {version}: layouts were checked on {', '.join(CHECKED_BRANCHES)}, "
            "not on this one")


class LayoutError(Exception):
    """The driver answered, but not in the shape this file understands."""


class PrivateSession:
    """One resource-manager client on one GPU, limited to the commands above."""

    def __init__(self, gpu):
        try:
            import fcntl                         # Linux only, so not at the top
        except ImportError:
            raise ImportError("rigtune can only reach XBAR and voltages on Linux") from None
        self._ioctl = fcntl.ioctl
        self.version = gpu.driver.text("SystemGetDriverVersion")
        self.files, self.client = [], 0
        try:
            control = self._open("/dev/nvidiactl")
            self.client = self._create(0, 0x0000, b"")
            device, subdevice = self._locate(gpu.pci)
            node = self._open(f"/dev/nvidia{gpu.get('MinorNumber')}")
            self._ioctl(node, self._request(201, 4), bytearray(struct.pack("i", control)))
            parent = self._create(self.client, 0x0080, struct.pack("<I52x", device))
            self.target = self._create(parent, 0x2080, struct.pack("<I", subdevice))
        except BaseException:
            self.close()
            raise

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    def _open(self, path):
        self.files.append(os.open(path, os.O_RDWR | os.O_CLOEXEC))
        return self.files[-1]

    @staticmethod
    def _request(number, size):
        return 3 << 30 | size << 16 | ord("F") << 8 | number      # _IOWR('F', number, size)

    def close(self):
        if self.client:                          # frees the objects created under it
            try:
                self._ioctl(self.files[0], self._request(0x29, 16),
                            bytearray(struct.pack("<4I", self.client, 0, self.client, 0)))
            except OSError:
                pass
            self.client = 0
        while self.files:
            os.close(self.files.pop())

    def _create(self, parent, kind, payload):
        block = C.create_string_buffer(payload, len(payload)) if payload else None
        carrier = bytearray(struct.pack("<4IQQ4I", self.client, parent, 0, kind,
                                        C.addressof(block) if block else 0, 0,
                                        len(payload), 0, 0, 0))
        self._ioctl(self.files[0], self._request(0x2B, 48), carrier)
        status = struct.unpack_from("<I", carrier, 40)[0]
        if status:
            raise DriverError(f"create object {kind:#x}", status, f"driver status {status:#x}")
        return struct.unpack_from("<I", carrier, 8)[0]

    def _ask(self, target, command, payload):
        block = C.create_string_buffer(bytes(payload), len(payload))
        carrier = bytearray(struct.pack("<4IQ2I", self.client, target, command, 0,
                                        C.addressof(block), len(payload), 0))
        self._ioctl(self.files[0], self._request(0x2A, 32), carrier)
        status = struct.unpack_from("<I", carrier, 28)[0]
        if status:
            raise DriverError(f"private call {command:#x}", status, f"driver status {status:#x}")
        return block.raw

    def _locate(self, pci):
        """Match by PCI address: /dev numbering and driver numbering can differ."""
        for (gpu_id,) in struct.iter_unpack("<I", self._ask(self.client, 0x201, b"\xff" * 128)):
            if gpu_id == 0xFFFFFFFF:
                continue
            place = self._ask(self.client, 0x21B, struct.pack("<I8x", gpu_id))
            if struct.unpack_from("<IHH", place, 4) == tuple(pci):
                info = self._ask(self.client, 0x205, struct.pack("<I28x", gpu_id))
                return struct.unpack_from("<II", info, 8)
        raise LayoutError("the driver lists no GPU at this PCI address")

    def read(self, call, head=b""):
        command, size = call
        return self._ask(self.target, command, head.ljust(size, b"\0"))

    def write(self, command, block):
        self._ask(self.target, command, block)

    def measure(self, bit):
        """Clock measured in hardware, in MHz."""
        reply = self._ask(self.target, MEASURE_CLOCK, struct.pack("<II", bit, 0))
        return round(struct.unpack_from("<I", reply, 4)[0] / 1000)


def u32(block, at):
    return struct.unpack_from("<I", block, at)[0]


def i32(block, at):
    return struct.unpack_from("<i", block, at)[0]


def entries(mask):
    return [i for i in range(32) if mask >> i & 1]


def read_domains(session, raw):
    info = raw["domains_info"] = session.read(DOMAINS_INFO)
    mask = u32(info, 4)
    if not mask:
        raise LayoutError("no clock domains reported")
    control = raw["domains_control"] = session.read(DOMAINS_CONTROL, struct.pack("<II", 0, mask))
    domains = {}
    for i in entries(mask):
        at, base = 0x30 + i * 0x180, 0x3C + i * 0x40
        kind, bit = info[at], u32(info, at + 4)
        name = DOMAIN_NAMES.get(bit)
        if name is None:
            continue                            # unused here, and other types are normal
        if kind not in (BLACKWELL_DOMAIN, OLDER_DOMAIN):
            raise LayoutError(f"{name} clock domain has unknown type {kind:#x}")
        if control[base] != kind or control[base + 8] != 0:
            raise LayoutError(f"{name} control record does not match its description")
        # Before RTX 50 the range sits four bytes earlier in the description.
        limits = at + (0x26 if kind == BLACKWELL_DOMAIN else 0x22)
        entry = {"slot": i, "type": kind, "mhz": session.measure(bit),
                 "offset_mhz": i32(control, base + 12) / 1000,
                 "offset_range_mhz": [struct.unpack_from("<h", info, limits)[0],
                                      i32(info, limits + 2)]}
        if kind == BLACKWELL_DOMAIN:
            entry.update(voltage_offset_mv=[i32(control, base + 16 + 4 * rail) / 1000
                                            for rail in range(2)],
                         rail_mask=u32(info, at + 0x3C))
        domains[name] = entry
    if not domains:
        raise LayoutError("no known clock domains reported")
    return domains


def read_ratio(session, domains, raw):
    """The core-to-XBAR ratio of the clock topology in use."""
    if "core" not in domains or "xbar" not in domains:
        raise LayoutError("core or XBAR domain missing")
    tops = raw["topology_info"] = session.read(TOPOLOGY_INFO)
    active = (raw.setdefault("topology_status", session.read(TOPOLOGY_STATUS)))[9]
    allowed = [u32(tops, 0x0C + i * 0x2F8 + 8) for i in entries(u32(tops, 4))
               if tops[0x0C + i * 0x2F8 + 5] == active]
    info = raw["relations_info"] = session.read(RELATIONS_INFO)
    if len(allowed) != 1:
        raise LayoutError("active clock topology not identified")
    wanted = (3, domains["core"]["slot"], domains["xbar"]["slot"], 1)
    hits = [i for i in entries(u32(info, 4) & allowed[0])
            if (info[0x128 + i * 0x14], *info[0x128 + i * 0x14 + 2:0x128 + i * 0x14 + 5]) == wanted]
    if len(hits) != 1:
        raise LayoutError("core-to-XBAR ratio not identified")
    control = raw["relations_control"] = session.read(RELATIONS_CONTROL, info[:0x24])
    if control[0x24 + hits[0] * 0x0C] != 3:
        raise LayoutError("ratio control record has an unknown type")
    now = u32(control, 0x24 + hits[0] * 0x0C + 8) / 65536
    factory = u32(info, 0x128 + hits[0] * 0x14 + 0x0C) / 65536
    if not (0.05 <= now <= 4 and 0.05 <= factory <= 4):
        raise LayoutError("implausible ratio")
    return {"now": round(now, 4), "factory": round(factory, 4), "relation": hits[0]}


def read_rails(session, raw):
    info = raw["rails_info"] = session.read(RAILS_INFO)
    mask = u32(info, 4)
    if mask in (1, 3) and any(info[0x0C + i * 0x4C] != KNOWN_RAIL for i in entries(mask)):
        count = len(entries(mask))
        head = struct.pack("<II", mask, mask)
        for key, call in (("rails_status", RAILS_STATUS), ("rails_control", RAILS_CONTROL)):
            try:
                raw[key] = session.read(call, head)     # not decoded, only kept for --raw
            except (DriverError, LayoutError, OSError) as error:
                raw.setdefault("refused", {})[key] = str(error)
        raise LayoutError(f"this card has {count} voltage rail{'s' if count > 1 else ''}, in a "
                          "layout rigtune cannot read (only RTX 50 is known)")
    head = struct.pack("<II", mask, mask)
    status = raw["rails_status"] = session.read(RAILS_STATUS, head)
    control = raw["rails_control"] = session.read(RAILS_CONTROL, head)
    if mask not in (1, 3):
        raise LayoutError(f"unknown voltage-rail mask {mask:#x}")
    rails = {}
    for i in entries(mask):
        base, tuned = 0x20 + i * 0x68, 0x08 + i * 0x20
        if {info[0x0C + i * 0x4C], status[base], control[tuned + 4]} != {KNOWN_RAIL}:
            raise LayoutError(f"voltage rail {i} has an unknown type")
        millivolts = {key: u32(status, base + at) / 1000 for key, at in
                      (("target", 0x60), ("floor", 0x1C), ("reliability", 0x0C), ("ceiling", 0x18))}
        if not 300 <= millivolts["target"] <= 1600:
            raise LayoutError(f"voltage rail {i} reports an implausible voltage")
        millivolts["floor_offset"] = i32(control, tuned + 0x14) / 1000
        millivolts["reliability_offset"] = i32(control, tuned + 0x08) / 1000
        rails[RAIL_NAMES[i]] = millivolts
    return rails


def read_sensors(session, raw):
    """On-chip voltage sensors, in mV. Those tied to one core cluster are core voltage."""
    info = raw["sensors_info"] = session.read(SENSORS_INFO)
    mask = u32(info, 4)
    status = raw["sensors_status"] = session.read(SENSORS_STATUS, struct.pack("<II", 0, mask))
    groups = {"core": [], "other": []}
    for i in entries(mask):
        about, base = 0x28 + i * 0x34, 0x0C + i * 0x20
        if about + 0x34 > len(info) or base + 0x20 > len(status) or status[base:base + 2] != b"\3\3":
            raise LayoutError("voltage sensors are in an unknown layout")
        value = u32(status, base + 8) / 1000
        if not 300 <= value <= 1600:
            raise LayoutError(f"voltage sensor {i} reports an implausible {value:g} mV")
        cluster = u32(info, about + 8)
        single = 0 < cluster <= 0xFFFF and not cluster & (cluster - 1)
        groups["core" if single else "other"].append(round(value))
    if not any(groups.values()):
        raise LayoutError("no voltage sensors listed")
    return groups


def fabric_report(gpu, driver_version):
    report = {"index": gpu.index, "bus": gpu.bus, "name": gpu.name, "driver": driver_version,
              "domains": None, "xbar_ratio": None, "rails_mv": None, "problems": [],
              "sensors_mv": None, "sensors_error": None, "note": branch_note(driver_version)}
    raw = {}
    if not branch_ok(driver_version):
        report["problems"].append(f"driver {driver_version} is older than {OLDEST_BRANCH}")
    try:
        with PrivateSession(gpu) as session:
            for key, reader in (("domains", lambda: read_domains(session, raw)),
                                ("xbar_ratio", lambda: read_ratio(session, report["domains"] or {}, raw)),
                                ("rails_mv", lambda: read_rails(session, raw))):
                try:
                    report[key] = reader()
                except (DriverError, LayoutError, OSError) as error:
                    report["problems"].append(f"{key}: {error}")
            try:
                report["sensors_mv"] = read_sensors(session, raw)
            except (DriverError, LayoutError, OSError) as error:
                report["sensors_error"] = str(error)
    except (DriverError, LayoutError, OSError, ImportError) as error:
        report["problems"].append(f"session: {error}")
    # The private block stays at 0 for offsets set the normal way, so ask NVML for those.
    for name, domain in (("core", GRAPHICS), ("memory", MEMORY)):
        if name in (report["domains"] or {}):
            try:
                values = [entry[0] for entry in gpu.offsets(domain).values()]
                report["domains"][name]["nvml_offset_mhz"] = max(values, key=abs, default=None)
            except DriverError:
                report["domains"][name]["nvml_offset_mhz"] = None
    return report, raw


class PrivateControl:
    """XBAR ratio, XBAR clock offset and core voltage offset of one GPU.

    Before RTX 50 only the ratio is offered, on cards that have one (RTX 3090):
    its record looks the same there, while the clock-domain block differs.

    Each write re-reads the driver's whole block, changes one field, sends it
    back and demands an exact read-back, restoring the old block otherwise.
    """

    LOWEST_RATIO = 0.50
    LOWEST_VOLTAGE = -100                       # mV; other people's 50-series cards hung at -20 and -60

    def __init__(self, session):
        self.session = session
        self._load()

    def _load(self):
        self.raw = {}
        self.domains = read_domains(self.session, self.raw)
        kind = self.domains.get("xbar", {}).get("type")
        if kind not in (BLACKWELL_DOMAIN, OLDER_DOMAIN):
            raise LayoutError("rigtune does not know how to change XBAR on this card")
        self.ratio_only = kind == OLDER_DOMAIN
        try:
            self.ratio = read_ratio(self.session, self.domains, self.raw)
        except LayoutError as error:
            raise LayoutError("no adjustable XBAR ratio on this card"
                              if self.ratio_only else str(error)) from None
        relation = self.ratio["relation"]
        self.ratio_at = 0x24 + relation * 0x0C + 8
        if self.ratio_only:
            self.values = {"ratio": u32(self.raw["relations_control"], self.ratio_at)}
            self.factory = {"ratio": u32(self.raw["relations_info"], 0x128 + relation * 0x14 + 0x0C)}
            return
        self.offset_at = 0x3C + self.domains["xbar"]["slot"] * 0x40 + 12
        core = self.domains["core"]
        if core["type"] != BLACKWELL_DOMAIN or core["rail_mask"] not in (1, 2):
            raise LayoutError("the core clock names no single voltage rail")
        # One voltage slot per rail; the driver ignores the slots a clock does not use.
        self.voltage_at = 0x3C + core["slot"] * 0x40 + 16 + 4 * (core["rail_mask"] - 1)
        self.values = {"ratio": u32(self.raw["relations_control"], self.ratio_at),
                       "offset": i32(self.raw["domains_control"], self.offset_at),
                       "voltage": i32(self.raw["domains_control"], self.voltage_at)}
        self.factory = {"ratio": u32(self.raw["relations_info"], 0x128 + relation * 0x14 + 0x0C),
                        "offset": 0, "voltage": 0}

    def parse(self, kind, text):
        """Validated raw value. Only stock or lower: raising XBAR can corrupt silently."""
        if kind not in self.factory:
            raise SettingError(f"the {'core voltage' if kind == 'voltage' else 'XBAR clock'} offset "
                               "can only be changed on RTX 50 cards")
        if text in ("factory", "default", "0"):
            return self.factory[kind]
        try:
            number = float(text)
        except ValueError:
            raise SettingError(f"{kind}: '{text}' is not a number (0 = factory)") from None
        if kind == "ratio":
            top = self.factory["ratio"] / 65536
            if not self.LOWEST_RATIO <= number <= top:
                raise SettingError(f"ratio: {text} is outside {self.LOWEST_RATIO:.2f}..{top:.4f}")
            return round(number * 65536)
        if kind == "voltage":
            if not self.LOWEST_VOLTAGE <= number <= 0:
                raise SettingError(f"offset: {text} mV is outside {self.LOWEST_VOLTAGE}..0 mV")
            return round(number * 1000)
        low = max(self.domains["xbar"]["offset_range_mhz"][0], -1000)
        if not low <= number <= 0:
            raise SettingError(f"offset: {text} MHz is outside {low}..0 MHz")
        return round(number * 1000)

    @staticmethod
    def show(kind, raw):
        if kind == "ratio":
            return f"{raw / 65536:.4f}"
        return f"{raw / 1000:+g} {'mV' if kind == 'voltage' else 'MHz'}"

    def put(self, kind, value):
        self._load()
        if self.values[kind] == value:
            return
        key, command, at, body = (
            ("relations_control", SET_RELATIONS, self.ratio_at, 0x24) if kind == "ratio"
            else ("domains_control", SET_DOMAINS,
                  self.voltage_at if kind == "voltage" else self.offset_at, 0x3C))
        before = self.raw[key]
        if branch_note(self.session.version):
            # First write on an unchecked driver: send its own block back unchanged.
            self.session.write(command, before)
            self._load()
            if self.raw[key][body:] != before[body:]:
                raise LayoutError(f"{kind}: this driver handles the block differently; stopped "
                                  "before changing the setting - reboot to be safe")
        wanted = bytearray(before)
        struct.pack_into("<I" if kind == "ratio" else "<i", wanted, at, value)
        self.session.write(command, bytes(wanted))
        self._load()
        if self.raw[key][body:] != bytes(wanted)[body:]:
            self.session.write(command, before)
            self._load()
            state = "old value restored" if self.raw[key][body:] == before[body:] else \
                "THE OLD VALUE COULD NOT BE RESTORED - reboot to clear it"
            raise LayoutError(f"{kind}: the driver did not keep the new value; {state}")

    def reading(self, gpu):
        rails = {} if self.ratio_only else read_rails(self.session, {})
        watts = maybe(gpu.get, "PowerUsage")
        core, fabric = (rails.get(name, {}).get("target") for name in RAIL_NAMES)
        if self.ratio_only:                     # no rail targets here, so show measured volts
            try:
                sensors = read_sensors(self.session, {})
                core, fabric = (max(sensors[group], default=None) for group in ("core", "other"))
            except (LayoutError, DriverError, OSError):
                pass
        return (f"core {self.session.measure(0x1):>5}  xbar {self.session.measure(0x2):>5} MHz  "
                f"NVVDD {cell(core and round(core))}  MSVDD {cell(fabric and round(fabric))} mV  "
                f"{cell(watts and round(watts / 1000, 1))} W")


def low_voltage(gpu):
    """Core voltage offset in mV if one is on, else 0. Also 0 where it cannot be read."""
    if not branch_ok(gpu.driver.text("SystemGetDriverVersion")):
        return 0
    try:
        with PrivateSession(gpu) as session:
            return min(0, PrivateControl(session).values.get("voltage", 0) / 1000)
    except (LayoutError, DriverError, OSError, ImportError):
        return 0


def voltage_reset_step(gpu, now):
    def write():
        try:
            with PrivateSession(gpu) as session:
                PrivateControl(session).put("voltage", 0)       # reads back, or raises
        except (LayoutError, OSError) as error:
            raise DriverError("core voltage offset", 0, str(error)) from None
    return Step(f"core voltage offset {now:+g} -> 0 mV", write, lambda: True)


def nvml_offsets(gpu):
    return {word: sorted((str(k), v[0]) for k, v in gpu.offsets(domain).items())
            for word, domain in (("core", GRAPHICS), ("memory", MEMORY))}


# -------------------------------------------------------------------- commands

def cell(value, unit=""):
    return "-" if value is None else f"{value}{unit}"


def table(samples):
    rows = [("GPU", "BUS", "NAME", "TEMP", "FAN", "POWER", "LIMIT", "CORE", "OFFSET",
             "MEM", "LOAD", "P", "LIMITED BY")]
    for s in samples:
        offset = s["core_offset_mhz"]
        rows.append((str(s["index"]), s["bus"], s["name"].replace("NVIDIA GeForce ", ""),
                     cell(s["temp_c"], "C"),
                     "/".join(cell(f) for f in s["fan_pct"]) + "%" if s["fan_pct"] else "-",
                     cell(s["power_w"], "W"), cell(s["power_limit_w"], "W"),
                     cell(s["core_mhz"]), "-" if offset is None else f"{offset:+d}",
                     cell(s["mem_mhz"]), cell(s["load_pct"], "%"), cell(s["pstate"]),
                     "-" if s["limited_by"] is None else ",".join(s["limited_by"]) or "none"))
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    return "\n".join("  ".join(c.ljust(w) for c, w in zip(row, widths)).rstrip() for row in rows)


def cmd_list(gpus, args):
    samples = [g.sample() for g in gpus]
    print(json.dumps(samples) if args.json else table(samples))
    return True


def cmd_show(gpus, args):
    reports = [g.details() for g in gpus]
    if args.json:
        print(json.dumps(reports, indent=2))
        return True
    for report in reports:
        print(f"GPU {report['index']}  {report['name']}")
        for key, value in report.items():
            if key not in ("index", "name"):
                if isinstance(value, dict):
                    value = "  ".join(
                        f"{k}={v['now']:+d} ({v['min']}..{v['max']})" if isinstance(v, dict)
                        else f"{k}={cell(v)}" for k, v in value.items()) or None
                elif isinstance(value, (list, tuple)):
                    value = ", ".join(cell(v) for v in value) or "none"
                print(f"  {key:<30} {cell(value)}")
    return True


def cmd_clocks(gpus, args):
    for gpu in gpus:
        print(f"GPU {gpu.index}  {gpu.name}")
        for memory in reversed(gpu.supported_memory_clocks()):
            core = maybe(gpu.supported_core_clocks, memory, default=[])
            gaps = sorted({b - a for a, b in zip(core, core[1:])})
            detail = (f"core {core[0]}-{core[-1]} MHz, steps of {'/'.join(map(str, gaps)) or '-'}"
                      if core else "core clocks not listed")
            print(f"  mem {memory:>6} MHz   {detail}")
    return True


def run_plans(jobs, args):
    """Validate every GPU before touching any of them.

    Delayed core offsets go on in a second round, so GPUs wait side by side.
    """
    planned = []
    for gpu, settings in jobs:
        try:
            steps = plan(gpu, settings, args.force)
            planned.append((gpu, offset_delay(settings), *split_late(gpu, settings, steps, args.force)))
        except SettingError as error:
            raise SettingError(f"GPU {gpu.index}: {error} - nothing was changed") from None
    ok, waiting = True, []
    for gpu, delay, now, late in planned:
        done = execute(gpu, now, args.dry_run)
        ok = ok and done
        if late and done:
            print(f"  {'would wait' if args.dry_run else 'waiting   '} {delay} s before the core offset",
                  flush=True)
            waiting.append((time.monotonic() + delay, gpu, late))
        elif late:
            print("  stopped    core offset not applied")
    waiting.sort(key=lambda entry: entry[0])
    while waiting:
        due, gpu, late = waiting[0]
        try:
            if not args.dry_run:
                time.sleep(max(0, due - time.monotonic()))
        except KeyboardInterrupt:
            left = ", ".join(str(entry[1].index) for entry in waiting)
            print(f"\nstopped while waiting: core offset not applied on GPU {left}", file=sys.stderr)
            return False
        waiting.pop(0)
        ok = execute(gpu, late, args.dry_run) and ok
    return ok


RESET_KEYS = ("core", "core-offset", "mem", "mem-offset", "xbar", "voltage")


def with_defaults(settings):
    """A set that names any clock setting puts every clock setting not named back to its default (0 = stock).
    Power, fans, temp-target, persistence and compute are only changed when named."""
    if not set(RESET_KEYS) & set(settings):
        return settings
    return {**{key: "0" for key in RESET_KEYS}, **settings}


def cmd_set(gpus, args):
    shares = per_gpu(gpus, args.gpu, with_defaults(parse_settings(args.settings)))
    return run_plans([(gpu, shares[gpu.index]) for gpu in gpus if shares[gpu.index]], args)


def cmd_apply(gpus, args):
    parser = configparser.ConfigParser(default_section="\0", interpolation=None,
                                       inline_comment_prefixes=("#", ";"))
    try:
        with open(args.profile, encoding="utf-8") as stream:
            parser.read_file(stream)
    except (OSError, configparser.Error) as error:
        raise SettingError(f"profile: {error}") from None
    merged = {}
    for section in parser.sections():
        settings = parse_settings(f"{k}={v}" for k, v in parser[section].items())
        # Lists follow the section's own GPUs, so -g never shifts them.
        hits = select(gpus[0].driver.found, section)
        for index, share in per_gpu(hits, section, settings).items():
            merged.setdefault(index, {}).update(share)
    if not any(merged.get(gpu.index) for gpu in gpus):
        raise SettingError("profile: no settings found for these GPUs")
    return run_plans([(g, with_defaults(merged[g.index])) for g in gpus if merged.get(g.index)], args)


def reset_xbar(gpu, version, dry_run):
    """Put XBAR back to factory if a miner left it changed. False only on real failure."""
    if not branch_ok(version):
        print(f"  skipped    xbar: driver {version} is older than {OLDEST_BRANCH}")
        return True
    try:
        with PrivateSession(gpu) as session:
            try:
                control = PrivateControl(session)
            except LayoutError as error:
                print(f"  skipped    xbar: {error}")
                return True
            kinds = [kind for kind in ("ratio", "offset") if kind in control.factory]
            for kind in kinds:
                now, factory = control.values[kind], control.factory[kind]
                if now == factory:
                    continue
                change = f"xbar {kind} {control.show(kind, now)} -> {control.show(kind, factory)}"
                if dry_run:
                    print(f"  would set  {change}")
                else:
                    control.put(kind, factory)
                    print(f"  verified   {change}")
            if all(control.values[kind] == control.factory[kind] for kind in kinds):
                print(f"  ok         xbar {' and '.join(kinds)} {'are' if kinds[1:] else 'is'} at factory")
            for text in fabric_leftovers(session, control.domains):
                print(f"  NOTE       {text}; rigtune does not change this - reboot to clear it")
            return True
    except (OSError, ImportError) as error:
        print(f"  skipped    xbar: {error}")
        return True
    except (LayoutError, DriverError) as error:
        print(f"  FAILED     xbar: {error}")
        return False


def fabric_leftovers(session, domains):
    """Other private settings a miner may have left, reported but never written."""
    for name in ("xbar", "sys", "video"):       # the core one is cleared before this runs
        entry = domains.get(name, {})
        if any(entry.get("voltage_offset_mv", ())):
            yield f"{name} voltage offset is " + "/".join(
                f"{v:+g}" for v in entry["voltage_offset_mv"]) + " mV"
        if name in ("sys", "video") and entry.get("offset_mhz"):
            yield f"{name} clock offset is {entry['offset_mhz']:+g} MHz"
    try:
        for name, rail in read_rails(session, {}).items():
            if rail["floor_offset"]:
                yield f"{name} voltage floor offset is {rail['floor_offset']:+g} mV"
    except (LayoutError, DriverError):
        pass


def cmd_reset(gpus, args):
    # Keep going on failure: a partial reset is better than none.
    version = gpus[0].driver.text("SystemGetDriverVersion")
    values = [v for v in ",".join(args.power).lower().replace(" ", ",").split(",") if v]
    results = []
    for gpu in gpus:
        power, ok = reset_power(gpu, power_choice(values, gpu.index))
        results.append(ok)
        results.append(execute(gpu, reset_steps(gpu, args.fans, power), args.dry_run,
                               keep_going=True))
        results.append(reset_xbar(gpu, version, args.dry_run))
    return all(results)


def cmd_watch(gpus, args):
    remaining = args.count
    while True:
        samples = [g.sample() for g in gpus]
        if args.json:
            print(json.dumps({"time": round(time.time(), 1), "gpus": samples}), flush=True)
        else:
            clear = "\x1b[H\x1b[2J" if sys.stdout.isatty() else ""
            print(f"{clear}{time.strftime('%H:%M:%S')}\n{table(samples)}", flush=True)
        if remaining:
            remaining -= 1
            if not remaining:
                return True
        time.sleep(args.interval)


def parse_curve(points):
    curve = []
    for point in points:
        match = re.fullmatch(r"(\d+):(\d+)", point)
        if not match or int(match[2]) > 100:
            raise SettingError(f"fan curve: '{point}' should look like TEMP:PERCENT")
        curve.append((int(match[1]), int(match[2])))
    if any(b[0] <= a[0] or b[1] < a[1] for a, b in zip(curve, curve[1:])):
        raise SettingError("fan curve: temperatures must rise and speeds must not fall")
    return curve


def curve_speed(curve, celsius):
    if celsius <= curve[0][0]:
        return curve[0][1]
    for (t0, s0), (t1, s1) in zip(curve, curve[1:]):
        if celsius <= t1:
            return round(s0 + (s1 - s0) * (celsius - t0) / (t1 - t0))
    return curve[-1][1]


def cmd_fan_curve(gpus, args):
    curve = parse_curve(args.points)
    gpus = [g for g in gpus if g.fan_count()]
    if not gpus:
        raise SettingError("fan curve: no controllable fans on the selected GPUs")

    def stop(*_):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, stop)

    basis = {}                                  # temperature each GPU's speed is based on
    try:
        while True:
            for gpu in gpus:
                now = gpu.temperature()         # a failed read ends the loop: fans go auto
                before = basis.get(gpu.index)
                # Speed up at once; slow down only after a real drop, to avoid hunting.
                if before is None or now > before or now <= before - args.hysteresis:
                    basis[gpu.index] = now
                    low, high = gpu.fan_range()
                    speed = min(max(curve_speed(curve, now), low), high)
                    if before is None or speed != min(max(curve_speed(curve, before), low), high):
                        for fan in range(gpu.fan_count()):
                            gpu.fan_fixed(fan, speed)
                        print(f"GPU {gpu.index}: {now}C -> fan {speed}%", flush=True)
            time.sleep(args.interval)
    finally:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        for gpu in gpus:
            for fan in range(gpu.fan_count()):
                try:
                    gpu.fan_auto(fan)
                except DriverError as error:
                    print(f"GPU {gpu.index}: fan {fan} NOT returned to automatic: {error}",
                          file=sys.stderr)
        print("fans returned to automatic", flush=True)


def cmd_fabric(gpus, args):
    version = gpus[0].driver.text("SystemGetDriverVersion")
    results = [fabric_report(gpu, version) for gpu in gpus]
    if args.raw:
        dump = [dict(report, refused=raw.get("refused", {}),
                     raw={k: v.hex() for k, v in raw.items() if k != "refused"})
                for report, raw in results]
        with open(args.raw, "w", encoding="utf-8") as stream:
            json.dump(dump, stream, indent=1)
    if args.json:
        print(json.dumps([report for report, _ in results]))
        return not any(report["problems"] for report, _ in results)
    for report, _ in results:
        print(f"GPU {report['index']}  {report['name']}  driver {report['driver']}")
        for name, d in (report["domains"] or {}).items():
            line = f"  {name:<8} {d['mhz']:>6} MHz measured"
            if "nvml_offset_mhz" in d:
                shown = d["nvml_offset_mhz"]
                line += f"   offset {'unknown' if shown is None else f'{shown:+g} MHz'}"
                if d.get("offset_mhz"):
                    line += f"   plus private offset {d['offset_mhz']:+g} MHz"
            elif "offset_mhz" in d:
                low, high = d["offset_range_mhz"]
                line += f"   offset {d['offset_mhz']:+g} MHz (allowed {low}..{high})"
            if "voltage_offset_mv" in d:
                volts = "/".join(f"{v:+g}" for v in d["voltage_offset_mv"])
                line += f"   rail offsets {volts} mV"
            print(line)
        if report["xbar_ratio"]:
            print("  xbar/core ratio setting {now} (factory {factory})".format(**report["xbar_ratio"]))
        for name, v in (report["rails_mv"] or {}).items():
            gap = v["target"] - v["floor"]
            note = "   <- below its listed floor" if gap < -1 else "   <- at its floor" if gap <= 1 else ""
            print(f"  {name:<13} target {v['target']:g} mV   floor {v['floor']:g} "
                  f"({v['floor_offset']:+g})   ceiling {v['ceiling']:g}{note}")
        for group, values in (report["sensors_mv"] or {}).items():
            if values:
                print(f"  {group + ' sensors':<13} {'/'.join(map(str, values))} mV")
        if report["sensors_error"]:
            print(f"  note: voltage sensors: {report['sensors_error']}")
        if report["note"]:
            print(f"  note: {report['note']}")
        for problem in report["problems"]:
            print(f"  ! {problem}")
    return not any(report["problems"] for report, _ in results)


PROBLEMS = {"lost": EXIT_LOST, "needs reset": EXIT_LOST, "not responding": EXIT_LOST,
            "not listed": EXIT_LOST, "no driver": EXIT_DRIVER, "passthrough": EXIT_PASSTHROUGH}
ADVICE = {
    "lost": "fell off the bus: check riser, power cable and undervolt, then power-cycle",
    "needs reset": "the driver wants a GPU reset or a reboot",
    "not responding": "the driver lists it but cannot talk to it: try a reboot",
    "not listed": "the NVIDIA driver holds it but does not offer it: failed to start, "
                  "or this container was not given it",
}


def pci_gpus():
    """NVIDIA display devices on the PCI bus, whichever driver holds them (Linux)."""
    root = os.environ.get("RIGTUNE_SYSFS", "/sys/bus/pci/devices")

    def read(name, item):
        try:
            with open(os.path.join(root, name, item), "rb") as stream:
                return stream.read(64)
        except OSError:
            return b""

    found = {}
    for name in sorted(os.listdir(root)) if os.path.isdir(root) else []:
        where = re.fullmatch(r"([0-9a-f]+):([0-9a-f]{2}):([0-9a-f]{2})\.0", name)
        if (not where or read(name, "vendor").strip() != b"0x10de"
                or not read(name, "class").startswith(b"0x03")):
            continue
        link = os.path.join(root, name, "driver")
        asleep = read(name, "power/runtime_status").strip() == b"suspended"
        found[tuple(int(part, 16) for part in where.groups())] = {
            "driver": os.path.basename(os.path.realpath(link)) if os.path.islink(link) else None,
            # A device that has dropped off the bus answers every read with ones.
            "dead": read(name, "config")[:4] == b"\xff" * 4 and not asleep}
    return found


def recent_xids():
    """{(domain, bus, device): (count, last code)} from this boot's kernel log."""
    text = ""
    for command in (["journalctl", "-k", "-b", "--no-pager", "-o", "cat"], ["dmesg"]):
        try:
            text = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                  timeout=20).stdout.decode(errors="replace")
        except (OSError, subprocess.SubprocessError):
            continue
        if text.strip():
            break
    found = {}
    for where in re.finditer(r"NVRM: Xid \(PCI:([0-9a-fA-F]+):([0-9a-fA-F]{2}):"
                             r"([0-9a-fA-F]{2})[^)]*\): (\d+)", text):
        key = tuple(int(part, 16) for part in where.groups()[:3])
        found[key] = (found.get(key, (0,))[0] + 1, int(where[4]))
    return found


def probe(gpu):
    """'ok', or what is wrong with a GPU that opened."""
    try:
        gpu.temperature()
        gpu.clock(GRAPHICS)
    except DriverError as error:
        return problem_name(error)
    return "ok"


def problem_name(error):
    return {GPU_LOST: "lost", RESET_REQUIRED: "needs reset"}.get(error.code, "not responding")


def health(driver_path=None):
    """(rows, driver problem or None). Works even when NVML does not."""
    bus, rows, trouble = pci_gpus(), {}, None

    def row(key, index, name, status):
        rows[key] = {"index": index, "bus": "%02x:%02x.0" % key[1:] if len(key) == 3 else None,
                     "name": name, "status": status, "xids": 0, "last_xid": None}

    try:
        with Driver(driver_path) as driver:
            for gpu in driver.gpus():
                row(gpu.pci, gpu.index, gpu.name, probe(gpu))
            unopened = {index: problem_name(error) for index, error in driver.failed.items()}
    except DriverError as error:
        trouble, unopened = str(error), {}
    for key, device in bus.items():
        if device["dead"] and (key not in rows or rows[key]["status"] != "ok"):
            status = "lost"
        elif key in rows:
            continue
        elif device["driver"] == "vfio-pci":
            status = "passthrough"
        elif device["driver"] != "nvidia" or trouble:
            status = "no driver"
        else:
            status = "not listed"
        known = rows.get(key, {"index": None, "name": None})
        row(key, known["index"], known["name"], status)
    # A GPU that would not open has an index but no address. If exactly one
    # unexplained bus entry is left, they are the same card.
    for index, status in unopened.items():
        spare = [k for k, r in rows.items() if r["index"] is None
                 and r["status"] in ("lost", "not listed")]
        if len(spare) == 1 and len(unopened) == 1:
            rows[spare[0]].update(index=index, status=status)
        elif not spare:
            row((index,), index, None, status)
    for key, (count, last) in recent_xids().items():
        if key in rows:
            rows[key].update(xids=count, last_xid=last)
    return [rows[key] for key in sorted(rows)], trouble


def run_health(args):
    rows, trouble = health()
    codes = {PROBLEMS[r["status"]] for r in rows if r["status"] != "ok"}
    if trouble and codes != {EXIT_PASSTHROUGH}:         # no NVIDIA driver needed for vfio only
        codes.add(EXIT_DRIVER)
    usable = sum(r["status"] == "ok" for r in rows)
    if not rows or args.expect and usable < args.expect:
        codes.add(EXIT_LOST)                    # a card can vanish from the bus entirely
    # Lost matters most, then a broken driver; passthrough is usually deliberate.
    code = next((c for c in (EXIT_LOST, EXIT_DRIVER, EXIT_PASSTHROUGH) if c in codes), EXIT_OK)
    if args.json:
        print(json.dumps({"exit_code": code, "usable": usable, "driver_problem": trouble,
                          "gpus": rows}))
        return code
    for r in rows:
        label = "-" if r["index"] is None else r["index"]
        line = f"GPU {label}  {r['bus'] or '?':<8} {r['status']:<15} {r['name'] or ''}".rstrip()
        if r["xids"]:
            line += f"   {r['xids']} Xid error(s) this boot, last was Xid {r['last_xid']}"
        print(line)
        if r["status"] in ADVICE:
            print(f"        {ADVICE[r['status']]}")
    if not rows:
        print("no NVIDIA GPUs found")
    if args.expect and usable < args.expect:
        print(f"expected {args.expect} working GPU(s), found {usable}")
    if trouble and code == EXIT_DRIVER:
        print(f"driver: {trouble}")
    return code


VOLTAGE_STEP, VOLTAGE_WAIT = 5000, 2.0          # microvolts, seconds


def cmd_private(gpus, args):
    """The 'xbar' and 'voltage' commands."""
    name = args.command
    if len(gpus) != 1:
        raise SettingError(f"{name}: choose one GPU with -g")
    gpu = gpus[0]
    version = gpu.driver.text("SystemGetDriverVersion")
    if not branch_ok(version):
        raise SettingError(f"{name}: driver {version} is too old, needs {OLDEST_BRANCH} or newer")
    kind, equals, text = args.change.strip().lower().partition("=")
    known, usage = ((("ratio", "offset"), "ratio=0.60, offset=-300 or reset") if name == "xbar"
                    else (("offset",), "offset=-5 or reset"))
    if args.change.strip().lower() != "reset" and (kind not in known or not text):
        raise SettingError(f"{name}: use {usage}")
    if args.test and not equals:
        raise SettingError(f"{name}: --test does not go with reset")
    if name == "voltage":
        known, kind = ("voltage",), "voltage"

    def stop(*_):
        raise KeyboardInterrupt

    try:
        with PrivateSession(gpu) as session:
            control = PrivateControl(session)
            if not equals and name == "voltage":
                control.parse(kind, "0")                # refuses cards without it
            wanted = ({k: control.factory[k] for k in known if k in control.factory} if not equals
                      else {kind: control.parse(kind, text)})
            to_stock = all(control.factory[k] == v for k, v in wanted.items())
            old = {k: control.values[k] for k in wanted}
            offsets = nvml_offsets(gpu)
            print(f"GPU {gpu.index} {gpu.bus} {gpu.name}  driver {version}")
            for k, value in wanted.items():
                print(f"  {k:<7} now {control.show(k, old[k])}   "
                      f"factory {control.show(k, control.factory[k])}   "
                      f"wanted {control.show(k, value)}")
            if branch_note(version):
                print(f"  note    {branch_note(version)}")
            print(f"  before  {control.reading(gpu)}")
            if name == "voltage" and not to_stock:
                print("  only safe with the core clock locked; too low hangs the GPU")
            if not args.test and not args.keep and not to_stock:
                print("  preview only: add --test 30 to try it, or --keep to leave it on")
                return True

            signal.signal(signal.SIGTERM, stop)
            undo = bool(args.test)
            try:
                for k, value in wanted.items():
                    # Less voltage goes in small steps, so a hang shows how far it got.
                    while k == "voltage" and control.values[k] - value > VOLTAGE_STEP:
                        control.put(k, control.values[k] - VOLTAGE_STEP)
                        print(f"  step    {control.show(k, control.values[k])}  "
                              f"{control.reading(gpu)}", flush=True)
                        time.sleep(VOLTAGE_WAIT)
                    control.put(k, value)
                    print(f"  written {k} {control.show(k, control.values[k])} (read back)",
                          flush=True)
                end = time.monotonic() + (args.test or 3)
                while True:
                    left = end - time.monotonic()
                    if left <= 0:
                        break
                    time.sleep(min(5, left))
                    print(f"  after   {control.reading(gpu)}", flush=True)
            except KeyboardInterrupt:
                print("  interrupted" + ("" if undo else ", left at " + ", ".join(
                    f"{k} {control.show(k, control.values[k])}" for k in wanted)))
            finally:
                if undo:
                    signal.signal(signal.SIGTERM, signal.SIG_IGN)
                    signal.signal(signal.SIGINT, signal.SIG_IGN)
                    for k, value in old.items():
                        control.put(k, value)
                    print(f"  undone  {', '.join(f'{k} {control.show(k, v)}' for k, v in old.items())}"
                          " (read back)", flush=True)
            for word, was in offsets.items():
                now = nvml_offsets(gpu)[word]
                if now != was:
                    print(f"  WARNING the {word} clock offset changed too: {was} -> {now}. "
                          "Restart the miner to set it again.")
            return True
    except (LayoutError, OSError, ImportError) as error:
        print(f"  FAILED  {error}", file=sys.stderr)
        return False


def test_time(text):
    value = float(text)
    if not 5 <= value <= 3600:
        raise argparse.ArgumentTypeError("must be 5 to 3600 seconds")
    return value


def seconds(text):
    value = float(text)
    if not 0.2 <= value <= 3600:
        raise argparse.ArgumentTypeError("must be 0.2 to 3600 seconds")
    return value


def build_parser():
    parser = argparse.ArgumentParser(prog="rigtune", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--version", action="version", version=f"rigtune {__version__}")
    commands = parser.add_subparsers(dest="command", required=True, metavar="COMMAND")

    def command(name, run, text, json_output=False, writes=False):
        sub = commands.add_parser(name, help=text, description=text)
        sub.add_argument("-g", "--gpu", default="all", help="which GPUs (default: all)")
        sub.set_defaults(run=run)
        if json_output:
            sub.add_argument("--json", action="store_true", help="machine-readable output")
        if writes:
            sub.add_argument("-n", "--dry-run", action="store_true", help="write nothing")
        return sub

    command("list", cmd_list, "one line per GPU", json_output=True)
    command("show", cmd_show, "all readings and limits", json_output=True)
    command("clocks", cmd_clocks, "clocks the driver accepts")
    sub = command("set", cmd_set, "change settings now", writes=True)
    sub.add_argument("--force", action="store_true", help="skip range checks; the driver decides")
    sub.add_argument("settings", nargs="+", metavar="NAME=VALUE")
    sub = command("apply", cmd_apply, "apply a profile file", writes=True)
    sub.add_argument("--force", action="store_true", help="skip range checks; the driver decides")
    sub.add_argument("profile")
    sub = command("reset", cmd_reset, "clocks, offsets, power limit and XBAR to defaults",
                  writes=True)
    sub.add_argument("--power", nargs="+", default=[], metavar="W",
                     help="power limit instead of stock: one value for every GPU, or one per "
                          "GPU number, the last one carrying on; 0 = stock, - = leave alone")
    sub.add_argument("--fans", action="store_true", help="also return fans to automatic")
    sub = command("watch", cmd_watch, "repeat the list", json_output=True)
    sub.add_argument("-i", "--interval", type=seconds, default=2.0)
    sub.add_argument("-c", "--count", type=int, default=0, help="stop after this many")
    sub = command("health", None, "find lost, passed-through or driverless GPUs (checks all)",
                  json_output=True)
    sub.add_argument("--expect", type=int, metavar="N", help="fail if fewer than N GPUs work")
    sub = command("fabric", cmd_fabric, "XBAR clock and voltage rails, read-only (Linux, private "
                  "driver interface)", json_output=True)
    sub.add_argument("--raw", metavar="FILE", help="also save the undecoded replies")
    for name, what, change in (("xbar", "the XBAR clock", "ratio=N|offset=MHZ|reset"),
                               ("voltage", "the core voltage", "offset=MV|reset")):
        sub = command(name, cmd_private, f"EXPERIMENTAL: lower {what} (RTX 50{', ratio also RTX 3090' if name == 'xbar' else ''}"
                      "; Linux only); "
                      "previews unless --test or --keep is given")
        group = sub.add_mutually_exclusive_group()
        group.add_argument("--test", type=test_time, metavar="SECONDS",
                           help="apply, show readings, then put the old value back")
        group.add_argument("--keep", action="store_true", help="apply and leave it on")
        sub.add_argument("change", metavar=change)
    sub = command("fan-curve", cmd_fan_curve, "run a fan curve until stopped")
    sub.add_argument("-i", "--interval", type=seconds, default=3.0)
    sub.add_argument("--hysteresis", type=int, default=4, help="degrees to drop before slowing")
    sub.add_argument("points", nargs="+", metavar="TEMP:PERCENT")
    return parser


def main(argv=None):
    # argparse would take a list that starts with "-," for an option.
    words = sys.argv[1:] if argv is None else argv
    args = build_parser().parse_args([" " + w if w.startswith("-,") else w for w in words])
    try:
        if args.command == "health":
            return run_health(args)
        with Driver() as driver:
            everything = driver.gpus()
            for index, error in driver.failed.items():
                print(f"warning: GPU {index} {problem_name(error)}: {error}", file=sys.stderr)
            missed = [e for i, e in driver.failed.items() if asks_for(args.gpu, i)]
            if missed and not (args.gpu.strip().lower() == "all" and everything):
                raise missed[0]                 # a GPU named by index is not there to use
            if not everything:
                raise DriverError("find GPUs", GPU_LOST, "the driver lists no GPUs")
            driver.seen.clear()
            ok = args.run(select(everything, args.gpu), args)
            if missed or driver.seen & {GPU_LOST, RESET_REQUIRED}:
                return EXIT_LOST
            if ok:
                return EXIT_OK
            return EXIT_DENIED if NO_PERMISSION in driver.seen else EXIT_FAILED
    except SettingError as error:
        print(f"rigtune: {error}", file=sys.stderr)
        return EXIT_USAGE
    except DriverError as error:
        print(f"rigtune: {error}", file=sys.stderr)
        return EXIT_LOST if error.code == UNKNOWN else exit_code(error.code)
    except KeyboardInterrupt:
        return 0
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        return 0


if __name__ == "__main__":
    sys.exit(main())
