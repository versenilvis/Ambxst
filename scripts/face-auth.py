"""Opt-in Howdy 3 setup for the local Arch desktop. Run as the desktop user."""
import configparser
import json
import os
from pathlib import Path
import pwd
import re
import subprocess
import sys
import syslog

USER = pwd.getpwuid(os.getuid()).pw_name
MODEL = Path("/etc/howdy/models") / (USER + ".dat")
SUDO = Path("/etc/pam.d/sudo")
FLAG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "ambxst/face-lock"
BLOCK = (f"# Ambxst face authentication for {USER}\n"
         f"auth [success=ignore default=1] pam_succeed_if.so quiet user = {USER}\n"
         "auth sufficient pam_howdy.so\n")


def camera():
    return "/dev/video0" if Path("/dev/video0").is_char_device() else ""


# Authenticate once through the system dialog. Pass a fixed command and separate
# arguments so no desktop input is interpreted as shell code.
ENROLL = r"""
set -eu
export PATH=/usr/bin LC_ALL=C PYTHONUNBUFFERED=1
account=$(id -nu "${PKEXEC_UID:-${SUDO_UID:?}}")
[[ $account != root && $account == "$1" ]] || exit 2
device=$2
[[ $device == /dev/video0 && -c $device ]] || exit 3
echo authorized
howdy_user() { /usr/bin/howdy -U "$account" "$@"; }
# Undo the previous HP IR preset when migrating to the color camera.
if grep -q '^device_path = /dev/v4l/by-path/.*:1.2-video-index0$' /etc/howdy/config.ini &&
   grep -qx 'dark_threshold = 90' /etc/howdy/config.ini; then
    howdy_user set dark_threshold 60
fi
howdy_user set device_path "$device"
howdy_user set workaround off
howdy_user set abort_if_ssh true
howdy_user set save_failed false
howdy_user set save_successful false
dir=/etc/howdy/models
[[ -d $dir ]] || install -d -m 0700 "$dir"
setfacl -m "u:$account:--x" "$dir"
umask 077
echo scanning
# Give the desktop time to restore the setup view before Howdy opens the camera.
sleep 1
howdy_user -y add
echo saved
setfacl -m "u:$account:r--,g::---,o::---" "$dir/$account.dat"
"""


