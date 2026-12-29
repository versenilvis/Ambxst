import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.design as UI
import qs.modules.theme
import qs.modules.components
import qs.modules.globals
import qs.modules.services
import qs.config

Rectangle {
    id: root
    color: "transparent"
    implicitWidth: 280
    implicitHeight: 450

    property int leftPanelWidth: 0
    // See ClipboardTab: the palette owns the search field when this is false.
    property bool showSearch: true
    property bool listMode: false
    onListModeChanged: {
        dismissOptions();
        GlobalStates.resetPaletteHover();
        Qt.callLater(() => {
            if (resultsList.currentIndex >= 0)
                resultsList.positionViewAtIndex(resultsList.currentIndex, GridView.Contain);
            else
                resultsList.positionViewAtBeginning();
        });
    }
    readonly property bool optionsOpen: appLauncher.expandedItemIndex >= 0
    function dismissOptions() { appLauncher.expandedItemIndex = -1; }
    function moveSelection(delta) {
        if (!resultsList.count || root.optionsOpen) return;
        const index = appLauncher.selectedIndex < 0 ? 0
            : Math.min(resultsList.count - 1, Math.max(0, appLauncher.selectedIndex + delta));
        GlobalStates.launcherSelectedIndex = index;
        appLauncher.selectedIndex = index;
        resultsList.currentIndex = index;
        resultsList.positionViewAtIndex(index, GridView.Contain);
    }
    onVisibleChanged: if (!visible) dismissOptions()
    property alias searchText: appLauncher.searchText

    // The palette owns the visible search field, so it forwards navigation keys
    // here; re-emit them on the (hidden) internal input that already has all the
    // list-navigation wiring attached.
    function navUp() { searchInput.upPressed(); }
    function navDown() { searchInput.downPressed(); }
    function navLeft() { searchInput.leftPressed(); }
    function navRight() { searchInput.rightPressed(); }
    function navAccept() { searchInput.accepted(); }
    function showOptions() {
        if (appLauncher.selectedIndex === -1)
            root.moveSelection(0);
        searchInput.shiftAccepted();
    }


    function focusAppSearch() {
        Qt.callLater(() => {
            appLauncher.focusSearchInput();
        });
    }

    function focusSearchInput() {
        focusAppSearch();
    }

    function clearSearch() {
        appLauncher.clearSearch();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // app launcher
        Rectangle {
            id: appLauncher
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "transparent"

            property string searchText: GlobalStates.launcherSearchText
            property bool showResults: searchText.length > 0
            property int selectedIndex: GlobalStates.launcherSelectedIndex

            // options menu state
            property int expandedItemIndex: -1
            property int selectedOptionIndex: 0

            // animated model for smooth filtering
            property var filteredApps: []
            property var appsById: ({})
            readonly property bool isSearching: searchText.length > 0

            // incremental loading state
            property var pendingApps: []
            property int loadedCount: 0
            property int batchSize: 25

            Timer {
                id: incrementalLoader
                interval: 60
                repeat: true
                running: false
                onTriggered: {
                    if (appLauncher.loadedCount >= appLauncher.pendingApps.length || appLauncher.batchSize <= 0) {
                        running = false;
                        return;
                    }

                    let endIndex = Math.min(appLauncher.loadedCount + appLauncher.batchSize, appLauncher.pendingApps.length);
                    for (let i = appLauncher.loadedCount; i < endIndex; i++) {
                        let app = appLauncher.pendingApps[i];
                        appsModel.append({
                            appId: app.id,
                            appName: app.name,
                            appIcon: app.icon,
                            appComment: app.comment,
                            appExecString: app.execString,
                            appCategories: app.categories,
                            appRunInTerminal: app.runInTerminal
                        });
                    }
                    appLauncher.loadedCount = endIndex;
                }
            }

            Timer {
                id: searchDebounceTimer
                interval: 10
                repeat: false
                onTriggered: {
                    appLauncher.updateFilteredApps();
                }
            }

            function updateFilteredApps() {
                AppSearch.searchApps(searchText);
            }

            property var searchResultsList: AppSearch.searchResults
            onSearchResultsListChanged: filteredApps = searchResultsList

            onFilteredAppsChanged: {
                resultsList.contentY = 0;
                if (appLauncher.searchText.length > 0) {
                    GlobalStates.launcherSelectedIndex = 0;
                    appLauncher.selectedIndex = 0;
                    resultsList.currentIndex = 0;
                }
                updateAppsModel();
            }

            function updateAppsModel() {
                incrementalLoader.stop();
                
                let newApps = filteredApps;
                appLauncher.pendingApps = newApps;

                appsById = {};
                for (let i = 0; i < newApps.length; i++) {
                    appsById[newApps[i].id] = newApps[i];
                }
                
                let isSearch = appLauncher.searchText.length > 0;
                let targetCount = isSearch ? Math.min(25, newApps.length) : Math.min(appLauncher.batchSize, newApps.length);
                let currentCount = appsModel.count;
                let updateCount = Math.min(currentCount, targetCount);

                for (let i = 0; i < updateCount; i++) {
                    let app = newApps[i];
                    appsModel.set(i, {
                        appId: app.id,
                        appName: app.name,
                        appIcon: app.icon,
                        appComment: app.comment || "",
                        appExecString: app.execString || "",
                        appCategories: app.categories || [],
                        appRunInTerminal: app.runInTerminal || false
                    });
                }

                for (let i = currentCount; i < targetCount; i++) {
                    let app = newApps[i];
                    appsModel.append({
                        appId: app.id,
                        appName: app.name,
                        appIcon: app.icon,
                        appComment: app.comment || "",
                        appExecString: app.execString || "",
                        appCategories: app.categories || [],
                        appRunInTerminal: app.runInTerminal || false
                    });
                }

                while (appsModel.count > targetCount) {
                    appsModel.remove(appsModel.count - 1);
                }
                
                appLauncher.loadedCount = targetCount;
                
                if (!isSearch && appLauncher.loadedCount < newApps.length) {
                    incrementalLoader.start();
                }
            }

            function executeApp(appId) {
                let app = appsById[appId];
                if (app && app.execute) {
                    app.execute();
                    UsageTracker.recordUsage(appId);
                    GlobalStates.commandPaletteVisible = false;
                }
            }

            ListModel {
                id: appsModel
            }

            Component.onCompleted: {
                updateFilteredApps();
                updateAppsModel();
                focusSearchInput();
                
                UsageTracker.usageDataReady.connect(() => {
                    AppSearch.invalidateCache();
                    updateFilteredApps();
                });
            }

            onSearchTextChanged: {
                root.dismissOptions();
                if (searchText.length > 0) {
                    GlobalStates.launcherSelectedIndex = 0;
                    appLauncher.selectedIndex = 0;
                    resultsList.currentIndex = 0;
                    searchDebounceTimer.restart();
                } else {
                    searchDebounceTimer.stop();
                    GlobalStates.launcherSelectedIndex = -1;
                    appLauncher.selectedIndex = -1;
                    resultsList.currentIndex = -1;
                    updateFilteredApps();
                }
            }

            onSelectedIndexChanged: {
                if (selectedIndex === -1 && resultsList.count > 0) {
                    resultsList.contentY = 0;
                }

                if (expandedItemIndex >= 0 && selectedIndex !== expandedItemIndex) {
                    expandedItemIndex = -1;
                    selectedOptionIndex = 0;
                }
            }

            function clearSearch() {
                GlobalStates.clearLauncherState();
                searchInput.clear();
                searchInput.focusInput();
            }

            function focusSearchInput() {
                searchInput.focusInput();
            }

            Item {
                id: mainLayout
                anchors.fill: parent

                SearchInput {
                    id: searchInput
                    width: parent.width
                    anchors.top: parent.top
                    height: root.showSearch ? implicitHeight : 0
                    visible: root.showSearch
                    text: GlobalStates.launcherSearchText
                    placeholderText: "Search applications..."
                    iconText: ""

                    onSearchTextChanged: text => {
                        GlobalStates.launcherSearchText = text;
                        appLauncher.searchText = text;

                        if (text.length > 0) {
                            GlobalStates.launcherSelectedIndex = 0;
                            appLauncher.selectedIndex = 0;
                            resultsList.currentIndex = 0;

                            resultsList.contentY = 0;
                        } else {
                            GlobalStates.launcherSelectedIndex = -1;
                            appLauncher.selectedIndex = -1;
                            resultsList.currentIndex = -1;

                            resultsList.contentY = 0;
                        }
                    }

                    onAccepted: {
                        if (appLauncher.expandedItemIndex >= 0) {
                            let selectedItem = appsModel.get(appLauncher.expandedItemIndex);
                            if (selectedItem) {
                                let options = [function () {
                                        appLauncher.executeApp(selectedItem.appId);
                                        GlobalStates.commandPaletteVisible = false;
                                    }, function () {
                                        TaskbarApps.togglePin(selectedItem.appId);
                                        appLauncher.expandedItemIndex = -1;
                                    }, function () {
                                        let desktopDir = Quickshell.env("XDG_DESKTOP_DIR") || Quickshell.env("HOME") + "/Desktop";
                                        let fileName = selectedItem.appId.endsWith(".desktop") ? selectedItem.appId : (selectedItem.appId + ".desktop");
                                        let filePath = desktopDir + "/" + fileName;

                                        let desktopContent = "[Desktop Entry]\n" + "Version=1.0\n" + "Type=Application\n" + "Name=" + selectedItem.appName + "\n" + "Exec=" + selectedItem.appExecString + "\n" + "Icon=" + selectedItem.appIcon + "\n" + (selectedItem.appComment ? "Comment=" + selectedItem.appComment + "\n" : "") + (selectedItem.appCategories.length > 0 ? "Categories=" + selectedItem.appCategories.join(";") + ";\n" : "") + (selectedItem.appRunInTerminal ? "Terminal=true\n" : "Terminal=false\n");

                                        let writeCmd = "printf '%s' '" + desktopContent.replace(/'/g, "'\\''") + "' > \"" + filePath + "\" && chmod 755 \"" + filePath + "\" && gio set \"" + filePath + "\" metadata::trusted true";
                                        copyProcess.command = ["sh", "-c", writeCmd];
                                        copyProcess.running = true;
                                        appLauncher.expandedItemIndex = -1;
                                    }];

                                if (appLauncher.selectedOptionIndex >= 0 && appLauncher.selectedOptionIndex < options.length) {
                                    options[appLauncher.selectedOptionIndex]();
                                }
                            }
                        } else {
                            let targetIdx = appLauncher.selectedIndex >= 0 ? appLauncher.selectedIndex : 0;
                            if (targetIdx < appsModel.count) {
                                let selectedItem = appsModel.get(targetIdx);
                                if (selectedItem) {
                                    appLauncher.executeApp(selectedItem.appId);
                                    GlobalStates.commandPaletteVisible = false;
                                }
                            } else if (appLauncher.filteredApps.length > 0) {
                                let fallbackApp = appLauncher.filteredApps[0];
                                if (fallbackApp) {
                                    appLauncher.executeApp(fallbackApp.id);
                                    GlobalStates.commandPaletteVisible = false;
                                }
                            }
                        }
                    }

                    onShiftAccepted: {
                        if (appLauncher.selectedIndex >= 0 && appLauncher.selectedIndex < resultsList.count) {
                            if (appLauncher.expandedItemIndex === appLauncher.selectedIndex) {
                                appLauncher.expandedItemIndex = -1;
                                appLauncher.selectedOptionIndex = 0;
                            } else {
                                appLauncher.expandedItemIndex = appLauncher.selectedIndex;
                                appLauncher.selectedOptionIndex = 0;
                            }
                        }
                    }

                    onEscapePressed: {
                        if (appLauncher.expandedItemIndex >= 0) {
                            appLauncher.expandedItemIndex = -1;
                            appLauncher.selectedOptionIndex = 0;
                        } else {
                            GlobalStates.commandPaletteVisible = false;
                        }
                    }

                    onDownPressed: {
                        if (root.optionsOpen)
                            appLauncher.selectedOptionIndex = Math.min(2, appLauncher.selectedOptionIndex + 1);
                        else
                            root.moveSelection(resultsList.columns);
                    }
                    onUpPressed: {
                        if (root.optionsOpen)
                            appLauncher.selectedOptionIndex = Math.max(0, appLauncher.selectedOptionIndex - 1);
                        else
                            root.moveSelection(-resultsList.columns);
                    }
                    onPageDownPressed: root.moveSelection(resultsList.pageSize)
                    onPageUpPressed: root.moveSelection(-resultsList.pageSize)
                    onHomePressed: root.moveSelection(-resultsList.count)
                    onEndPressed: root.moveSelection(resultsList.count)
                }

                GridView {
                    id: resultsList
                    anchors.top: searchInput.bottom
                    anchors.bottom: parent.bottom
                    width: parent.width
                    clip: true
                    model: appsModel
                    currentIndex: appLauncher.selectedIndex
                    interactive: !root.optionsOpen
                    boundsBehavior: Flickable.StopAtBounds
                    UI.MenuWheel { id: appsWheel; view: resultsList }
                    readonly property int columns: root.listMode ? 1 : Math.max(1, Math.floor(width / 140))
                    readonly property int pageSize: columns * Math.max(1, Math.floor(height / cellHeight))
                    cellWidth: Math.floor(width / columns)
                    readonly property int minimumHeight: root.listMode
                        ? Math.max(56, UI.Design.bodySize * 2 + 24) : UI.Design.bodySize + 94
                    cellHeight: Math.max(minimumHeight, height / Math.max(1, Math.floor(height / minimumHeight)))
                    highlightMoveDuration: UI.Design.feedbackMs
                    highlightFollowsCurrentItem: false

                    delegate: Item {
                        id: tile
                        required property int index
                        required property string appIcon
                        required property string appName
                        required property string appComment
                        width: resultsList.cellWidth
                        height: resultsList.cellHeight
                        readonly property bool current: index === appLauncher.selectedIndex
                        Accessible.role: Accessible.Button
                        Accessible.name: appName
                        Accessible.onPressAction: activate()

                        function selectTile() {
                            GlobalStates.launcherSelectedIndex = index;
                            appLauncher.selectedIndex = index;
                            resultsList.currentIndex = index;
                        }

                        function activate() {
                            selectTile();
                            searchInput.accepted();
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: UI.Design.innerRadius
                            color: pointer.pressed ? UI.Design.selected : tile.current
                                ? Qt.alpha(UI.Design.accent, 0.16) : "transparent"
                            Behavior on color {
                                ColorAnimation { duration: pointer.pressed ? 0 : UI.Design.feedbackMs }
                            }
                        }

                        Item {
                            width: root.listMode ? UI.Design.controlHeight : 56
                            height: width
                            x: root.listMode ? 14 : (parent.width - width) / 2
                            y: root.listMode ? (parent.height - height) / 2 : (parent.height - 80) / 2
                            Image {
                                id: logo
                                anchors.fill: parent
                                source: Icons.sourceFor(tile.appIcon, "application-x-executable")
                                fillMode: Image.PreserveAspectFit
                                visible: !Config.tintIcons && status === Image.Ready
                            }
                            Loader {
                                anchors.fill: parent
                                active: Config.tintIcons && logo.status === Image.Ready
                                sourceComponent: Tinted {
                                    sourceItem: Image { source: logo.source; fillMode: Image.PreserveAspectFit }
                                }
                            }
                            UI.Glyph {
                                anchors.centerIn: parent
                                size: 36
                                visible: logo.status !== Image.Ready
                                text: Icons.apps
                            }
                        }
                        Column {
                            x: root.listMode ? UI.Design.controlHeight + 28 : 8
                            y: root.listMode ? (parent.height - height) / 2 : (parent.height - 80) / 2 + 64
                            width: parent.width - x - (root.listMode ? 56 : 8)
                            spacing: 2
                            UI.UiLabel {
                                width: parent.width
                                horizontalAlignment: root.listMode ? Text.AlignLeft : Text.AlignHCenter
                                text: tile.appName
                                font.pixelSize: UI.Design.bodySize + (root.listMode ? 1 : -1)
                                font.weight: root.listMode ? Font.DemiBold : Font.Medium
                            }
                            UI.UiLabel {
                                width: parent.width
                                visible: root.listMode && text.length > 0
                                text: tile.appComment
                                font.pixelSize: UI.Design.bodySize - 1
                                color: UI.Design.secondary
                            }
                        }
                        MouseArea {
                            id: pointer
                            anchors.fill: parent
                            hoverEnabled: !resultsList.moving && !appsWheel.active
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onPositionChanged: mouse => {
                                if (!tile.current && GlobalStates.checkPaletteHover(pointer, mouse.x, mouse.y))
                                    tile.selectTile();
                            }
                            onClicked: mouse => {
                                if (mouse.button === Qt.LeftButton) tile.activate();
                                else {
                                    tile.selectTile();
                                    searchInput.shiftAccepted();
                                }
                            }
                        }
                        StyledToolTip {
                            show: pointer.containsMouse && !root.optionsOpen && !resultsList.moving && !appsWheel.active
                            tooltipText: tile.appName + (tile.appComment ? "\n" + tile.appComment : "")
                        }
                        UI.Pill {
                            visible: tile.current
                            anchors.right: parent.right
                            anchors.rightMargin: root.listMode ? 14 : 6
                            y: root.listMode ? (parent.height - height) / 2 : 6
                            height: root.listMode ? 32 : 24
                            pixels: 16
                            symbol: true
                            text: Icons.dotsThree
                            hint: "Show actions"
                            focusPolicy: Qt.NoFocus
                            onClicked: searchInput.shiftAccepted()
                        }
                    }
                }

                MouseArea {
                    anchors.fill: resultsList
                    visible: root.optionsOpen
                    onClicked: root.dismissOptions()
                    onWheel: event => event.accepted = true

                    UI.Surface {
                        id: menu
                        readonly property var entry: appLauncher.expandedItemIndex >= 0
                            && appLauncher.expandedItemIndex < appsModel.count
                            ? appsModel.get(appLauncher.expandedItemIndex) : null
                        readonly property Item tile: resultsList.currentItem
                        width: Math.min(240, parent.width)
                        height: actions.height + 16
                        x: root.listMode ? parent.width - width - 8
                            : Math.max(0, Math.min(parent.width - width, tile?.x ?? 0))
                        readonly property real buttonY: (tile?.y ?? 0) - resultsList.contentY
                            + (root.listMode ? resultsList.cellHeight / 2 + 20 : 36)
                        y: buttonY + height <= parent.height ? buttonY : Math.max(0, buttonY - height - 40)
                        inset: true
                        border.color: Qt.alpha(UI.Design.ink, 0.14)
                        Column {
                            id: actions
                            x: 8
                            y: 8
                            width: parent.width - 16
                            UI.UiLabel {
                                width: parent.width
                                text: menu.entry?.appName ?? ""
                                leftPadding: 12
                                height: 32
                                color: UI.Design.secondary
                            }
                            Repeater {
                                model: ["Launch", menu.entry && TaskbarApps.isPinned(menu.entry.appId)
                                        ? "Unpin from dock" : "Pin to dock", "Pin to desktop"]
                                UI.Pill {
                                    required property string modelData
                                    required property int index
                                    width: actions.width
                                    id: menuAction
                                    text: modelData
                                    contentItem: UI.UiLabel {
                                        text: menuAction.text
                                        leftPadding: 12
                                        color: menuAction.foreground
                                        font.weight: Font.DemiBold
                                    }
                                    flat: true
                                    focusPolicy: Qt.NoFocus
                                    selected: appLauncher.selectedOptionIndex === index
                                    foreground: selected ? Colors.overPrimary : UI.Design.ink
                                    onHoveredChanged: if (hovered) appLauncher.selectedOptionIndex = index
                                    onClicked: {
                                        appLauncher.selectedOptionIndex = index;
                                        searchInput.accepted();
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: appsModel.count === 0 && appLauncher.searchText.length > 0
                    text: "No applications found"
                    font.family: Styling.defaultFont
                    font.pixelSize: Styling.fontSize(0)
                    color: Colors.outline
                }
            }

            Process {
                id: copyProcess
                running: false

                onExited: function (code) {}
            }
        }

    }

    Component.onCompleted: {
        Qt.callLater(focusAppSearch);
    }
}
