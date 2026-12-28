pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.config

ColumnLayout {
    id: root

    signal back()
    spacing: 6

    component Caption: Text {
        color: Colors.overBackground
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(-2)
        font.features: {"tnum": 1}
        elide: Text.ElideRight
    }

    component Stepper: RowLayout {
        required property bool goal
        readonly property int value: goal ? HydrationService.dailyGoal : HydrationService.intervalMinutes
        readonly property string label: goal ? "Daily goal" : "Reminder interval"
        spacing: 1
        NotchAction {
            fill: Colors.surface
            glyph: Icons.minus
            hint: "Decrease " + parent.label.toLowerCase()
            enabled: parent.value > (parent.goal ? 1 : 5)
            onClicked: parent.goal ? HydrationService.stepGoal(-1) : HydrationService.stepInterval(-5)
        }
        Caption {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: parent.goal ? "Goal  " + parent.value : (root.width >= 365 ? "Every " : "") + parent.value + " min"
            font.weight: Font.DemiBold
            color: Colors.cyan
        }
        NotchAction {
            fill: Colors.surface
            glyph: Icons.plus
            hint: "Increase " + parent.label.toLowerCase()
            enabled: parent.value < (parent.goal ? 30 : 180)
            onClicked: parent.goal ? HydrationService.stepGoal(1) : HydrationService.stepInterval(5)
        }
    }

    RowLayout {
        NotchAction {
            glyph: Icons.arrowLeft
            hint: "Back to hydration"
            onClicked: root.back()
        }
        Stepper { goal: true; Layout.fillWidth: true }
        Rectangle { implicitWidth: 1; implicitHeight: 18; color: Colors.surfaceBright }
        Stepper { goal: false; Layout.fillWidth: true }
    }
    Caption {
        id: header
        property string hoveredDay: ""
        text: hoveredDay.length ? hoveredDay : "Last 14 days"
        font.weight: Font.DemiBold
    }
    RowLayout {
        Layout.fillHeight: true
        spacing: 5
        Repeater {
            model: HydrationService.history.slice(-14)
            Item {
                id: day
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                Rectangle {
                    anchors.fill: parent
                    anchors.bottomMargin: 16
                    radius: Math.min(width / 2, Styling.radius(0))
                    color: Qt.alpha(Colors.cyan, hover.hovered ? 0.25 : 0.1)
                    Rectangle {
                        width: parent.width
                        anchors.bottom: parent.bottom
                        radius: parent.radius
                        color: Colors.cyan
                        height: parent.height * Math.min(1, day.modelData.count / Math.max(1, HydrationService.dailyGoal))
                    }
                }
                Caption {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: day.modelData.day
                    color: hover.hovered ? Colors.cyan : Colors.outline
                }
                HoverHandler {
                    id: hover
                    onHoveredChanged: header.hoveredDay = hovered
                        ? day.modelData.date + "  ·  " + day.modelData.count + " glasses" : ""
                }
            }
        }
    }
    RowLayout {
        Caption { text: "Streak  " + HydrationService.streak + "d" }
        Item { Layout.fillWidth: true }
        Caption { text: "Daily avg  " + HydrationService.average.toFixed(1) }
        Item { Layout.fillWidth: true }
        Caption { text: "Best  " + HydrationService.bestCount }
    }
}
