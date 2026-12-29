"""Watch browser downloads until the shell closes its output pipe."""
from pathlib import Path
import sys

from gi.repository import GLib
from watch_downloads import Downloads


if __name__ == "__main__":
    loop = GLib.MainLoop()
    GLib.io_add_watch(sys.stdout.fileno(), GLib.PRIORITY_DEFAULT, GLib.IO_ERR | GLib.IO_HUP,
                      lambda *_: loop.quit())
    try:
        directory = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD)
        downloads = Downloads(Path(directory) if directory else Path.home() / "Downloads")
    except GLib.Error as error:
        print(f"Downloads unavailable: {error}", file=sys.stderr)
    loop.run()
