pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// Provider URLs expire with the D-Bus notification. Keep a bounded PNG in its history entry.
PanelWindow {
    id: root
    required property string sourceUrl
    required property var onCached

    implicitWidth: 1
    implicitHeight: 1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region { item: null }
    WlrLayershell.namespace: "ambxst:notification-cache"
    WlrLayershell.layer: WlrLayer.Background

    Image {
        id: image
        source: root.sourceUrl
        sourceSize: Qt.size(128, 128)
        asynchronous: true
        visible: false
        cache: false
        onStatusChanged: {
            if (status === Image.Ready) canvas.requestPaint();
            if (status === Image.Error) root.destroy();
        }
    }
    Canvas {
        id: canvas
        x: -width
        readonly property real ratio: Math.min(1, 128 / Screen.devicePixelRatio
            / Math.max(1, image.implicitWidth, image.implicitHeight))
        width: Math.max(1, Math.round(image.implicitWidth * ratio))
        height: Math.max(1, Math.round(image.implicitHeight * ratio))
        Component.onCompleted: loadImage(root.sourceUrl)
        onImageLoaded: requestPaint()
        property bool drawn: false
        onPaint: {
            if (drawn || image.status !== Image.Ready || !isImageLoaded(root.sourceUrl)) return;
            drawn = true;
            getContext("2d").drawImage(root.sourceUrl, 0, 0, width, height);
            Qt.callLater(() => {
                const png = toDataURL("image/png");
                if (png.startsWith("data:image/png;")) root.onCached(png);
                root.destroy();
            });
        }
    }
    Timer { interval: 2500; running: true; onTriggered: root.destroy() }
}
