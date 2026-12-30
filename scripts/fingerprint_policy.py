"""Manage only the current account's opt-in fingerprint lines on stock Arch PAM."""
import os
from pathlib import Path
import pwd
import re
import sys
import tempfile

HEADER = "#%PAM-1.0\n"
PAM_DIR = Path("/etc/pam.d")
VENDOR = Path("/usr/lib/pam.d/polkit-1")
STOCK = {
    "sudo": ["auth include system-auth", "account include system-auth",
             "session include system-auth", "session optional pam_systemd.so class=none"],
    "polkit-1": ["auth include system-auth", "account include system-auth",
                 "password include system-auth", "session include system-auth"],
}


def block(user):
    if not re.fullmatch("[a-z_][a-z0-9_-]*", user):
        raise ValueError("Unsupported account")
    return (f"# Ambxst fingerprint authentication for {user}\n"
            f"auth [success=ignore default=1] pam_succeed_if.so quiet user = {user}\n"
            "auth sufficient pam_fprintd.so max-tries=1 timeout=6\n")


def update(text, service, user, enable):
    marker = block(user)
    if not text.startswith(HEADER):
        raise ValueError("Unsupported PAM header")
    rest = text[len(HEADER):]
    face = (f"# Ambxst face authentication for {user}\n"
            f"auth [success=ignore default=1] pam_succeed_if.so quiet user = {user}\n"
            "auth sufficient pam_howdy.so\n")
    prefix = HEADER
    if service == "sudo" and rest.startswith(face):
        prefix += face
        rest = rest[len(face):]
    if not enable:
        if not rest.startswith(marker):
            raise ValueError("No matching policy")
        return prefix + rest[len(marker):]
    if [" ".join(line.split()) for line in rest.splitlines() if line.strip()] != STOCK[service]:
        raise ValueError("Custom PAM policy")
    return prefix + marker + rest


def apply(service, action):
    if service not in STOCK or action not in ("on", "off") or os.geteuid() != 0:
        raise ValueError("Invalid action")
    write_policy(service, action, pwd.getpwuid(int(os.environ["PKEXEC_UID"])).pw_name)


def write_policy(service, action, user):
    path = PAM_DIR / service
    if path.is_symlink() or (path.exists() and (not path.is_file() or path.stat().st_uid != os.geteuid())):
        raise ValueError("Unsupported PAM file")
    source = VENDOR if service == "polkit-1" and not path.exists() else path
    original = source.read_text()
    result = update(original, service, user, action == "on")
    # Remember whether this override was created here, preserving existing local files.
    note = "# Ambxst override of vendor polkit-1\n"
    if source == VENDOR:
        result += note
    elif service == "polkit-1" and action == "off" and result.endswith(note):
        if result.removesuffix(note) == VENDOR.read_text():
            path.unlink()
            return
        result = result.removesuffix(note)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as tmp:
        temp = Path(tmp.name)
        try:
            tmp.write(result)
            tmp.flush()
            os.fchmod(tmp.fileno(), source.stat().st_mode & 0o777)
            os.fsync(tmp.fileno())
            if source.read_text() != original or (source == VENDOR and path.exists()):
                raise ValueError("Policy changed")
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


if __name__ == "__main__":
    apply(*sys.argv[1:])
