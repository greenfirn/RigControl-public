"""RigControl tray icon for the Windows agent: stop / restart the cpu, gpu and aux miners, stop all, kill the service ( app stays ), kill and exit.
Run it with the agent's python ( pythonw.exe: no console window ): .venv\\Scripts\\pythonw.exe rigcontrol_tray.py
install-service.bat starts it at logon through a scheduled task. The slot commands are written as tray-*.request files that the agent picks up"""
import ctypes
import json
import os
import subprocess
import sys
import threading
import time
import tkinter as tk
from ctypes import wintypes

import pystray
from PIL import Image, ImageDraw

FROZEN = bool(getattr(sys, "frozen", False))
DIR = os.path.dirname(os.path.abspath(sys.executable)) if FROZEN else os.path.dirname(os.path.abspath(__file__))
SERVICE = "rigcontrol-agent"
NO_WINDOW = 0x08000000


def service_state():
    try:
        out = subprocess.run(["sc", "query", SERVICE], capture_output=True, text=True, timeout=10, creationflags=NO_WINDOW).stdout
    except Exception:
        return "unknown"
    if "RUNNING" in out:
        return "running"
    if "STOPPED" in out:
        return "stopped"
    if "FAILED 1060" in out or "does not exist" in out:
        return "not installed"
    return "unknown"


ICO_PATH = os.path.join(getattr(sys, "_MEIPASS", DIR), "rigcontrol_tray.ico")


def make_icon(color):
    """The dashboard's favicon ( rigcontrol_tray.ico, a copy of static/favicon.ico ) with a small dot in the status colour"""
    try:
        img = Image.open(ICO_PATH)
        try:
            img.size = max(img.ico.sizes(), key=lambda s: s[0])
        except Exception:
            pass
        img = img.convert("RGBA").resize((64, 64))
    except Exception:
        img = Image.new("RGBA", (64, 64), (30, 34, 44, 255))
    d = ImageDraw.Draw(img)
    d.ellipse((38, 38, 62, 62), fill=color, outline=(20, 20, 20, 255), width=3)
    return img


COLORS = {"running": (61, 220, 132, 255), "stopped": (230, 80, 80, 255), "not installed": (150, 150, 150, 255), "unknown": (200, 170, 60, 255)}
icon = None


def notify(text):
    try:
        icon.notify(text, "RigControl")
    except Exception:
        pass


def send(line):
    path = os.path.join(DIR, f"tray-{time.time_ns()}.request")
    try:
        with open(path + ".tmp", "w", encoding="utf-8") as f:
            f.write(line + "\n")
        os.replace(path + ".tmp", path)
        notify(f"Sent: {line}")
    except OSError as e:
        notify(f"Could not send {line}: {e}")


def is_admin():
    try:
        return bool(ctypes.windll.shell32.IsUserAnAdmin())
    except Exception:
        return False


def confirm(text):
    return ctypes.windll.user32.MessageBoxW(None, text, "RigControl", 0x00000004 | 0x00000030) == 6


def kill_service():
    bat = os.path.join(DIR, "kill-service.bat")
    if not os.path.exists(bat):
        notify("kill-service.bat was not found")
        return False
    notify("Stopping the miners and the service ...")
    if is_admin():
        r = subprocess.run(["cmd", "/c", bat, "--nopause"], cwd=DIR, creationflags=NO_WINDOW)
        ok = r.returncode == 0
    else:
        ctypes.windll.shell32.ShellExecuteW(None, "runas", "cmd.exe", f'/c ""{bat}" --nopause"', DIR, 0)
        ok = True
    notify("Miners and service stopped" if ok else "kill-service.bat failed, see its output")
    return ok


def do_kill(exit_app):
    text = "Stop all miners and stop the agent service?" + (" This app exits too." if exit_app else "")
    if not confirm(text):
        return
    ok = kill_service()
    if exit_app and ok:
        time.sleep(2)
        icon.stop()


def slot_item(label, line):
    return pystray.MenuItem(label, lambda _icon, _item: send(line))


