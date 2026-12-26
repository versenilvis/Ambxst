pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Hyprland._GlobalShortcuts
import Quickshell.Wayland
import qs.modules.bar.workspaces
import qs.modules.components
import qs.modules.globals
import qs.modules.services
import qs.modules.theme
import qs.config

PanelWindow {
    id: root

    property var windows: []
    property int selected: 0
    readonly property int gap: 8
    readonly property int cardWidth: Math.min(260, Math.max(154,
        Math.floor((screen.width * 0.9 - 32 + gap) / Math.max(1, windows.length)) - gap))

    function advance() {
        if (windows.length) {
            selected = (selected + 1) % windows.length;
            return;
        }

        // Freeze the MRU order until Alt is released, even if focus changes meanwhile.
        const active = ToplevelManager.activeToplevel;
        const current = active ? `0x${active.HyprlandToplevel.address}` : "";
        const clients = HyprlandData.windowList.filter(w => w.mapped && !w.hidden && w.workspace.id > 0);
        clients.sort((a, b) => (a.address === current ? -1 : a.focusHistoryID)
            - (b.address === current ? -1 : b.focusHistoryID));
        if (!clients.length || (clients.length === 1 && clients[0].address === current)) return;

        screen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        selected = clients[0].address === current ? 1 : 0;
        windows = clients;
        showDelay.start();
    }

    function commit() {
        const target = windows[selected];
        if (!target) return;
        cancel();
        GlobalStates.focusWindow(target.address);
    }

    function cancel() {
        showDelay.stop();
        visible = false;
        windows = [];
    }

    GlobalShortcut {
        appid: "ambxst"
        name: "window-next"
        description: "Select next window"
        onPressed: root.advance()
    }
    GlobalShortcut {
        appid: "ambxst"
        name: "window-commit"
        description: "Switch to selected window"
        onReleased: root.commit()
    }

    // Quick taps switch without mapping a surface or capturing previews.
    Timer {
        id: showDelay
        interval: 100
        onTriggered: {
            // Ignore the synthetic mouse move when the panel appears under the cursor.
            initialHover.restart();
            root.visible = true;
        }
    }
    Timer {
        id: initialHover
        interval: 60
    }

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ambxst:window-switcher"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    implicitWidth: Math.min(screen.width * 0.9, windows.length * (cardWidth + gap) - gap + 32)
    implicitHeight: Math.round(cardWidth * 9 / 16) + 84

    StyledRect {
        anchors.fill: parent
        variant: "bg"
        radius: Styling.radius(8)
        focus: true
        Keys.onEscapePressed: root.cancel()
        Keys.onReleased: event => {
            if (event.key === Qt.Key_Alt) root.commit();
        }

        ListView {
            id: row
            anchors.fill: parent
            anchors.margins: 16
            orientation: ListView.Horizontal
            spacing: root.gap
            clip: true
            model: root.visible ? root.windows : []
            currentIndex: root.selected
            highlightMoveDuration: 0

            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index
                readonly property bool selected: root.selected === index
                readonly property string icon: Quickshell.iconPath(AppSearch.guessIcon(modelData.class), "image-missing")
                width: root.cardWidth
                height: row.height
                radius: Styling.radius(-2)
                color: selected ? Colors.surfaceBright : Colors.surface
                border.color: selected ? Colors.primary : "transparent"
                border.width: 2

                Image {
                    id: icon
                    x: 12
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    width: 22
                    height: 22
                    source: card.icon
                }
                Text {
                    anchors.left: icon.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: icon.verticalCenter
                    text: card.modelData.title || card.modelData.class
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Colors.overBackground
                    font.family: Config.theme.font
                    font.weight: Font.DemiBold
                    font.pixelSize: Config.theme.fontSize
                }
                ScreencopyView {
                    id: preview
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.bottomMargin: 42
                    live: false
                    captureSource: Config.performance.windowPreview ? ToplevelManager.toplevels.values.find(
                        t => `0x${t.HyprlandToplevel.address}` === card.modelData.address) ?? null : null
                }
                Image {
                    anchors.centerIn: preview
                    visible: !preview.hasContent
                    width: 56
                    height: 56
                    source: card.icon
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: {
                        if (!initialHover.running) root.selected = card.index;
                    }
                    onClicked: {
                        root.selected = card.index;
                        root.commit();
                    }
                }
            }
        }
    }
}
