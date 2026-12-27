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
    required property bool showTimer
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
            accent: Colors.blue
            hint: LiveActivities.codexStatus
            onClicked: LiveActivities.focusCodex()
        }
    }

    Row {
        id: rightRow
        anchors.left: parent.right
        HoverHandler { id: rightHover }

        ActivityBubble {
            active: LiveActivities.downloads > 0
            progressBar: true
            amount: LiveActivities.sizeLabel(LiveActivities.bytes).replace(" ", "").replace(/([KMG])B$/, "$1")
            glyph: Icons.arrowDown
            hint: LiveActivities.downloads + " ↓ " + LiveActivities.sizeLabel(LiveActivities.bytes)
                + (progress >= 0 ? " · " + Math.round(progress * 100) + "%" : "")
            progress: LiveActivities.progress
            onClicked: Quickshell.execDetached(["sh", "-c", 'xdg-open "$(xdg-user-dir DOWNLOAD)"'])
        }

        ActivityBubble {
            active: !root.expanded && (Pomodoro.active || root.showTimer || rightHover.hovered)
            glyph: Pomodoro.paused ? Icons.pause : Icons.timer
            accent: Pomodoro.accent
            progress: !Pomodoro.active ? 1 : Pomodoro.stopwatch
                ? (Pomodoro.seconds % 60) / 60 : 1 - Pomodoro.elapsed / Pomodoro.duration
            hint: Pomodoro.active ? Pomodoro.label : "Pomodoro"
            onClicked: Visibilities.setActiveModule("pomodoro")
        }

        Item {
            visible: HydrationService.enabled
            width: hydration.width + 8
            height: hydration.height
            HydrationButton {
                id: hydration
                anchors.right: parent.right
            }
        }
    }
}
