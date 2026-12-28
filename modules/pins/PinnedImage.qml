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
    readonly property bool expanded: viewer.active
    readonly property rect bounds: Qt.rect(card.x, card.y, card.width, card.height)
    signal dismissed()
    signal returnRequested()

    visible: pinned && !suspended
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ambxst-image-pin"
    WlrLayershell.keyboardFocus: viewer.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: viewer.active ? viewer : card }

    function pin(item: Item, display: ShellScreen, occupied: var) {
        screen = display;
        const ratio = item.paintedWidth / item.paintedHeight;
        const w = Math.min(display.width * 0.28, display.height * 0.36 * ratio);
        card.savedWidth = Math.max(64, Math.round(w));
        card.savedHeight = Math.max(64, Math.round(w / ratio));
        const pos = freePosition(display.width, display.height, card.savedWidth, card.savedHeight, occupied);
        card.savedX = pos.x;
        card.savedY = pos.y;
        card.x = card.savedX;
        card.y = card.savedY;
        card.width = card.savedWidth;
        card.height = card.savedHeight;
        animated = "playing" in item;
        source = item.source;
    }

    function freePosition(sw, sh, w, h, occupied) {
        const right = sw - w - 24;
        const bottom = sh - h - 64;
        for (let x = right; x >= 0; x -= w + 16) {
            for (let y = 64; y <= bottom; y += h + 16) {
                if (!occupied.some(r => x < r.x + r.width + 8 && x + w + 8 > r.x
                        && y < r.y + r.height + 8 && y + h + 8 > r.y))
                    return Qt.point(x, y);
            }
        }
        // Cascade when all grid positions are taken.
        const offset = (occupied.length % 8) * 28;
        return Qt.point(Math.max(0, right - offset), Math.min(sh - h, 64 + offset));
    }

    function loadFailed() {
        console.warn("Unable to load pinned image");
        returnToCaller();
    }

    function dismiss() {
        viewer.reset();
        source = "";
        dismissed();
    }

    function returnToCaller() {
        dismiss();
        returnRequested();
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && viewer.active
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
        alreadyPinned: true
    }
}
