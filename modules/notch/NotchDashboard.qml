pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.services
import qs.modules.theme
import qs.config

Item {
    id: root

    implicitWidth: Math.min(408, Screen.width - 64)
    implicitHeight: panel.height + navigation.height + 16

    Component { id: media; MediaPanel {} }
    Component { id: focusPanel; PomodoroPanel {} }
    Component { id: hydration; HydrationPanel {} }

    readonly property var pages: [
        { key: "media", title: "Media", icon: Icons.headphones, view: media, tint: Colors.primary },
        { key: "focus", title: "Pomodoro", icon: Icons.timer, view: focusPanel, tint: Pomodoro.accent },
        { key: "hydration", title: "Hydration", icon: Icons.drop, view: hydration, tint: Colors.cyan }
    ]

    Loader {
        id: panel
        width: parent.width
        sourceComponent: root.pages.find(page => page.key === Visibilities.shelfPage).view
        onLoaded: enter.restart()
        NumberAnimation {
            id: enter
            target: panel
            property: "opacity"
            from: 0
            to: 1
            duration: Config.animDuration / 2
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        id: navigation
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: tabs.width + 6
        height: tabs.height + 6
        radius: height / 2
        color: Qt.alpha(Colors.overBackground, 0.07)

        Row {
            id: tabs
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: root.pages
                NotchAction {
                    required property var modelData
                    active: Visibilities.shelfPage === modelData.key
                    glyph: modelData.icon
                    hint: modelData.title
                    text: root.width >= 340 || active ? hint : ""
                    accent: modelData.tint
                    onClicked: Visibilities.shelfPage = modelData.key
                }
            }
        }
    }
}
