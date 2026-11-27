pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.modules.theme

Item {
    id: root

    property url source: ""
    property real size: 16
    property color color: Colors.overBackground

    implicitWidth: size
    implicitHeight: size
    width: implicitWidth
    height: implicitHeight

    Image {
        id: svgImage
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(Math.ceil(root.width * 2), Math.ceil(root.height * 2))
        fillMode: Image.PreserveAspectFit
        smooth: true
        cache: false
        mipmap: true
        visible: false
    }

    MultiEffect {
        anchors.fill: svgImage
        source: svgImage
        brightness: 1.0
        colorization: 1.0
        colorizationColor: root.color
    }
}
