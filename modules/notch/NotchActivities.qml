pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.hydration
import qs.config

Item {
    id: root

    required property bool expanded
    readonly property alias leftSide: leftRow
    readonly property alias rightSide: rightRow
    readonly property bool hovered: leftHover.hovered || rightHover.hovered

    height: Math.max(leftRow.height, rightRow.height)
    enabled: !expanded
    opacity: expanded ? 0 : 1
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation { duration: Config.animDuration / 2 }
    }

    Row {
        id: leftRow
        anchors.right: parent.left
        layoutDirection: Qt.RightToLeft
        HoverHandler { id: leftHover }

        ActivityBubble {
            active: LiveActivities.codexTasks > 0 && MprisController.isPlaying
            leftSide: true
            icon: LiveActivities.codexIcon
            glyph: Icons.terminal
            pulse: true
            accent: "#879dff"
            hint: LiveActivities.codexStatus
            onClicked: LiveActivities.focusCodex()
        }

        ActivityBubble {
            active: LiveActivities.antigravityTasks > 0 && (MprisController.isPlaying || LiveActivities.codexTasks > 0)
            leftSide: true
            icon: LiveActivities.antigravityIcon
            glyph: Icons.terminal
            pulse: true
            accent: "#a594ff"
            hint: LiveActivities.antigravityStatus
            onClicked: LiveActivities.focusAntigravity()
        }
    }

    Row {
        id: rightRow
        anchors.left: parent.right
        HoverHandler { id: rightHover }

        ActivityBubble {
            active: LiveActivities.downloads > 0
            progressBar: true
            glyph: Icons.arrowDown
            hint: "Downloads" + (progress >= 0 ? " · " + Math.round(progress * 100) + "%" : "")
            progress: LiveActivities.progress
            onClicked: Quickshell.execDetached(["sh", "-c", 'xdg-open "$(xdg-user-dir DOWNLOAD)"'])
        }

        ActivityBubble {
            active: !root.expanded && Pomodoro.active
            glyph: Pomodoro.paused ? Icons.pause : Icons.timer
            accent: Pomodoro.accent
            progress: !Pomodoro.active ? 1 : Pomodoro.stopwatch
                ? (Pomodoro.seconds % 60) / 60 : 1 - Pomodoro.elapsed / Pomodoro.duration
            hint: Pomodoro.active ? Pomodoro.label : "Pomodoro"
            onClicked: Visibilities.setActiveModule("pomodoro")
        }

        HydrationButton {
            active: HydrationService.enabled && !root.expanded
        }
    }
}