def build_menu():
    return pystray.Menu(
        pystray.MenuItem("Show status", lambda _i, _t: (popup_anchor.update(pos=cursor_pos()), popup_click.set()), default=True, visible=False),
        pystray.MenuItem("Miner console", pystray.Menu(
            pystray.MenuItem("CPU", lambda _i, _t: console_req.append("cpu")),
            pystray.MenuItem("GPU", lambda _i, _t: console_req.append("gpu")),
            pystray.MenuItem("AUX", lambda _i, _t: console_req.append("aux")),
        )),
        pystray.Menu.SEPARATOR,
        slot_item("Stop CPU", "cpu.stop"), slot_item("Stop GPU", "gpu.stop"), slot_item("Stop AUX", "aux.stop"),
        pystray.Menu.SEPARATOR,
        slot_item("Restart CPU", "cpu.restart"), slot_item("Restart GPU", "gpu.restart"), slot_item("Restart AUX", "aux.restart"),
        pystray.Menu.SEPARATOR,
        slot_item("Stop all", "all.stop"),
        pystray.Menu.SEPARATOR,
        pystray.MenuItem("Kill service", lambda _icon, _item: threading.Thread(target=do_kill, args=(False,), daemon=True).start()),
        pystray.MenuItem("Kill and exit", lambda _icon, _item: threading.Thread(target=do_kill, args=(True,), daemon=True).start()),
        pystray.Menu.SEPARATOR,
        pystray.MenuItem("Exit tray only", lambda _icon, _item: _icon.stop()),
    )


STATUS_FILE = os.path.join(DIR, "tray-status.json")
popup_req = threading.Event()   # set to show the popup ( hover or left click )
popup_hover = {"on": False}
popup_anchor = {"pos": None}   # where the popup sits: the tray icon ( its rect, else the cursor at the moment it was opened )
popup_click = threading.Event()   # left click on the icon: toggles a pinned popup
console_req = []   # slots whose console window should open


def fmt_hs(v):
    if not isinstance(v, (int, float)):
        return "--"
    for unit, div in (("PH/s", 1e15), ("TH/s", 1e12), ("GH/s", 1e9), ("MH/s", 1e6), ("kH/s", 1e3)):
        if v >= div:
            return f"{v / div:.2f} {unit}"
    return f"{v:.0f} H/s"


def status_lines():
    try:
        with open(STATUS_FILE, "r", encoding="utf-8") as f:
            d = json.load(f)
    except Exception:
        return ["No status yet ( agent not running or no telemetry pulled )"]
    age = int(time.time() - d.get("ts", 0))
    out = [f"{d.get('rig', '')}   ( {age}s ago )" if age < 600 else f"{d.get('rig', '')}   ( stale: {age // 60} min old )"]
    for m in d.get("miners") or []:
        out.append("")
        out.append(f"{m.get('miner')}   {fmt_hs(m.get('total_hs'))}")
        for a in m.get("algos") or []:
            out.append(f"   {a.get('algo')} {a.get('type') or ''}: {fmt_hs(a.get('hs'))}")
    gp = d.get("gpus") or []
    if gp:
        out.append("")
    gh = {}
    for m in d.get("miners") or []:
        for k, v in (m.get("gpu_hs") or {}).items():
            gh[k] = gh.get(k, 0) + v
    for g in gp:
        hs = gh.get(str(g.get("index")))
        out.append(f"GPU{g.get('index')} {g.get('temp')}C  {g.get('power_watts') or 0:.0f}W  fan {g.get('fan_percent')}%  util {g.get('util')}%"
                   + (f"  {fmt_hs(hs)}" if hs is not None else ""))
    cu, ct = d.get("cpu_usage"), d.get("cpu_temp")
    if cu is not None:
        out.append(f"CPU {cu}%" + (f"  {ct}C" if ct is not None else ""))
    return out


def icon_rect():
    """screen rect of the tray icon ( left, top, right, bottom ) or None. Uses pystray's window handle and icon id"""
    try:
        class GUID(ctypes.Structure):
            _fields_ = [("a", ctypes.c_ulong), ("b", ctypes.c_ushort), ("c", ctypes.c_ushort), ("d", ctypes.c_ubyte * 8)]

        class NID(ctypes.Structure):
            _fields_ = [("cbSize", wintypes.DWORD), ("hWnd", wintypes.HWND), ("uID", wintypes.UINT), ("guidItem", GUID)]
        nid = NID(ctypes.sizeof(NID), icon._hwnd, id(icon), GUID())
        r = wintypes.RECT()
        if ctypes.windll.shell32.Shell_NotifyIconGetRect(ctypes.byref(nid), ctypes.byref(r)) != 0:
            return None
        return r.left, r.top, r.right, r.bottom
    except Exception:
        return None


