pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.desktop
import qs.modules.notch
import qs.modules.theme

PanelWindow {
    id: root

    property url source
    property bool animated: false
    property bool suspended: false
    readonly property bool pinned: source.toString().length > 0
    signal returnRequested()

    visible: pinned && !suspended
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ambxst-image-pin"
    WlrLayershell.keyboardFocus: viewer.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    mask: Region { item: viewer.active ? viewer : card }

    function pin(item: Item, display: ShellScreen) {
        screen = display;
        const ratio = item.paintedWidth / item.paintedHeight;
        const w = Math.min(display.width * 0.28, display.height * 0.36 * ratio);
        card.savedWidth = Math.max(64, Math.round(w));
        card.savedHeight = Math.max(64, Math.round(w / ratio));
        card.savedX = display.width - card.savedWidth - 24;
        card.savedY = 64;
        card.x = card.savedX;
        card.y = card.savedY;
        card.width = card.savedWidth;
        card.height = card.savedHeight;
        animated = "playing" in item;
        source = item.source;
    }

    function loadFailed() {
        console.warn("Unable to load pinned image");
        returnToCaller();
    }

    function dismiss() {
        viewer.reset();
        source = "";
    }

    function returnToCaller() {
        dismiss();
        returnRequested();
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible
        autoRepeat: false
        onActivated: root.returnToCaller()
    }

    BaseWidget {
        id: card
        widgetId: "image-pin"
        desktopManaged: false
        disableAnimations: true
        resizable: true
        lockAspectRatio: true
        hasCardBackground: false
        minWidth: Math.min(90, savedWidth)
        minHeight: Math.min(64, savedHeight)
        enabled: !viewer.active
        scale: 1
        opacity: 1
        onActivated: viewer.open(root.animated ? animation : still)

        Item {
            id: holder
            anchors.fill: parent

            HoverHandler {
                cursorShape: card.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            }

            Image {
                id: still
                parent: viewer.image === still ? viewer.frame : holder
                anchors.fill: parent
                fillMode: Image.PreserveAspectFit
                source: root.animated ? "" : root.source
                asynchronous: true
                onStatusChanged: if (status === Image.Error) root.loadFailed()
                mipmap: true
            }

            AnimatedImage {
                id: animation
                parent: viewer.image === animation ? viewer.frame : holder
                anchors.fill: parent
                fillMode: Image.PreserveAspectFit
                source: root.animated ? root.source : ""
                playing: root.visible
                asynchronous: true
                onStatusChanged: if (status === Image.Error) root.loadFailed()
                cache: false
            }
        }

        NotchAction {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            width: 28
            height: width
            visible: card.enabled && card.isHovered && !card.isDragging && !card.isResizing
            glyph: Icons.cancel
            hint: "Close pin"
            fill: Colors.surfaceContainer
            onClicked: root.dismiss()
        }
    }

    ImageViewer {
        id: viewer
        anchors.fill: parent
        onPinRequested: close()
        onReturned: card.forceActiveFocus()
    }
}
