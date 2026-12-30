"""Ambxst fingerprint settings. Only fprintd handles biometric data."""
import json
import os
from pathlib import Path
import pwd
import sys

from gi.repository import Gio, GLib

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fingerprint_policy import block

USER = pwd.getpwuid(os.getuid()).pw_name
FLAG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "ambxst/fingerprint-lock"
SERVICE = "net.reactivated.Fprint"
DEVICE = SERVICE + ".Device"
FINGERS = [hand + "-" + finger for hand in ("left", "right") for finger in
           ("thumb", "index-finger", "middle-finger", "ring-finger", "little-finger")]


def send(**data):
    print(json.dumps(data), flush=True)


def enabled(service):
    path = Path("/etc/pam.d") / service
    return path.is_file() and block(USER) in path.read_text()


def slots(fingers):
    # Stable slot numbers survive deletion. Never infer anatomy from the template.
    return [index for index, name in enumerate(FINGERS, 1) if name in fingers]


def next_slot(fingers):
    return next((index for index, name in enumerate(FINGERS, 1) if name not in fingers), 0)


class Reader:
    def __init__(self):
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        self.path = "/net/reactivated/Fprint/Manager"
        self.path, = self.call("GetDefaultDevice", interface=SERVICE + ".Manager")

    def call(self, method, value=None, interface=DEVICE):
        args = None if value is None else GLib.Variant("(s)", (value,))
        interactive = method in ("EnrollStart", "DeleteEnrolledFinger")
        flags = (Gio.DBusCallFlags.ALLOW_INTERACTIVE_AUTHORIZATION if interactive
                 else Gio.DBusCallFlags.NONE)
        return self.bus.call_sync(SERVICE, self.path, interface, method, args, None,
                                  flags, 90000 if interactive else 10000, None).unpack()

    def fingers(self):
        try:
            return self.call("ListEnrolledFingers", "")[0]
        except GLib.Error as error:
            if Gio.DBusError.get_remote_error(error) == SERVICE + ".Error.NoEnrolledPrints":
                return []
            raise

    def scan(self, enroll, finger):
        mode = "Enroll" if enroll else "Verify"
        loop = GLib.MainLoop()
        outcome = None

        def status(bus, sender, path, interface, signal, params):
            nonlocal outcome
            state, done = params.unpack()
            if done:
                outcome = state
                loop.quit()
            else:
                send(stage=state)

        token = self.bus.signal_subscribe(SERVICE, DEVICE, mode + "Status", self.path, None,
                                          Gio.DBusSignalFlags.NONE, status)
        try:
            self.call(mode + "Start", finger)
            send(stage="started")
            timer = GLib.timeout_add_seconds(90 if enroll else 20, loop.quit)
            loop.run()
            if outcome:
                GLib.source_remove(timer)
            self.call(mode + "Stop")
        finally:
            self.bus.signal_unsubscribe(token)
        if outcome != ("enroll-completed" if enroll else "verify-match"):
            send(error=outcome or "timeout")
            return False
        return True


def main(action, finger="any"):
    if action == "lock-off":
        FLAG.unlink(missing_ok=True)
        return
    if action == "lock-status":
        send(ready=FLAG.exists() and bool(Reader().fingers()))
        return
    if action == "status":
        send(policy={"lock": FLAG.exists(), "sudo": enabled("sudo"), "polkit-1": enabled("polkit-1")})
    reader = Reader()
    fingers = reader.fingers()
    if action == "status":
        props, = reader.call("GetAll", DEVICE, "org.freedesktop.DBus.Properties")
        send(reader=props["name"], stages=props["num-enroll-stages"],
             fingers=slots(fingers), nextSlot=next_slot(fingers))
        return
    if action == "lock-on" and fingers:
        FLAG.parent.mkdir(parents=True, exist_ok=True)
        FLAG.touch()
        return
    if action in ("enroll", "delete"):
        if not finger.isdecimal() or not 1 <= int(finger) <= len(FINGERS):
            send(error="changed")
            return
        finger = FINGERS[int(finger) - 1]
        if (finger in fingers) != (action == "delete"):
            send(error="changed")
            return
    elif action != "test" or not fingers:
        send(error="changed")
        return
    reader.call("Claim", "")
    try:
        if action == "delete":
            reader.call("DeleteEnrolledFinger", finger)
            if not reader.fingers():
                FLAG.unlink(missing_ok=True)
        elif not reader.scan(action == "enroll", finger):
            return
    finally:
        reader.call("Release")
    send(done=action)


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except GLib.Error as error:
        send(error=(Gio.DBusError.get_remote_error(error) or "Unavailable").split(".")[-1])
    except (OSError, ValueError):
        send(error="Unavailable")
