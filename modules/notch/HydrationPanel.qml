pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.design as UI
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
            spacing: glasses.count > 15 ? 3 : 6
            Repeater {
                id: glasses
                model: Math.min(30, Math.max(1, HydrationService.dailyGoal))
                Rectangle {
                    id: glass
                    required property int index
                    readonly property bool full: index < HydrationService.todayCount
                    readonly property bool next: index === HydrationService.todayCount
                    width: (parent.width + parent.spacing) / glasses.count - parent.spacing
                    height: 34
                    radius: Math.min(width / 2, 10)
                    color: Qt.alpha(root.accent, next ? 0.18 : 0.08)
                    border.color: next ? Qt.alpha(root.accent, 0.62) : "transparent"

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: glass.full ? parent.height : 0
                        radius: parent.radius
                        color: root.accent
                        Behavior on height {
                            enabled: root.visible && UI.Design.motion > 0
                            NumberAnimation { duration: UI.Design.slideMs; easing.type: Easing.OutCubic }
                        }
                    }
                    UI.Glyph {
                        anchors.centerIn: parent
                        visible: glass.width >= 22 && (glass.full || glass.next)
                        text: glass.full ? Icons.accept : Icons.drop
                        size: 15
                        color: glass.full ? "#071417" : root.accent
                    }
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
            width: Math.max(0, root.width - (root.width < 340 ? 182 : 214))
            horizontalAlignment: Text.AlignRight
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Styling.fontSize(0)
            font.pixelSize: Styling.fontSize(20)
            font.weight: Font.Bold
            font.features: {"tnum": 1}
            color: root.accent
        }
    }
}
