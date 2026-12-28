pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.components
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    property string iconSource: LiveActivities.codexIcon
    property string statusText: LiveActivities.codexStatus
    property var focusCallback: LiveActivities.focusCodex

    // Reserve equal side slots so changing the status never moves the logo.
    readonly property int sideWidth: logo.width + 20
    readonly property string shortStatus: {
        switch (root.statusText) {
        case "Displayed Codex status update": return "Status update";
        case "Waiting for command": return "Waiting";
        case "Waiting for input": return "Waiting";
        case "Running command": return "Running";
        case "Running subagent": return "Subagent";
        case "Searching the web": return "Searching";
        case "Searched the web": return "Searched";
        case "Reading files": return "Reading";
        case "Editing files": return "Editing";
        case "Managing tasks": return "Managing";
        default: return root.statusText;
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
        source: root.iconSource
        sourceSize: Qt.size(22, 22)
        width: 22
        height: width
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.focusCallback) root.focusCallback()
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
        show: hover.hovered && root.shortStatus !== root.statusText
        tooltipText: root.statusText
    }
}
