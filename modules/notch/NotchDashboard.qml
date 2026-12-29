pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.design as UI
import qs.modules.services
import qs.modules.theme

Item {
    id: root

    // Keep the selector under the pointer even when the active timer collapses.
    readonly property int panelHeight: 154
    implicitWidth: Math.min(408, Screen.width - 64)
    implicitHeight: panelHeight + navigation.height + UI.Design.inset

    Component { id: media; MediaPanel { implicitHeight: root.panelHeight } }
    Component { id: focusPanel; PomodoroPanel {} }
    Component { id: hydration; HydrationPanel {} }

    readonly property var pages: [
        { key: "media", title: "Media", icon: Icons.play, view: media },
        { key: "focus", title: "Pomodoro", icon: Icons.timer, view: focusPanel },
        { key: "hydration", title: "Hydration", icon: Icons.drop, view: hydration }
    ]

    readonly property int selectedPage: Math.max(0, pages.findIndex(page => page.key === Visibilities.shelfPage))

    readonly property string backdropUrl: panel.item?.backdropUrl ?? ""

    Loader {
        id: panel
        y: (root.panelHeight - height) / 2
        width: parent.width
        sourceComponent: root.pages[root.selectedPage].view
    }

    UI.Segments {
        id: navigation
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        labels: root.pages.map(page => page.title)
        icons: root.width > 350 ? root.pages.map(page => page.icon) : []
        current: root.selectedPage
        pixels: Math.min(UI.Design.bodySize - 1, Math.floor(root.width / 27))
        filledIcons: true
        color: "#1c1c1c"
        selection: "white"
        selectedInk: "black"
        inactiveInk: "white"
        onChosen: index => Visibilities.shelfPage = root.pages[index].key
    }
}
