//@ pragma ShellId AmbxstPolkit
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import Quickshell.Wayland
import qs.modules.polkit

ShellRoot {
    Component.onCompleted: Quickshell.watchFiles = false

    PolkitAgent { id: agent }

    // Release the session to the fallback agent if registration is unavailable.
    Timer {
        running: !agent.isRegistered
        interval: 5000
        onTriggered: Qt.quit()
    }

    PanelWindow {
        id: window
        visible: agent.isActive && !!agent.flow
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)
                ?? Quickshell.screens[0] ?? null
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#66000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "ambxst-polkit"

        Loader {
            anchors.centerIn: parent
            active: window.visible
            sourceComponent: AuthDialog {
                flow: agent.flow
                width: Math.min(implicitWidth, window.width - 32)
            }
        }
    }
}
