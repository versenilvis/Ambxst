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
    property bool leftSide: false
    property color accent: Colors.overBackground
    property real progress: -1
    property bool spinning: progress < 0
    signal clicked()

    readonly property int diameter: 36
    property real expansion: 0
    Component.onCompleted: expansion = Qt.binding(() => active ? 1 : 0)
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

        Canvas {
            id: ring
            anchors.fill: parent
            anchors.margins: 4
            property real fraction: root.progress < 0 ? 0.29 : root.progress
            property color ink: root.accent
            onInkChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                const r = width / 2;
                ctx.reset();
                ctx.lineWidth = 2;
                ctx.lineCap = "round";
                ctx.strokeStyle = Qt.alpha(ink, 0.22);
                ctx.beginPath();
                ctx.arc(r, r, r - 1, 0, 2 * Math.PI);
                ctx.stroke();
                ctx.strokeStyle = ink;
                ctx.beginPath();
                ctx.arc(r, r, r - 1, -Math.PI / 2, (fraction * 2 - 0.5) * Math.PI);
                ctx.stroke();
            }
            onFractionChanged: {
                if (!root.spinning) rotation = 0;
                requestPaint();
            }
            RotationAnimation on rotation {
                running: root.visible && root.spinning && Config.animDuration > 0
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: 1050
            }
            onVisibleChanged: if (visible) requestPaint()
        }
        Text {
            anchors.centerIn: parent
            text: root.glyph
            font.family: Icons.font
            font.pixelSize: 16
            color: root.accent
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; onTapped: root.clicked() }
        StyledToolTip { show: hover.hovered; tooltipText: root.hint }
    }
}
