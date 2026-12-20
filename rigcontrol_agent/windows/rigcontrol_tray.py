"""RigControl tray icon for the Windows agent: stop / restart the cpu, gpu and aux miners, stop all, kill the service ( app stays ), kill and exit.
Run it with the agent's python ( pythonw.exe: no console window ): .venv\\Scripts\\pythonw.exe rigcontrol_tray.py
install-service.bat starts it at logon through a scheduled task. The slot commands are written as tray-*.request files that the agent picks up"""
import ctypes
import os
import subprocess
import sys
import threading
import time

import pystray
from PIL import Image, ImageDraw

DIR = os.path.dirname(os.path.abspath(__file__))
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


ICO_PATH = os.path.join(DIR, "rigcontrol_tray.ico")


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
        slot_item("Stop CPU", "cpu.stop"), slot_item("Stop GPU", "gpu.stop"), slot_item("Stop AUX", "aux.stop"),
        pystray.Menu.SEPARATOR,
        slot_item("Restart CPU", "cpu.restart"), slot_item("Restart GPU", "gpu.restart"), slot_item("Restart AUX", "aux.restart"),
        pystray.Menu.SEPARATOR,
        slot_item("Stop all", "all.stop"),
        pystray.Menu.SEPARATOR,
        pystray.MenuItem("Kill service", lambda _icon, _item: threading.Thread(target=do_kill, args=(False,), daemon=True).start()),
        pystray.MenuItem("Kill and exit", lambda _icon, _item: threading.Thread(target=do_kill, args=(True,), daemon=True).start()),
    )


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


def main():
    global icon
    icon = pystray.Icon("rigcontrol-tray", make_icon(COLORS["unknown"]), "RigControl agent", build_menu())

    def setup(i):
        i.visible = True
        threading.Thread(target=status_loop, daemon=True).start()
        threading.Thread(target=start_service_once, daemon=True).start()
    icon.run(setup)


if __name__ == "__main__":
    main()
