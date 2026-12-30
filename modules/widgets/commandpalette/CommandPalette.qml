pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.design as UI
import qs.modules.theme
import qs.modules.components
import qs.modules.globals
import qs.config
import "../../design/Symbols.js" as Symbols
import qs.modules.widgets.dashboard.widgets
import qs.modules.widgets.dashboard.controls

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

    visible: GlobalStates.commandPaletteVisible
    color: "transparent"

    // Let the system authentication dialog take focus without remapping Settings.
    WlrLayershell.layer: GlobalStates.biometricAuthorizationPending ? WlrLayer.Bottom : WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible && !GlobalStates.biometricAuthorizationPending
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: GlobalStates.biometricAuthorizationPending ? emptyRegion : null
    Region { id: emptyRegion }
    exclusionMode: ExclusionMode.Ignore

    readonly property int currentTab: GlobalStates.commandPaletteTab
    readonly property var sections: ["Apps", "Files", "Settings"]
    property bool listMode: false

    function selectSection(index) {
        widgetsLoader.item?.dismissOptions();
        GlobalStates.commandPaletteTab = index;
        focusCurrentTab();
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible
        autoRepeat: false
        onActivated: {
            if (widgetsLoader.item?.optionsOpen) widgetsLoader.item.dismissOptions();
            else GlobalStates.commandPaletteVisible = false;
        }
    }

    Shortcut {
        sequence: "Shift+Return"
        enabled: root.visible && root.currentTab === 0 && !sharedSearch.inputMethodComposing
        onActivated: widgetsLoader.item?.showOptions()
    }

    Shortcut {
        sequence: "Alt+Right"
        enabled: root.visible
        onActivated: root.cycleTab(1)
    }

    Shortcut {
        sequence: "Alt+Left"
        enabled: root.visible
        onActivated: root.cycleTab(-1)
    }

    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.visible
        onActivated: root.cycleTab(1)
    }

    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.visible
        onActivated: root.cycleTab(-1)
    }

    readonly property var searchPlaceholders: [
        "Search apps",
        "Search files",
        "Search settings"
    ]

    // Route the shared field's text to whichever tab is showing. Apps also mirrors
    // into GlobalStates because its launcher already reads from there.
    function applySearch(text) {
        if (root.currentTab === 0)
            GlobalStates.launcherSearchText = text;
        else if (root.currentTab === 2 && settingsLoader.item)
            settingsLoader.item.searchQuery = text;
    }

    function cycleTab(delta) {
        root.selectSection((root.currentTab + delta + sections.length) % sections.length);
    }

    function currentTabItem() {
        if (root.currentTab === 0)
            return widgetsLoader.item;
        if (root.currentTab === 1)
            return filesLoader.item;
        if (root.currentTab === 2)
            return settingsLoader.item;
        return null;
    }

    property int _focusAttempts: 0

    Timer {
        id: focusRetryTimer
        interval: 40
        repeat: true
        onTriggered: {
            if (!root.visible || sharedSearch.activeFocus || root._focusAttempts >= 10) {
                stop();
                return;
            }
            root._focusAttempts++;
            sharedSearch.forceActiveFocus();
        }
    }

    function focusCurrentTab() {
        root._focusAttempts = 0;
        Qt.callLater(() => sharedSearch.forceActiveFocus());
        focusRetryTimer.restart();
    }

    onVisibleChanged: {
        if (!visible) {
            widgetsLoader.item?.dismissOptions();
        }
        GlobalStates.resetPaletteHover();
        if (visible) {
            focusCurrentTab();
        } else {
            // Clearing the field also routes "" through applySearch, which resets the
            // active tab's own searchText and the launcher state it mirrors.
            sharedSearch.text = "";
            GlobalStates.clearLauncherState();
        }
    }

    onCurrentTabChanged: {
        if (settingsLoader.item) settingsLoader.item.searchQuery = "";
        sharedSearch.text = "";
        if (visible) {
            focusCurrentTab();
        }
    }

    // Prefix shortcuts open standalone pickers or switch sections.
    Connections {
        target: GlobalStates
        function onLauncherSearchTextChanged() {
            if (!root.visible || root.currentTab !== 0) {
                return;
            }
            const text = GlobalStates.launcherSearchText;
            const clipPrefix = (Config.prefix && Config.prefix.clipboard ? Config.prefix.clipboard : "cc") + " ";
            const emojiPrefix = (Config.prefix && Config.prefix.emoji ? Config.prefix.emoji : "ee") + " ";
            if (text === clipPrefix || text === "clip ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.clipboardVisible = true;
            } else if (text === emojiPrefix || text === "emoji ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.commandPaletteVisible = false;
                GlobalStates.emojiVisible = true;
            } else if (text === "settings " || text === "setting " || text === "config ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.commandPaletteTab = 2;
            } else if (text === "audio " || text === "sound " || text === "vol ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.commandPaletteTab = 2;
                if (settingsLoader.item) {
                    settingsLoader.item.selectResult(2);
                }
            }
        }
    }

    // click outside the palette card to dismiss
    MouseArea {
        anchors.fill: parent
        onClicked: GlobalStates.commandPaletteVisible = false
    }

    UI.Surface {
        id: background
        anchors.centerIn: parent
        width: Math.min(1080, parent.width - 48)
        height: Math.min(670, parent.height - 48)
        border.color: Qt.alpha(UI.Design.ink, 0.11)

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        readonly property int contentInset: 20
        readonly property int footerSpace: footer.height + UI.Design.inset

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: background.contentInset
            anchors.bottomMargin: background.contentInset + background.footerSpace
            spacing: UI.Design.inset

            RowLayout {
                visible: root.currentTab === 0 || root.currentTab === 1
                Layout.fillWidth: true
                spacing: 12

                UI.UiLabel {
                    Layout.fillWidth: true
                    text: root.sections[root.currentTab]
                    font.pixelSize: UI.Design.bodySize + 14
                    font.weight: Font.Bold
                    font.letterSpacing: 0.4
                }

                Item {
                    id: headerSearch
                    Layout.preferredWidth: Math.min(340, background.width * 0.36)
                    Layout.preferredHeight: 40

                    UI.Surface {
                        parent: root.currentTab === 2 && settingsLoader.item
                            ? settingsLoader.item.searchHost : headerSearch
                        anchors.fill: parent
                        inset: true
                        radius: UI.Design.rowRadius

                        UI.Glyph {
                            text: Symbols.search
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            size: 18
                            color: UI.Design.secondary
                        }

                        TextField {
                            id: sharedSearch
                            focus: true
                            anchors.fill: parent
                            anchors.leftMargin: 38
                            anchors.rightMargin: 8
                            background: null
                            color: Colors.overBackground
                            placeholderTextColor: Colors.outline
                            leftPadding: 0
                            selectionColor: Qt.alpha(UI.Design.accent, 0.35)
                            selectedTextColor: UI.Design.ink
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(1)
                            placeholderText: root.searchPlaceholders[root.currentTab]
                            text: ""

                            onTextChanged: {
                                GlobalStates.resetPaletteHover();
                                root.applySearch(text);
                            }

                            Keys.onEscapePressed: {
                                if (widgetsLoader.item?.optionsOpen) widgetsLoader.item.dismissOptions();
                                else GlobalStates.commandPaletteVisible = false;
                            }

                            // Delegate result navigation while the search field retains focus.
                            Keys.onUpPressed: event => {
                                GlobalStates.resetPaletteHover();
                                const t = root.currentTabItem();
                                if (t && t.navUp)
                                    t.navUp();
                                else if (t && typeof t.selectPrevious === "function")
                                    t.selectPrevious();
                                event.accepted = true;
                            }

                            Keys.onDownPressed: event => {
                                GlobalStates.resetPaletteHover();
                                const t = root.currentTabItem();
                                if (t && t.navDown)
                                    t.navDown();
                                else if (t && typeof t.selectNext === "function")
                                    t.selectNext();
                                event.accepted = true;
                            }

                            onAccepted: {
                                const t = root.currentTabItem();
                                if (t && t.navAccept)
                                    t.navAccept();
                                else if (t && typeof t.activateCurrent === "function")
                                    t.activateCurrent();
                            }

                            // Keep cursor editing available while searching.
                            Keys.onLeftPressed: event => {
                                if (sharedSearch.text.length === 0) {
                                    GlobalStates.resetPaletteHover();
                                    if (root.currentTab === 0 && !root.listMode && widgetsLoader.item)
                                        widgetsLoader.item.moveSelection(-1);
                                    else
                                        root.cycleTab(-1);
                                    event.accepted = true;
                                } else {
                                    event.accepted = false;
                                }
                            }

                            Keys.onRightPressed: event => {
                                if (sharedSearch.text.length === 0) {
                                    GlobalStates.resetPaletteHover();
                                    if (root.currentTab === 0 && !root.listMode && widgetsLoader.item)
                                        widgetsLoader.item.moveSelection(1);
                                    else
                                        root.cycleTab(1);
                                    event.accepted = true;
                                } else {
                                    event.accepted = false;
                                }
                            }
                        }
                    }
                }

                UI.Pill {
                    visible: root.currentTab === 0 && widgetsLoader.item !== null
                    id: layoutSwitch
                    Layout.preferredWidth: 88
                    glyph: root.listMode ? Icons.list : Icons.squaresFour
                    text: root.listMode ? "List" : "Icons"
                    hint: root.listMode ? "Switch to icons" : "Switch to list"
                    focusPolicy: Qt.NoFocus
                    onClicked: {
                        root.listMode = !root.listMode;
                        sharedSearch.forceActiveFocus();
                    }
                }
            }

            StackLayout {
                id: contentStack
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: root.currentTab

                Loader {
                    id: widgetsLoader
                    active: root.currentTab === 0 || widgetsLoader.status === Loader.Ready
                    sourceComponent: WidgetsTab {
                        listMode: root.listMode
                        leftPanelWidth: 0
                        showSearch: false
                    }
                }

                Loader {
                    id: filesLoader
                    active: root.visible && root.currentTab === 1
                    sourceComponent: FilesTab {
                        searchText: sharedSearch.text
                    }
                }

                Loader {
                    id: settingsLoader
                    active: root.currentTab === 2 || settingsLoader.status === Loader.Ready
                    sourceComponent: SettingsTab {
                        onSearchFocusRequested: root.focusCurrentTab()
                    }
                    onLoaded: {
                        if (root.currentTab === 2)
                            root.focusCurrentTab();
                    }
                }
            }
        }

        RowLayout {
            id: footer
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: background.contentInset
            width: parent.width - background.contentInset * 2
            spacing: 4

            Repeater {
                model: root.sections
                UI.Pill {
                    id: sectionButton
                    required property int index
                    required property string modelData
                    Layout.preferredHeight: UI.Design.controlHeight - 4
                    Layout.preferredWidth: Layout.preferredHeight
                    symbol: true
                    text: [Icons.apps, Icons.folder, Icons.gear][index]
                    hint: modelData
                    selected: index === root.currentTab
                    flat: true
                    pixels: 19
                    Accessible.checked: selected
                    onClicked: root.selectSection(index)

                    StyledToolTip {
                        show: sectionButton.hovered || sectionButton.visualFocus
                        tooltipText: sectionButton.hint
                    }
                }
            }

            Item { Layout.fillWidth: true }
            PaletteControls { visible: root.currentTab === 0 }
        }
    }
}
