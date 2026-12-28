pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root

    readonly property bool activeWindowFullscreen: {
        const toplevel = ToplevelManager.activeToplevel;
        if (!toplevel || toplevel.screen !== root.screen)
            return false;
        return toplevel.fullscreen === true;
    }

    visible: !activeWindowFullscreen

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }

    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "quickshell:wallpaper"
    exclusionMode: ExclusionMode.Ignore
    color: "black"

    WallpaperImage {
        anchors.fill: parent
        property url failedSource
        source: WallpaperSettings.source === failedSource ? WallpaperSettings.fallback : WallpaperSettings.source
        onStatusChanged: if (status === Image.Error) failedSource = source
    }
}
