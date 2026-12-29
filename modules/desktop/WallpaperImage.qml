pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property alias source: image.source
    readonly property alias status: image.status
    property string mode: WallpaperSettings.mode
    property int zoom: WallpaperSettings.zoom

    color: "black"
    clip: true

    Image {
        id: image
        anchors.centerIn: parent
        width: root.mode === "Center" ? implicitWidth : root.width
        height: root.mode === "Center" ? implicitHeight : root.height
        source: WallpaperSettings.source
        // Keep native pixels for Center and zoomed previews.
        sourceSize: root.mode === "Center" || root.zoom > 100 || !root.width || !root.height
            ? Qt.size(-1, -1)
            : Qt.size(Math.ceil(root.width * Screen.devicePixelRatio),
                      Math.ceil(root.height * Screen.devicePixelRatio))
        fillMode: {
            switch (root.mode) {
            case "Fit": return Image.PreserveAspectFit;
            case "Center": return Image.Pad;
            case "Stretch": return Image.Stretch;
            default: return Image.PreserveAspectCrop;
            }
        }
        scale: root.zoom / 100
        asynchronous: true
        smooth: true
        onStatusChanged: {
            if (status === Image.Error)
                console.warn("Cannot load wallpaper", source);
        }
    }
}