def work_bottom():
    """bottom edge of the desktop without the taskbar ( the popup sits just above a taskbar at the bottom ), None if unknown"""
    try:
        r = wintypes.RECT()
        ctypes.windll.user32.SystemParametersInfoW(0x30, 0, ctypes.byref(r), 0)
        return r.bottom
    except Exception:
        return None


def cursor_pos():
    pt = wintypes.POINT()
    ctypes.windll.user32.GetCursorPos(ctypes.byref(pt))
    return pt.x, pt.y


hover = {"t": 0.0, "pos": None}


def hook_mouse(ic):
    """Windows sends the tray window a WM_MOUSEMOVE ( 0x200 ) while the cursor moves over the icon: pystray ignores it, this notes it"""
    try:
        from pystray._util import win32 as pw
        orig = ic._message_handlers[pw.WM_NOTIFY]

        def handler(wparam, lparam):
            if lparam == 0x200:
                hover["t"] = time.time()
                hover["pos"] = cursor_pos()
            return orig(wparam, lparam)
        ic._message_handlers[pw.WM_NOTIFY] = handler
    except Exception:
        pass


def hover_loop():
    """the cursor moving over the icon for ~0.4 s shows the popup at the icon, left click works too"""
    since = None
    shown = False
    while True:
        time.sleep(0.1)
        now = time.time()
        if now - hover["t"] < 0.5:
            since = since or now
            if not shown and now - since > 0.4:
                shown = True
                popup_anchor["pos"] = hover["pos"]
                popup_hover["on"] = True
                popup_req.set()
        else:
            since = None
            shown = False


consoles = {}


def open_console(root, slot):
    """live window with the console text of a miner ( the agent writes tray-console-<slot>.txt while tray-watch-<slot>.flag is touched )"""
    if slot in consoles:
        try:
            consoles[slot].deiconify()
            consoles[slot].lift()
            return
        except Exception:
            consoles.pop(slot, None)
    w = tk.Toplevel(root)
    w.title(f"RigControl {slot.upper()} miner console")
    w.geometry("900x420")
    txt = tk.Text(w, bg="#0c0c0c", fg="#cccccc", font=("Consolas", 9), wrap="none", bd=0)
    sb = tk.Scrollbar(w, command=txt.yview)
    txt.config(yscrollcommand=sb.set)
    sb.pack(side="right", fill="y")
    txt.pack(side="left", fill="both", expand=True)
    consoles[slot] = w
    flag = os.path.join(DIR, f"tray-watch-{slot}.flag")
    out = os.path.join(DIR, f"tray-console-{slot}.txt")
    last = {"data": None}

    def closed():
        consoles.pop(slot, None)
        try:
            os.remove(flag)
        except OSError:
            pass
        w.destroy()
    w.protocol("WM_DELETE_WINDOW", closed)

    def refresh():
        if slot not in consoles:
            return
        try:
            with open(flag, "a"):
                os.utime(flag, None)
            with open(out, "r", encoding="utf-8", errors="replace") as f:
                data = f.read()
            if data != last["data"]:
                last["data"] = data
                atbottom = txt.yview()[1] >= 0.99
                txt.delete("1.0", "end")
                txt.insert("end", data)
                if atbottom:
                    txt.see("end")
        except OSError:
            pass
        w.after(2000, refresh)
    refresh()