def enroll(device, graphical):
    before = model_count()
    stage = "authorization"
    syslog.openlog("ambxst-face")
    launcher = (["/usr/bin/pkexec", "--disable-internal-agent"] if graphical
                else ["/usr/bin/sudo", "--"])
    proc = subprocess.Popen([*launcher, "/usr/bin/bash", "-c", ENROLL, "ambxst-enroll", USER, device],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    error = ""
    for line in proc.stdout:
        if line.strip() in ("authorized", "scanning", "saved"):
            stage = {"authorized": "camera setup", "scanning": "capture", "saved": "model access"}[line.strip()]
            if line.strip() == "scanning":
                print("scanning", flush=True)
            continue
        if "Please look straight" in line:
            stage = "face detection"
        if "Traceback (most recent call last)" in line:
            error = "Howdy encountered an internal error during " + stage + "."
        if re.match(r"^[A-Za-z]+Error:", line):
            error = "Howdy " + line.split(":", 1)[0] + " during " + stage + "."
        for keyword, message in [
            ("only black", "Check the camera shutter and room lighting."),
            ("too dark", "Too dark. Make sure your face is well lit."),
            ("No face detected", "No face detected. Move closer or turn slightly toward the camera."),
            ("Multiple faces", "Keep only one face in view."),
            ("Failed to read camera", "Camera unavailable. Close other camera apps and retry."),
            ("setfacl:", "Cannot grant access to your face model."),
        ]:
            if keyword in line:
                error = message
        if not graphical:
            print(line, end="")
    code = proc.wait()
    if code:
        if graphical and code in (126, 127):
            error = "Authorization cancelled." if code == 126 else "Administrator authorization failed."
        error = error or f"Enrollment failed during {stage} (exit {code})."
    elif model_count() <= before:
        error = "No new readable face model was saved."
    else:
        return
    # Keep only a bounded diagnostic, never camera frames or Howdy output.
    syslog.syslog(syslog.LOG_WARNING, f"Enrollment stopped ({stage}, exit {code}): {error}")
    sys.exit(error)


def preview(device, *, wait_only=False):
    """Stream Settings previews or wait locally for a face without emitting images."""
    import base64
    import time
    import cv2
    import dlib

    sys.path.insert(0, "/usr/lib/howdy")
    from recorders.video_capture import VideoCapture
    from rotation import rotate_frame

    config = configparser.ConfigParser(interpolation=None)
    config.read("/etc/howdy/config.ini")
    if (re.fullmatch(r"/dev/v4l/by-path/.*:1\.2-video-index0", config.get("video", "device_path", fallback=""))
            and config.getfloat("video", "dark_threshold") == 90):
        config.set("video", "dark_threshold", "60")
    config.set("video", "device_path", device)
    threshold = config.getfloat("video", "dark_threshold")
    max_height = config.getint("video", "max_height", fallback=320)
    rotate = config.getint("video", "rotate", fallback=0)
    cnn = config.getboolean("core", "use_cnn", fallback=False)
    detect = (dlib.cnn_face_detection_model_v1("/usr/share/dlib-data/mmod_human_face_detector.dat")
              if cnn else dlib.get_frontal_face_detector())
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    if wait_only:
        # Keep the camera queue short while sampling at a low rate.
        config.set("video", "device_fps", "5")
    capture = VideoCapture(config)
    try:
        start = time.monotonic()
        next_frame = start
        index = 0
        while wait_only or time.monotonic() - start < 60:
            frame, _ = capture.read_frame()
            index += 1
            now = time.monotonic()
            if now < next_frame:
                continue
            if wait_only and 0 < max_height < frame.shape[0]:
                ratio = max_height / frame.shape[0]
                frame = cv2.resize(frame, None, fx=ratio, fy=ratio, interpolation=cv2.INTER_AREA)
            # Howdy detects on grayscale, but the preview keeps the original colors.
            frame = rotate_frame(frame, rotate, index)
            gray = clahe.apply(cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY))
            dark = 100 * (gray < 32).mean()
            next_frame = now + (0.3 if wait_only else 0.16)
            faces = [] if dark > threshold or dark == 100 else detect(gray, 1)
            if wait_only:
                if len(faces) == 1:
                    return
                continue
            state = ("black" if dark == 100 else "dark" if dark > threshold else
                     "multiple" if len(faces) > 1 else "found" if faces else "missing")
            # Howdy enrolls at full resolution but searches a resized frame at unlock.
            if state == "found" and 0 < max_height < gray.shape[0]:
                ratio = max_height / gray.shape[0]
                small = cv2.resize(gray, None, fx=ratio, fy=ratio, interpolation=cv2.INTER_AREA)
                candidates = detect(small, 1)
                if len(candidates) != 1:
                    state = "multiple" if candidates else "angle"
            width = 400
            height = round(width * gray.shape[0] / gray.shape[1])
            image = cv2.resize(frame, (width, height), interpolation=cv2.INTER_AREA)
            if faces:
                for face in faces:
                    box = face.rect if cnn else face
                    scale = width / gray.shape[1]
                    cv2.rectangle(image, (round(box.left()*scale), round(box.top()*scale)),
                                  (round(box.right()*scale), round(box.bottom()*scale)),
                                  (180, 235, 120) if state == "found" else (110, 175, 255), 2)
            ok, data = cv2.imencode(".jpg", cv2.flip(image, 1), [cv2.IMWRITE_JPEG_QUALITY, 80])
            if ok:
                print(state, base64.b64encode(data).decode("ascii"), flush=True)
    finally:
        capture.release()


def saved_faces():
    # Only expose metadata to QML, never the descriptor or the source file.
    try:
        models = json.loads(MODEL.read_bytes())
    except (OSError, ValueError):
        return []
    if not isinstance(models, list):
        return []
    return [{"id": item["id"], "time": item["time"]} for item in models
            if isinstance(item, dict) and item.get("data")
            and type(item.get("id")) is int and type(item.get("time")) is int]


def model_count():
    return len(saved_faces())


