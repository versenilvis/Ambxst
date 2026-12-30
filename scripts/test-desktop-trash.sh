#!/usr/bin/env bash
# Exercise the real GIO backend in a disposable home and D-Bus session.
set -eu
cd "$(dirname "$0")"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
HOME="$sandbox" XDG_DATA_HOME="$sandbox/data" XDG_RUNTIME_DIR="$sandbox" \
    dbus-run-session -- python3 -B - <<'PY'
from pathlib import Path
from desktop_trash import run

desktop = Path.home() / "Desktop"
desktop.mkdir()
target = Path.home() / "folder"
target.mkdir()
(target / "keep").write_text("untouched")
link = desktop / "Tài liệu ' 1"
other = desktop / "other"
link.symlink_to(target)
other.symlink_to("missing")


def move(entries, restore=False):
    result = run(desktop, entries, restore)
    assert not result["errors"], result
    assert len(result["moved"]) == len(entries)
    return result["moved"]


assert run(desktop, [{"path": str(target)}], False)["errors"]
old = move([{"path": str(link)}])
link.symlink_to(target)
items = move([{"path": str(link)}, {"path": str(other)}])
assert not link.is_symlink() and not other.is_symlink()
restored = move(items, True)
assert link.is_symlink() and other.is_symlink()
move(move(restored), True)
assert run(desktop, old, True)["errors"]
assert (target / "keep").read_text() == "untouched"
link.unlink()
link.write_text("replacement")
assert run(desktop, restored[:1], False)["errors"]
assert link.read_text() == "replacement"
print("Desktop trash tests passed")
PY
