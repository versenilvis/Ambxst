pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.components
import qs.modules.theme
import qs.config

Item {
    id: root

    required property bool active
    required property string glyph
    required property string hint
    property bool progressBar: false
    property string amount: ""
    property string icon: ""
    property bool leftSide: false
    property color accent: Colors.overBackground
    property real progress: -1
    signal clicked()

    readonly property int diameter: 36
    property real expansion: 0
    Component.onCompleted: expansion = Qt.binding(() => root.active ? 1 : 0)
    Behavior on expansion {
        NumberAnimation {
            duration: Config.animDuration * (root.active ? 1.5 : 0.65)
            easing.type: root.active ? Easing.OutBack : Easing.InQuad
            easing.overshoot: 2
        }
    }
    width: (diameter + 8) * expansion
    height: diameter
    visible: expansion > 0
    enabled: active

    StyledRect {
        id: disc
        variant: "bg"
        width: root.diameter
        height: width
        radius: width / 2
        x: root.leftSide ? 0 : root.width - width
        scale: root.expansion * (tap.pressed ? 0.9 : hover.hovered ? 1.06 : 1)
        opacity: Math.min(1, root.expansion * 2)

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.alpha(root.accent, hover.hovered ? 0.17 : 0.045)
        }
        ActivityRing {
            visible: !root.progressBar && root.progress >= 0
            anchors.fill: parent
            anchors.margins: 4
            progress: root.progress
            accent: root.accent
        }
        Image {
            id: iconImage
            anchors.centerIn: parent
            width: 22
            height: width
            source: root.icon
        }
        Text {
            visible: iconImage.status !== Image.Ready
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.progressBar ? (root.progress < 0 ? -5 : -3) : 0
            text: root.glyph
            font.family: Icons.font
            font.pixelSize: 16
            color: root.accent
        }
        Rectangle {
            id: track
            visible: root.progressBar && root.progress >= 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 7
            width: 18
            height: 3
            radius: height / 2
            color: Qt.alpha(root.accent, 0.24)
            Rectangle {
                width: track.width * Math.max(0, Math.min(1, root.progress))
                height: track.height
                radius: track.radius
                color: root.accent
            }
        }
        Text {
            visible: root.progressBar && root.progress < 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            width: parent.width - 6
            horizontalAlignment: Text.AlignHCenter
            text: root.amount
            color: root.accent
            font.family: Config.theme.font
            font.pixelSize: 9
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 7
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; onTapped: root.clicked() }
        StyledToolTip { show: hover.hovered; tooltipText: root.hint }
    }
}
