"""Open the desktop's configured file chooser and print the selected URI."""

import os
from pathlib import Path

from gi.repository import Gio, GLib


portal = "org.freedesktop.portal.Desktop"
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
loop = GLib.MainLoop()
folder = Path.home() / "Pictures" / "Wallpaper"
options = {
    "current_folder": GLib.Variant("ay", os.fsencode(folder) + b"\0"),
    "filters": GLib.Variant("a(sa(us))", [("Images", [(1, "image/*")])]),
}


def response(connection, sender, path, interface, signal, params):
    if path != request:
        return
    status, results = params.unpack()
    if status == 0 and results.get("uris"):
        print(results["uris"][0])
    loop.quit()


bus.signal_subscribe(portal, "org.freedesktop.portal.Request", "Response", None,
                     None, Gio.DBusSignalFlags.NONE, response)
request, = bus.call_sync(
    portal, "/org/freedesktop/portal/desktop", "org.freedesktop.portal.FileChooser",
    "OpenFile", GLib.Variant("(ssa{sv})", ("", "Choose wallpaper", options)),
    GLib.VariantType.new("(o)"), Gio.DBusCallFlags.NONE, -1, None,
).unpack()
loop.run()
