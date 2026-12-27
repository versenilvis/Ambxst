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
    property bool pulse: false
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
            easing.type: root.active ? Easing.OutQuart : Easing.InOutCubic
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
        scale: tap.pressed ? 0.95 : hover.hovered ? 1.035 : 1
        Behavior on scale {
            NumberAnimation { duration: Config.animDuration / 3; easing.type: Easing.OutCubic }
        }
        opacity: Math.min(1, root.expansion * 2)

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.alpha(root.accent, hover.hovered ? 0.17 : 0.045)
        }
        Rectangle {
            id: glow
            anchors.fill: parent
            visible: root.pulse
            radius: width / 2
            property real intensity: 0
            opacity: hover.hovered ? 1 : 0.28 + 0.72 * intensity
            border.width: 2
            border.color: root.accent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(root.accent, 0.12) }
                GradientStop { position: 1; color: Qt.alpha(root.accent, 0.85) }
            }
            SequentialAnimation on intensity {
                running: glow.visible && root.active && Config.animDuration > 0
                loops: Animation.Infinite
                NumberAnimation { from: 0; to: 1; duration: 750; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1; to: 0; duration: 1050; easing.type: Easing.InOutSine }
            }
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
            property real interactionScale: tap.pressed ? 0.94 : hover.hovered ? 1.1 : 1
            scale: interactionScale * (1 + glow.intensity * 0.09)
            Behavior on interactionScale {
                NumberAnimation { duration: Config.animDuration / 2; easing.type: Easing.OutCubic }
            }
        }
        Text {
            visible: iconImage.status !== Image.Ready
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.progressBar ? -3 : 0
            text: root.glyph
            font.family: Icons.font
            font.pixelSize: 16
            color: root.accent
        }
        Rectangle {
            id: track
            visible: root.progressBar
            clip: true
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
                Behavior on width {
                    enabled: root.active && root.progress >= 0
                    NumberAnimation { duration: Math.min(140, Config.animDuration) }
                }
            }
            Rectangle {
                id: sweep
                visible: root.progress < 0 && Config.animDuration > 0
                width: track.width * 0.85
                height: track.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: root.accent }
                    GradientStop { position: 1; color: "transparent" }
                }
                NumberAnimation on x {
                    running: sweep.visible
                    from: -sweep.width
                    to: track.width
                    duration: 1100
                    loops: Animation.Infinite
                }
            }
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; onTapped: root.clicked() }
        StyledToolTip { show: hover.hovered; tooltipText: root.hint }
    }
}
