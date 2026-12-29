pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.pins
import qs.modules.design as UI
import qs.modules.theme
import qs.modules.components
import qs.modules.globals
import qs.config
import "../../design/Symbols.js" as Symbols
import qs.modules.widgets.dashboard.widgets
import qs.modules.widgets.dashboard.clipboard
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

    // Keep the drag source mapped, but let the application below receive the drop.
    readonly property bool exporting: clipboardLoader.item?.exporting ?? false
    mask: Region { item: root.exporting ? null : root.contentItem }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible && !exporting ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    readonly property int currentTab: GlobalStates.commandPaletteTab
    readonly property var sections: ["Apps", "Clipboard", "Files", "Settings"]
    property bool listMode: false

    function selectSection(index) {
        sectionMenu.close();
        GlobalStates.commandPaletteTab = index;
        focusCurrentTab();
    }

    Shortcut {
        sequence: "Escape"
        enabled: !sectionMenu.visible
        autoRepeat: false
        onActivated: {
            if (viewer.active && !viewer.closing) viewer.close();
            else if (widgetsLoader.item?.optionsOpen) widgetsLoader.item.dismissOptions();
            else GlobalStates.commandPaletteVisible = false;
        }
    }

    Shortcut {
        sequence: "Shift+Return"
        enabled: root.visible && root.currentTab === 0 && !viewer.active && !sharedSearch.inputMethodComposing
        onActivated: widgetsLoader.item?.showOptions()
    }

    Shortcut {
        sequence: "Alt+Right"
        enabled: root.visible && !viewer.active
        onActivated: root.cycleTab(1)
    }

    Shortcut {
        sequence: "Alt+Left"
        enabled: root.visible && !viewer.active
        onActivated: root.cycleTab(-1)
    }

    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.visible && !viewer.active
        onActivated: root.cycleTab(1)
    }

    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.visible && !viewer.active
        onActivated: root.cycleTab(-1)
    }

    readonly property var searchPlaceholders: [
        "Search apps",
        "Search clipboard",
        "Search files",
        "Search settings"
    ]

    // Route the shared field's text to whichever tab is showing. Apps also mirrors
    // into GlobalStates because its launcher already reads from there.
    function applySearch(text) {
        const item = root.currentTabItem();
        if (root.currentTab === 0) {
            GlobalStates.launcherSearchText = text;
            return;
        }
        if (root.currentTab === 2) return; // Files binds directly to sharedSearch.
        if (item && item.searchText !== undefined) {
            item.searchText = text;
        }
        if (item && item.searchQuery !== undefined) {
            item.searchQuery = text;
        }
    }

    function cycleTab(delta) {
        root.selectSection((root.currentTab + delta + sections.length) % sections.length);
    }

    function currentTabItem() {
        if (root.currentTab === 0)
            return widgetsLoader.item;
        if (root.currentTab === 1)
            return clipboardLoader.item;
        if (root.currentTab === 2)
            return filesLoader.item;
        if (root.currentTab === 3)
            return settingsLoader.item;
        return null;
    }

    property int _focusAttempts: 0

    Timer {
        id: focusRetryTimer
        interval: 40
        repeat: true
        onTriggered: {
            if (!root.visible || viewer.active || sharedSearch.activeFocus || root._focusAttempts >= 10) {
                stop();
                return;
            }
            root._focusAttempts++;
            sharedSearch.forceActiveFocus();
        }
    }

    function focusCurrentTab() {
        root._focusAttempts = 0;
        Qt.callLater(() => { if (!viewer.active) sharedSearch.forceActiveFocus(); });
        focusRetryTimer.restart();
    }

    onVisibleChanged: {
        if (!visible) {
            sectionMenu.close();
            viewer.reset();
            widgetsLoader.item?.dismissOptions();
        }
        GlobalStates.resetPaletteHover();
        if (visible) {
            focusCurrentTab();
            if (root.currentTab === 1 && clipboardLoader.item && typeof clipboardLoader.item.resetToTop === "function") {
                clipboardLoader.item.resetToTop();
            }
        } else {
            // Clearing the field also routes "" through applySearch, which resets the
            // active tab's own searchText and the launcher state it mirrors.
            sharedSearch.text = "";
            GlobalStates.clearLauncherState();
        }
    }

    onCurrentTabChanged: {
        sectionMenu.close();
        viewer.reset();
        sharedSearch.text = "";
        if (visible) {
            focusCurrentTab();
            if (root.currentTab === 1 && clipboardLoader.item && typeof clipboardLoader.item.resetToTop === "function") {
                clipboardLoader.item.resetToTop();
            }
        }
    }

    // prefix jump to clipboard or emoji tab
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
                GlobalStates.commandPaletteTab = 1;
            } else if (text === emojiPrefix || text === "emoji ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.commandPaletteVisible = false;
                GlobalStates.emojiVisible = true;
            } else if (text === "settings " || text === "setting " || text === "config ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.commandPaletteTab = 3;
            } else if (text === "audio " || text === "sound " || text === "vol ") {
                if (widgetsLoader.item)
                    widgetsLoader.item.clearSearch();
                GlobalStates.commandPaletteTab = 3;
                if (settingsLoader.item) {
                    settingsLoader.item.currentSection = 2;
                }
            }
        }
    }

    Process {
        id: openProcess
        running: false
    }

    function openItem(itemId, items, currentContent, getFilePathFromUri, isUrl) {
        for (var i = 0; i < items.length; i++) {
            if (items[i].id === itemId) {
                var item = items[i];
                var content = currentContent || item.preview;

                if (item.isFile) {
                    var filePath = getFilePathFromUri(content);
                    if (filePath) {
                        openProcess.command = ["xdg-open", filePath];
                        openProcess.running = true;
                    }
                } else if (item.isImage && item.binaryPath) {
                    openProcess.command = ["xdg-open", item.binaryPath];
                    openProcess.running = true;
                } else if (isUrl(content)) {
                    openProcess.command = ["xdg-open", content.trim()];
                    openProcess.running = true;
                }
                break;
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
        enabled: !viewer.active
        opacity: root.exporting ? 0 : Math.max(0, 1 - viewer.progress * 2)
        anchors.centerIn: parent
        width: Math.min(1080, parent.width - 48)
        height: Math.min(670, parent.height - 48)
        border.color: Qt.alpha(UI.Design.ink, 0.11)

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: UI.Design.inset

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                UI.Pill {
                    id: heading
                    flat: true
                    focusPolicy: Qt.NoFocus
                    hint: root.sections[root.currentTab] + " · Switch section"
                    implicitWidth: titleRow.implicitWidth + 16
                    implicitHeight: titleRow.implicitHeight + 8
                    Layout.leftMargin: -8
                    contentItem: Row {
                        id: titleRow
                        leftPadding: 8
                        spacing: UI.Design.gap
                        UI.UiLabel {
                            text: root.sections[root.currentTab]
                            font.pixelSize: UI.Design.bodySize + 14
                            font.weight: Font.Bold
                            font.letterSpacing: 0.4
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        UI.Glyph {
                            text: Icons.caretDown
                            size: 16
                            color: heading.hovered ? UI.Design.ink : UI.Design.secondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    onClicked: {
                        widgetsLoader.item?.dismissOptions();
                        sectionMenu.open();
                    }

                    Popup {
                        id: sectionMenu
                        y: heading.height + 4
                        width: Math.max(200, sectionChoices.implicitWidth + 32)
                        padding: 8
                        focus: true
                        modal: true
                        dim: false
                        onClosed: if (root.visible) root.focusCurrentTab()
                        background: UI.Surface {
                            inset: true
                            border.color: Qt.alpha(UI.Design.ink, 0.12)
                        }
                        contentItem: ColumnLayout {
                            id: sectionChoices
                            spacing: 4
                            Repeater {
                                model: root.sections
                                UI.Pill {
                                    id: choice
                                    required property int index
                                    required property string modelData
                                    Layout.fillWidth: true
                                    text: modelData
                                    flat: true
                                    selected: index === root.currentTab
                                    tint: Qt.alpha(UI.Design.accent, 0.16)
                                    foreground: selected ? UI.Design.accent : UI.Design.ink
                                    contentItem: RowLayout {
                                        spacing: 10
                                        UI.Glyph {
                                            Layout.leftMargin: 12
                                            text: [Icons.apps, Icons.clipboard, Icons.folder, Icons.gear][choice.index]
                                            size: 17
                                            color: choice.foreground
                                        }
                                        UI.UiLabel {
                                            Layout.fillWidth: true
                                            text: choice.text
                                            color: choice.foreground
                                        }
                                    }
                                    onClicked: root.selectSection(index)
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                UI.Surface {
                    inset: true
                    Layout.preferredWidth: Math.min(340, background.width * 0.36)
                    Layout.preferredHeight: 40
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

            // Tab content. Each tab loads on first use and then stays loaded, so
            // switching keeps its search text and scroll position without paying
            // for all three up front (ClipboardTab alone is ~3.6k lines).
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
                    id: clipboardLoader
                    active: (root.visible && root.currentTab === 1) || clipboardLoader.status === Loader.Ready
                    asynchronous: !root.visible
                    sourceComponent: ClipboardTab {
                        imageViewer: viewer
                        onPinRequested: image => root.pinImage(image)
                        leftPanelWidth: Math.max(244, Math.min(292, contentStack.width * 0.35))
                        showSearch: false
                        onBackspaceOnEmpty: GlobalStates.commandPaletteTab = 0
                        onRequestOpenItem: (itemId, items, currentContent, filePathGetter, urlChecker) => {
                            root.openItem(itemId, items, currentContent, filePathGetter, urlChecker);
                        }
                    }
                    onLoaded: {
                        if (root.currentTab === 1) {
                            root.focusCurrentTab();
                            if (clipboardLoader.item && typeof clipboardLoader.item.resetToTop === "function") {
                                clipboardLoader.item.resetToTop();
                            }
                        }
                    }
                }

                Loader {
                    id: filesLoader
                    active: root.visible && root.currentTab === 2
                    sourceComponent: FilesTab {
                        searchText: sharedSearch.text
                    }
                }

                Loader {
                    id: settingsLoader
                    active: root.currentTab === 3 || settingsLoader.status === Loader.Ready
                    sourceComponent: SettingsTab {
                        showSearch: false
                    }
                    onLoaded: {
                        if (root.currentTab === 3)
                            root.focusCurrentTab();
                    }
                }
            }

            PaletteControls {
                visible: root.currentTab === 0
                Layout.alignment: Qt.AlignRight
            }
        }
    }

    property var pins: []
    readonly property var selectedClip: clipboardLoader.item?.currentSelectedItem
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
        GlobalStates.commandPaletteVisible = false;
    }

    function returnToClipboard(itemId: string) {
        GlobalStates.commandPaletteTab = 1;
        GlobalStates.commandPaletteVisible = true;
        Qt.callLater(() => clipboardLoader.item?.restoreImage(itemId));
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
        onReturned: root.focusCurrentTab()
        onPinRequested: root.pinImage(image)
    }
}
