pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property url fallback: Qt.resolvedUrl("../../assets/wallpapers_example/05-ambxst-blobs-purple.png")
    readonly property var modes: ["Fill", "Fit", "Center", "Stretch"]
    readonly property url source: settings.currentWall ? fileUrl(settings.currentWall) : fallback
    readonly property string mode: modes.includes(settings.mode) ? settings.mode : "Fill"
    readonly property int zoom: Math.max(25, Math.min(300, Number(settings.zoom) || 100))
    property var settings: ({})
    property var pending: null
    property bool ready: false
    property string error: ""
    signal applied()

    function fileUrl(path: string): url {
        return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
    }

    function apply(image: url, mode: string, zoom: int) {
        if (!ready || pending) return;
        error = "";
        const path = decodeURIComponent(image.toString().replace(/^file:\/\//, ""));
        if (path === settings.currentWall && mode === root.mode && zoom === root.zoom) {
            applied();
            return;
        }
        pending = Object.assign({}, settings, {currentWall: path, mode: mode, zoom: zoom});
        file.setText(JSON.stringify(pending, null, 4) + "\n");
    }

    FileView {
        id: file
        path: Quickshell.dataPath("wallpapers.json")
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (!data || typeof data !== "object" || Array.isArray(data))
                    throw new Error("Invalid wallpaper settings");
                root.settings = data;
                root.ready = true;
            } catch (e) {
                console.warn("Wallpaper settings:", e);
                root.error = "Cannot read wallpaper settings";
            }
        }
        onLoadFailed: error => {
            root.ready = error === FileViewError.FileNotFound;
            if (!root.ready) root.error = "Cannot read wallpaper settings";
        }
        onSaved: {
            root.settings = root.pending;
            root.pending = null;
            root.applied();
        }
        onSaveFailed: error => {
            root.pending = null;
            root.error = "Could not save wallpaper";
            console.warn("Wallpaper save failed:", FileViewError.toString(error));
        }
    }
}