def popup_loop():
    """tkinter lives in this one thread. Hover popup closes when the cursor leaves it and the icon. A left click on the icon pins it ( stays until you click the popup or the icon again )"""
    root = tk.Tk()
    root.withdraw()
    win = None
    label = None
    opened = 0

    def close():
        nonlocal win
        if win is not None:
            win.destroy()
            win = None
        pinned["on"] = False

    pinned = {"on": False}
    anchor = {"pos": None}
    hold = {"until": 0.0}   # a hover popup stays open this long, whatever the mouse does

    def tick():
        nonlocal win, label, opened
        if popup_click.is_set():
            popup_click.clear()
            if win is not None and pinned["on"]:
                close()
            else:
                pinned["on"] = True
                popup_req.set()
        if popup_req.is_set():
            popup_req.clear()
            if popup_hover["on"]:
                popup_hover["on"] = False
                hold["until"] = time.time() + 30
            if win is None:
                win = tk.Toplevel(root)
                win.overrideredirect(True)
                win.attributes("-topmost", True)
                label = tk.Label(win, justify="left", anchor="nw", font=("Consolas", 9), bg="#1b1f27", fg="#e6e6e6", padx=10, pady=8, bd=1, relief="solid")
                label.pack()
                rc0 = icon_rect()
                if rc0:
                    anchor["pos"] = ((rc0[0] + rc0[2]) // 2, rc0[1])
                else:
                    anchor["pos"] = popup_anchor["pos"] or cursor_pos()
                label.bind("<Button-1>", lambda _e: close())
                opened = time.time()
        while console_req:
            open_console(root, console_req.pop(0))
        if win is not None:
            try:
                with open(os.path.join(DIR, "tray-watch-stats.flag"), "a"):
                    os.utime(os.path.join(DIR, "tray-watch-stats.flag"), None)
            except OSError:
                pass
            label.config(text="\n".join(status_lines()))
            win.update_idletasks()
            w, h = win.winfo_reqwidth(), win.winfo_reqheight()
            sw, sh = win.winfo_screenwidth(), win.winfo_screenheight()
            rc = icon_rect()
            cx, cy = cursor_pos()
            ax, ay = anchor["pos"]
            wb = work_bottom()
            if wb and ay > wb:
                ay = wb
            win.geometry(f"+{max(0, min(sw - w - 4, ax - w // 2))}+{max(0, min(sh - h - 4, ay - h - 45))}")
            ap = popup_anchor["pos"]
            in_icon = (bool(rc) and rc[0] <= cx <= rc[2] and rc[1] <= cy <= rc[3]) or time.time() - hover["t"] < 0.7 \
                or (ap is not None and abs(cx - ap[0]) <= 24 and abs(cy - ap[1]) <= 24)
            in_win = win.winfo_rootx() <= cx <= win.winfo_rootx() + w and win.winfo_rooty() <= cy <= win.winfo_rooty() + h
            if time.time() - opened > 0.5 and not in_icon and not in_win and not pinned["on"] and time.time() > hold["until"]:
                close()
        root.after(400 if win is not None else 150, tick)
    tick()
    root.mainloop()


def status_loop():
    last = None
    while icon is not None and icon.visible is not False:
        st = service_state()
        if st != last:
            last = st
            icon.icon = make_icon(COLORS.get(st, COLORS["unknown"]))
            icon.title = f"RigControl agent: {st}"
        time.sleep(10)


def start_service_once():
    """The service is set to start on demand, this app starts it when it starts ( at logon as a startup app ): turn the app off in
    Task Manager > Startup apps and the service does not start. A service that is already running is left alone"""
    if service_state() == "stopped":
        r = subprocess.run(["sc", "start", SERVICE], capture_output=True, text=True, creationflags=NO_WINDOW)
        notify("Agent service started" if r.returncode == 0 else "Could not start the agent service ( access denied or disabled )")


_mutex = None


def already_running():
    """one tray app only: a named mutex, the second copy exits ( the first one keeps the icon )"""
    global _mutex
    try:
        _mutex = ctypes.windll.kernel32.CreateMutexW(None, False, "Global\\RigControlTrayApp")
        return ctypes.windll.kernel32.GetLastError() == 183
    except Exception:
        return False


def main():
    global icon
    if already_running():
        return
    icon = pystray.Icon("rigcontrol-tray", make_icon(COLORS["unknown"]), "RigControl agent", build_menu())

    def setup(i):
        i.visible = True
        hook_mouse(i)
        threading.Thread(target=status_loop, daemon=True).start()
        threading.Thread(target=popup_loop, daemon=True).start()
        threading.Thread(target=hover_loop, daemon=True).start()
        threading.Thread(target=start_service_once, daemon=True).start()
    icon.run(setup)


if __name__ == "__main__":
    main()