def remove_face(model_id, timestamp):
    matches = [item for item in saved_faces() if item["id"] == model_id]
    if len(matches) != 1 or matches[0]["time"] != timestamp:
        sys.exit("Saved faces changed. Select the face again.")
    result = subprocess.run(["/usr/bin/pkexec", "--disable-internal-agent", "/usr/bin/howdy",
                             "-U", USER, "-y", "remove", str(model_id)],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if result.returncode == 126:
        sys.exit("Removal cancelled.")
    if result.returncode or any(item["id"] == model_id for item in saved_faces()):
        sys.exit("Could not remove this face. Check administrator access.")


def status():
    config = configparser.ConfigParser(interpolation=None)
    config.read("/etc/howdy/config.ini")
    device = camera()
    policy = SUDO.read_text() if os.access(SUDO, os.R_OK) else ""
    installed = Path("/usr/bin/howdy").exists() and Path("/usr/lib/security/pam_howdy.so").exists()
    faces = saved_faces()
    count = len(faces)
    ready = bool(installed and device and count
                 and config.get("video", "device_path", fallback="") == device
                 and config.get("core", "workaround", fallback="") == "off"
                 and not config.getboolean("core", "disabled", fallback=True))
    return dict(faces=faces, count=count, device=device, installed=installed, ready=ready, lock=FLAG.exists(),
                sudo=policy.startswith("#%PAM-1.0\n" + BLOCK))


def sudo(*args):
    subprocess.run(["/usr/bin/sudo", "--", *args], check=True)


def toggle_sudo(enable):
    # Leave custom policies alone. Removing our exact block preserves later edits.
    policy = SUDO.read_text()
    if SUDO.is_symlink() or not re.fullmatch("[a-z_][a-z0-9_-]*", USER):
        sys.exit("Unsupported account or PAM policy")
    if enable:
        # An existing fingerprint block stays after Howdy when both are enabled.
        fingerprint = (f"# Ambxst fingerprint authentication for {USER}\n"
                       f"auth [success=ignore default=1] pam_succeed_if.so quiet user = {USER}\n"
                       "auth sufficient pam_fprintd.so max-tries=1 timeout=6\n")
        base = policy.replace("#%PAM-1.0\n" + fingerprint, "#%PAM-1.0\n", 1)
        if [s.split() for s in base.splitlines()] != [
            ["#%PAM-1.0"], ["auth", "include", "system-auth"],
            ["account", "include", "system-auth"], ["session", "include", "system-auth"],
            ["session", "optional", "pam_systemd.so", "class=none"]]:
            sys.exit("Custom sudo policy detected. No changes made.")
        print("Face matches can approve sudo commands while you are at the screen.\n"
              "Photos or lookalikes may fool Howdy. Keep a recovery terminal open.")
        if input("Type ENABLE to allow face authentication for sudo: ") != "ENABLE":
            sys.exit("Cancelled")
        edit = "1a " + BLOCK.rstrip().replace("\n", "\\n")
    else:
        if not policy.startswith("#%PAM-1.0\n" + BLOCK):
            sys.exit("No matching Ambxst policy. No changes made.")
        edit = "2,4d"
    sudo("/usr/bin/sed", "-i", edit, str(SUDO))


def main(action):
    if action == "install":
        subprocess.run(["bash", Path(__file__).with_name("install-howdy.sh")], check=True)
        return
    if action == "lock-off":
        FLAG.unlink(missing_ok=True)
        return
    if action == "sudo-off":
        toggle_sudo(False)
        return
    remove = re.fullmatch(r"remove:([0-9]+):([0-9]+)", action)
    if remove:
        remove_face(int(remove[1]), int(remove[2]))
        return
    if action == "preview":
        device = camera()
        if not device:
            sys.exit("Camera /dev/video0 unavailable.")
        preview(device)
        return
    info = status()
    if action == "status":
        print(json.dumps(info))
        return
    if not info["installed"] or not info["device"]:
        sys.exit("Install Howdy 3 and check /dev/video0 first.")
    if action in ("enroll", "enroll-ui"):
        enroll(info["device"], action == "enroll-ui")
    elif not info["ready"]:
        sys.exit("Enroll and test a face first.")
    elif action == "wait-face" and info["lock"]:
        preview(info["device"], wait_only=True)
    elif action == "lock-on":
        FLAG.parent.mkdir(parents=True, exist_ok=True)
        FLAG.touch(mode=0o600)
    elif action == "sudo-on":
        toggle_sudo(True)
    else:
        sys.exit("Unknown action")


if __name__ == "__main__":
    try:
        main(sys.argv[1] if len(sys.argv) == 2 else "status")
    except subprocess.CalledProcessError as error:
        sys.exit(f"Setup stopped (exit {error.returncode}). Check the terminal output above.")
    except (OSError, configparser.Error) as error:
        sys.exit(str(error))
