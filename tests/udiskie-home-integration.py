"""Exercise a built Home inside the private Guix container."""
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

import dbus
from dbusmock import MOCK_IFACE, OBJECT_MANAGER_IFACE

home = Path(sys.argv[1])
session = sys.argv[2]
runtime = Path(tempfile.mkdtemp())
socket = runtime / "shepherd"
assert not Path("/run/dbus/system_bus_socket").exists()
os.environ.update(HOME=str(runtime), XDG_RUNTIME_DIR=str(runtime),
                  XDG_STATE_HOME=str(runtime / "state"),
                  DBUS_SESSION_BUS_ADDRESS=f"unix:path={runtime}/bus",
                  DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={runtime}/system")
for key in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "SWAYSOCK"):
    os.environ.pop(key, None)


def wait_for(check):
    for _ in range(150):
        result = check()
        if result:
            return result
        time.sleep(0.1)
    raise TimeoutError(check)


def herd(*args):
    subprocess.run([home / "profile/bin/herd", "-s", socket, *args],
                   check=True, timeout=15)


def mock(path):
    return dbus.Interface(bus.get_object(name, path), MOCK_IFACE)


def insert_device():
    path = root + "/block_devices/test"
    block = name + ".Block"
    fs = name + ".Filesystem"
    props = {"Device": dbus.ByteArray(b"/dev/test\0"),
             "PreferredDevice": dbus.ByteArray(b"/dev/test\0"),
             "Symlinks": dbus.Array([], signature="ay"),
             "Drive": dbus.ObjectPath("/"), "HintAuto": True,
             "CryptoBackingDevice": dbus.ObjectPath("/"),
             "HintIconName": "", "HintSymbolicIconName": "",
             "IdUUID": "1234-ABCD", "Size": dbus.UInt64(1048576),
             "HintIgnore": False, "HintSystem": False,
             "IdUsage": "filesystem", "IdType": "vfat", "IdLabel": "TEST"}
    mounts = {"MountPoints": dbus.Array([], signature="ay")}
    manager.AddObject(path, block, props, [])
    device = mock(path)
    device.AddProperties(fs, mounts)
    device.AddMethod(fs, "Mount", "a{sv}", "s", "ret = '/media/test'")
    manager.EmitSignal(OBJECT_MANAGER_IFACE, "InterfacesAdded", "oa{sa{sv}}",
                       [dbus.ObjectPath(path), dbus.Dictionary(
                           {block: props, fs: mounts}, signature="sa{sv}")])
    wait_for(lambda: device.GetMethodCalls("Mount"))
    device.UpdateProperties(fs, {"MountPoints": dbus.Array(
        [dbus.ByteArray(b"/media/test\0")], signature="ay")})


def udiskie_pid():
    # Guix may wrap the executable, leaving the interpreter as argv[0].
    package_bin = bytes((home / "profile/bin/udiskie").resolve().parent) + b"/"
    for path in Path("/proc").glob("[0-9]*/cmdline"):
        try:
            argv = path.read_bytes().split(b"\0")
            if b"--automount" in argv and any(a.startswith(package_bin) for a in argv):
                return int(path.parent.name)
        except FileNotFoundError:
            pass


name = "org.freedesktop.UDisks2"
root = "/org/freedesktop/UDisks2"
try:
    subprocess.Popen(["dbus-daemon", "--session", "--nofork",
                      "--address=" + os.environ["DBUS_SYSTEM_BUS_ADDRESS"]])
    wait_for((runtime / "system").exists)
    bus = dbus.SystemBus()
    subprocess.Popen(["python3", "-m", "dbusmock", "--system",
                      "--is-object-manager", name, root, OBJECT_MANAGER_IFACE])
    wait_for(lambda: bus.name_has_owner(name))
    manager = mock(root)
    manager.AddObject(root + "/Manager", name + ".Manager", {"Version": "2.10.1"}, [])
    if session == "wayland":
        config = runtime / "sway.conf"
        config.write_text("xwayland disable\n")
        subprocess.Popen(["sway", "-c", config], env=dict(
            os.environ, WLR_BACKENDS="headless", WLR_RENDERER="pixman",
            WLR_LIBINPUT_NO_DEVICES="1"))
    else:
        subprocess.Popen(["Xvfb", ":7", "-nolisten", "tcp"])
    subprocess.run([home / "profile/bin/shepherd", "-s", socket,
                    "-l", runtime / "shepherd.log",
                    "-c", home / "files/.config/shepherd/init.scm"], check=True)
    wait_for(lambda: manager.GetMethodCalls("GetManagedObjects"))
    pid = wait_for(udiskie_pid)
    env = Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
    if b"DBUS_SESSION_BUS_ADDRESS=unix:path=" + bytes(runtime) + b"/bus" not in env:
        raise RuntimeError("udiskie is outside the private test session")
    if session == "wayland":
        assert any(v.startswith(b"WAYLAND_DISPLAY=wayland-") for v in env)
    else:
        assert b"DISPLAY=:7" in env
    session_bus = dbus.SessionBus()
    subprocess.Popen(["python3", "-m", "dbusmock", "-t", "notification_daemon"])
    notifications = "org.freedesktop.Notifications"
    wait_for(lambda: session_bus.name_has_owner(notifications))
    notifier = dbus.Interface(session_bus.get_object(
        notifications, "/org/freedesktop/Notifications"), MOCK_IFACE)
    insert_device()
    wait_for(lambda: any("/media/test" in args[4]
                         for _, args in notifier.GetMethodCalls("Notify")))
    print(session, "mount and notification requested", flush=True)
    manager.ClearCalls()
    os.kill(pid, signal.SIGKILL)
    wait_for(lambda: manager.GetMethodCalls("GetManagedObjects"))
    restarted = wait_for(udiskie_pid)
    assert restarted != pid
    herd("stop", "udiskie")
    wait_for(lambda: not udiskie_pid())
    manager.ClearCalls()
    herd("start", "udiskie")
    wait_for(lambda: manager.GetMethodCalls("GetManagedObjects"))
    herd("stop", "graphical-session")
    wait_for(lambda: not udiskie_pid())
    print(session, "respawn, manual restart and session stop passed", flush=True)
finally:
    if socket.exists():
        herd("stop", "root")
    if sys.exc_info()[0]:
        for log in runtime.rglob("*.log"):
            print(log, log.read_text()[-1800:])
