pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.design as UI
import qs.modules.globals
import qs.modules.pins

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

    visible: GlobalStates.clipboardVisible
    color: "transparent"

    // Keep the drag source mapped, but let the application below receive the drop.
    mask: Region { item: clipboard.exporting ? null : root.contentItem }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible && !clipboard.exporting ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    onVisibleChanged: {
        GlobalStates.resetPaletteHover();
        if (visible) {
            clipboard.resetToTop();
            Qt.callLater(clipboard.focusSearchInput);
        } else {
            viewer.reset();
            clipboard.searchText = "";
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && viewer.active
        autoRepeat: false
        onActivated: viewer.close()
    }

    MouseArea {
        anchors.fill: parent
        onClicked: GlobalStates.clipboardVisible = false
    }

    UI.Surface {
        enabled: !viewer.active
        opacity: clipboard.exporting ? 0 : Math.max(0, 1 - viewer.progress * 2)
        anchors.centerIn: parent
        width: Math.min(1080, parent.width - 48)
        height: Math.min(670, parent.height - 48)
        border.color: Qt.alpha(UI.Design.ink, 0.11)

        MouseArea { anchors.fill: parent }
        ClipboardTab {
            id: clipboard
            anchors.fill: parent
            anchors.margins: 20
            imageViewer: viewer
            leftPanelWidth: Math.max(244, Math.min(292, width * 0.35))
            onPinRequested: image => root.pinImage(image)
        }
    }

    property var pins: []
    readonly property var selectedClip: clipboard.currentSelectedItem
    readonly property bool selectedPinned: !!selectedClip && pins.some(pin =>
        pin.clipboardId === selectedClip.id || (selectedClip.hash && pin.contentHash === selectedClip.hash))

    function pinImage(image: Item) {
        if (!selectedClip || selectedPinned || !image || image.status !== Image.Ready) return;
        const pin = pinComponent.createObject(root, {
            clipboardId: selectedClip.id,
            contentHash: selectedClip.hash || ""
        });
        if (!pin) return;
        const occupied = pins.filter(other => other.screen?.name === root.screen?.name).map(other => other.bounds);
        pins = [...pins, pin];
        pin.pin(image, root.screen, occupied);
        GlobalStates.clipboardVisible = false;
    }

    function returnToClipboard(itemId: string) {
        GlobalStates.clipboardVisible = true;
        Qt.callLater(() => clipboard.restoreImage(itemId));
    }

    Component {
        id: pinComponent

        PinnedImage {
            id: window
            required property string clipboardId
            required property string contentHash
            suspended: root.pins.some(other =>
                other !== window && other.screen?.name === window.screen?.name && other.expanded)
            onDismissed: {
                root.pins = root.pins.filter(other => other !== window);
                window.destroy();
            }
            onReturnRequested: root.returnToClipboard(clipboardId)
        }
    }

    ImageViewer {
        id: viewer
        alreadyPinned: root.selectedPinned
        onActiveChanged: GlobalStates.resetPaletteHover()
        anchors.fill: parent
        onReturned: clipboard.focusSearchInput()
        onPinRequested: root.pinImage(image)
    }
}
