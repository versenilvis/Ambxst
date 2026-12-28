pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.hydration
import qs.config

Item {
    id: root

    readonly property color accent: Colors.cyan
    implicitWidth: Math.min(408, Screen.width - 64)
    implicitHeight: 154
    onVisibleChanged: if (!visible) details.visible = false

    HydrationDetails {
        id: details
        anchors.fill: parent
        visible: false
        onBack: visible = false
    }

    Item {
        anchors.fill: parent
        visible: !details.visible

        NotchAction {
            glyph: HydrationService.enabled ? Icons.bellRinging : Icons.bellSlash
            text: "Reminders"
            hint: HydrationService.enabled ? "Disable reminders" : "Enable reminders"
            active: HydrationService.enabled
            accent: root.accent
            fill: Colors.surface
            onClicked: HydrationService.toggleEnabled()
        }
        Text {
            anchors.right: parent.right
            y: 8
            text: HydrationService.goalReached ? "Goal reached"
                : !HydrationService.enabled ? "Today"
                : HydrationService.alertActive ? "Time to drink" : "Next in " + HydrationService.formattedTime
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            color: Qt.alpha(Colors.overBackground, 0.75)
        }

        Row {
            width: parent.width
            y: 55
            spacing: 6
            Repeater {
                id: glasses
                model: Math.min(30, Math.max(1, HydrationService.dailyGoal))
                Rectangle {
                    required property int index
                    width: (parent.width + parent.spacing) / glasses.count - parent.spacing
                    height: 32
                    radius: Math.min(width / 2, 8)
                    color: root.accent
                    opacity: index < HydrationService.todayCount ? 1 : 0.18
                    Behavior on opacity { NumberAnimation { duration: Config.animDuration / 2 } }
                }
            }
        }

        Row {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            spacing: 8
            NotchAction {
                height: 40
                width: root.width < 340 ? 78 : 110
                glyph: Icons.plus
                text: "Drink"
                fill: root.accent
                ink: Colors.background
                onClicked: HydrationService.drink()
            }
            NotchAction {
                width: 40
                height: width
                glyph: Icons.arrowCounterClockwise
                hint: "Undo last glass"
                enabled: HydrationService.todayCount > 0
                fill: Colors.surface
                onClicked: HydrationService.undoDrink()
            }
            NotchAction {
                width: 40
                height: width
                glyph: Icons.gear
                hint: "Goal, reminders and history"
                fill: Colors.surface
                onClicked: details.visible = true
            }
        }
        Text {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: HydrationService.todayCount + " / " + HydrationService.dailyGoal
            Accessible.name: text + " glasses"
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(root.width < 340 ? 10 : 20)
            font.weight: Font.Bold
            font.features: {"tnum": 1}
            color: root.accent
        }
    }
}
