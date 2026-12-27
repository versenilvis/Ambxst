pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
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

    component StatusLabel: Text {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, Math.max(0, root.width - 2 * root.sideWidth))
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.shortStatus
        textFormat: Text.PlainText
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(0)
        font.weight: Font.DemiBold
    }

    StatusLabel {
        id: status
        color: Qt.alpha(Colors.overBackground, 0.59)
    }

    // Mask the highlight, preserving the glyph edges on the base label.
    StatusLabel {
        id: shine
        color: Colors.overBackground
        visible: Config.animDuration > 0
        layer.enabled: visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: bandMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    Item {
        id: bandMask
        anchors.fill: status
        visible: false
        layer.enabled: shine.visible

        // Move a vertical band across the text with a soft edge on each side.
        Rectangle {
            id: band
            width: parent.width * 0.4
            height: parent.height
            NumberAnimation on x {
                running: shine.visible
                loops: Animation.Infinite
                from: -band.width - 1
                to: bandMask.width + 1
                duration: 2000
                easing.type: Easing.InOutSine
            }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.08; color: "#1affffff" }
                GradientStop { position: 0.24; color: "#a5ffffff" }
                GradientStop { position: 0.40; color: "white" }
                GradientStop { position: 0.60; color: "white" }
                GradientStop { position: 0.76; color: "#a5ffffff" }
                GradientStop { position: 0.92; color: "#1affffff" }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }

    HoverHandler { id: hover }
    StyledToolTip {
        show: hover.hovered && root.shortStatus !== LiveActivities.codexStatus
        tooltipText: LiveActivities.codexStatus
    }

    NotchWave {
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        accent: "#879dff"
    }
}
