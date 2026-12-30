"""Move a desktop selection through GIO. Never resolve a shortcut to its target."""
import json
import os
from pathlib import Path
import sys
from urllib.parse import unquote

from gi.repository import Gio, GLib

NOFOLLOW = Gio.FileQueryInfoFlags.NOFOLLOW_SYMLINKS


def trash_sources(entries):
    # A basename can exist in Trash many times. Match the original path and file ID.
    pending = {(entry["path"], entry["id"]) for entry in entries}
    trash = Gio.File.new_for_uri("trash:///")
    sources = {}
    listing = trash.enumerate_children("standard::name,trash::orig-path,id::file", NOFOLLOW)
    for info in listing:
        key = (info.get_attribute_byte_string("trash::orig-path"),
               info.get_attribute_string("id::file"))
        if key in pending:
            sources[key] = listing.get_child(info)
            pending.remove(key)
            if not pending:
                break
    listing.close()
    return sources


def local_source(path, token):
    # GVfs can miss a repeated trash/restore of the same name in quick succession.
    trash = Path(GLib.get_user_data_dir()) / "Trash"
    with os.scandir(trash / "files") as children:
        for child in children:
            if not token.endswith(":" + str(child.inode())):
                continue
            source = Gio.File.new_for_path(child.path)
            info = source.query_info("id::file", NOFOLLOW)
            if info.get_attribute_string("id::file") != token:
                continue
            meta = trash / "info" / (child.name + ".trashinfo")
            for line in meta.read_text().splitlines():
                if line.startswith("Path=") and unquote(line[5:]) == str(path):
                    return source, meta
    raise ValueError("Item no longer in Trash")


def run(desktop, entries, restore):
    moved, errors = [], []
    try:
        sources = trash_sources(entries) if restore else {}
    except GLib.Error as error:
        return {"moved": [], "errors": [str(error)]}

    for entry in entries:
        path = Path(entry["path"])
        try:
            if path.parent != desktop or path.name.startswith("."):
                raise ValueError("Not a desktop item")
            file = Gio.File.new_for_path(str(path))
            if restore:
                source = sources.get((str(path), entry["id"]))
                meta = None
                if not source:
                    source, meta = local_source(path, entry["id"])
                if os.path.lexists(path):
                    raise ValueError("Name already in use")
                source.move(file, Gio.FileCopyFlags.NOFOLLOW_SYMLINKS)
                moved.append({**entry, "changed": str(path.lstat().st_ctime_ns)})
                if meta:
                    meta.unlink(missing_ok=True)
            else:
                info = file.query_info("id::file", NOFOLLOW)
                token = info.get_attribute_string("id::file")
                if not token or entry.get("id", token) != token:
                    raise ValueError("Desktop item changed")
                if "changed" in entry and entry["changed"] != str(path.lstat().st_ctime_ns):
                    raise ValueError("Desktop item changed")
                file.trash()
                moved.append({"path": str(path), "id": token})
        except (GLib.Error, OSError, ValueError) as error:
            errors.append(f"{path.name}: {error}")
    return {"moved": moved, "errors": errors}


if __name__ == "__main__":
    desktop = Path(os.environ.get("XDG_DESKTOP_DIR") or Path.home() / "Desktop")
    request = json.loads(sys.stdin.readline())
    print(json.dumps(run(desktop, request["entries"], request["restore"]), ensure_ascii=False))
