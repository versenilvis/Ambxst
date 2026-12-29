pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.design as UI
import qs.modules.globals

PanelWindow {
    id: root

    screen: {
        const focused = Hyprland.focusedMonitor;
        if (focused && Quickshell.screens) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === focused.name)
                    return Quickshell.screens[i];
            }
        }
        return Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: GlobalStates.emojiVisible

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    Item {
        id: fullMask
        anchors.fill: parent
    }

    Item {
        id: emptyMask
        width: 0
        height: 0
    }

    mask: Region {
        item: GlobalStates.emojiVisible ? fullMask : emptyMask
    }

    HyprlandFocusGrab {
        id: focusGrab
        windows: [root]
        active: root.visible

        onCleared: {
            Qt.callLater(() => {
                if (root.visible) {
                    GlobalStates.emojiVisible = false;
                }
            });
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: GlobalStates.emojiVisible = false
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(760, parent.width - 48, parent.height - 48)
        height: width
        color: UI.Design.surface
        radius: UI.Design.panelRadius
        border.color: Qt.alpha(UI.Design.ink, 0.12)

        MouseArea { anchors.fill: parent }
        EmojiTab {
            anchors.fill: parent
            anchors.margins: UI.Design.inset
        }
    }
}
