pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.globals
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.dashboard.notes
import qs.modules.widgets.dashboard.widgets
import qs.modules.widgets.hydration
import qs.config

NotchAnimationBehavior {
    id: root

    // The former media and controls shortcuts now share one home view.
    readonly property int page: GlobalStates.dashboardCurrentTab < 2 ? 1 : GlobalStates.dashboardCurrentTab
    isVisible: GlobalStates.dashboardOpen
    implicitWidth: 590
    implicitHeight: pages.implicitHeight + 56
    focus: true
    clip: true

    function showPage(index: int) {
        GlobalStates.dashboardCurrentTab = index;
    }

    function capture(mode: string) {
        Visibilities.setActiveModule("");
        if (mode === "color") {
            Screenshot.pickColor();
        } else {
            GlobalStates.screenshotCaptureMode = mode;
            GlobalStates.screenshotToolVisible = true;
        }
    }

    Keys.onEscapePressed: Visibilities.setActiveModule("")
    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.isVisible
        onActivated: root.showPage(root.page % 3 + 1)
    }
    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.isVisible
        onActivated: root.showPage((root.page + 1) % 3 + 1)
    }

    Item {
        id: pages
        width: parent.width
        implicitHeight: root.page === 3 ? notesLoader.implicitHeight
            : root.page === 2 ? water.implicitHeight : home.implicitHeight
        height: implicitHeight

        DashboardMenuView {
            id: home
            anchors.fill: parent
            visible: root.page === 1
        }
        HydrationView {
            id: water
            anchors.fill: parent
            visible: root.page === 2
            arrowPosition: "none"
            onRequestBack: root.showPage(1)
        }
        Loader {
            id: notesLoader
            width: parent.width
            active: root.page === 3 || status === Loader.Ready
            visible: root.page === 3
            onVisibleChanged: if (visible) Qt.callLater(() => item?.focusSearchInput())
            sourceComponent: NotesTab {
                leftPanelWidth: 208
                onBackspaceOnEmpty: root.showPage(1)
            }
        }
    }

    Rectangle {
        anchors.top: pages.bottom
        anchors.topMargin: 10
        width: parent.width
        height: 1
        color: Qt.rgba(Colors.overBackground.r, Colors.overBackground.g, Colors.overBackground.b, 0.11)
    }
    RowLayout {
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: 4
        NotchAction {
            glyph: Icons.widgets
            text: "Home"
            active: root.page === 1
            onClicked: root.showPage(1)
        }
        NotchAction {
            glyph: Icons.clipboard
            text: "Clipboard"
            onClicked: {
                Visibilities.setActiveModule("");
                GlobalStates.commandPaletteTab = 1;
                GlobalStates.commandPaletteVisible = true;
            }
        }
        NotchAction {
            glyph: Icons.notepad
            text: "Notes"
            active: root.page === 3
            onClicked: root.showPage(3)
        }
        NotchAction {
            glyph: Icons.drop
            text: "Water"
            active: root.page === 2
            onClicked: root.showPage(2)
        }
        Item { Layout.fillWidth: true }
        NotchAction { glyph: Icons.regionScreenshot; hint: "Screenshot"; onClicked: root.capture("region") }
        NotchAction { glyph: Icons.textT; hint: "Copy text (OCR)"; onClicked: root.capture("text") }
        NotchAction { glyph: Icons.qrCode; hint: "Scan QR code"; onClicked: root.capture("qr") }
        NotchAction { glyph: Icons.picker; hint: "Pick color"; onClicked: root.capture("color") }
    }
}
