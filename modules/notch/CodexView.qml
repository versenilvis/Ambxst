pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.components
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    // Reserve equal side slots so changing the status never moves the logo.
    readonly property int sideWidth: logo.width + 20
    readonly property string shortStatus: {
        switch (LiveActivities.codexStatus) {
        case "Displayed Codex status update": return "Status update";
        case "Waiting for command": return "Waiting";
        case "Running command": return "Running";
        case "Searching the web": return "Searching";
        case "Searched the web": return "Searched";
        default: return LiveActivities.codexStatus;
        }
    }
    implicitWidth: Math.min(Screen.width * 0.65,
        Math.max(220, Math.ceil(longestStatus.advanceWidth) + 2 * sideWidth))
    implicitHeight: Config.notchTheme === "island" ? 36 : 40

    TextMetrics {
        id: longestStatus
        font: status.font
        text: "Viewed image"
    }

    Image {
        id: logo
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        source: LiveActivities.codexIcon
        sourceSize: Qt.size(22, 22)
        width: 22
        height: width
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: LiveActivities.focusCodex()
        }
    }

    Text {
        id: status
        anchors.centerIn: parent
        width: Math.min(implicitWidth, Math.max(0, root.width - 2 * root.sideWidth))
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.shortStatus
        textFormat: Text.PlainText
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(0)
        font.weight: Font.DemiBold
        color: layer.enabled ? Colors.overBackground : Qt.alpha(Colors.overBackground, 0.59)
        layer.enabled: root.visible && Config.animDuration > 0
        layer.effect: ShaderEffect {
            id: shine
            property real phase: 0
            fragmentShader: "codex_shine.frag.qsb"
            UniformAnimator {
                target: shine
                uniform: "phase"
                from: 0
                to: 1
                duration: 2000
                loops: Animation.Infinite
                running: status.layer.enabled
                easing.type: Easing.Linear
            }
        }
    }

    HoverHandler { id: hover }
    StyledToolTip {
        show: hover.hovered && root.shortStatus !== LiveActivities.codexStatus
        tooltipText: LiveActivities.codexStatus
    }
}
