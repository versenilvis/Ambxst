pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.theme
import qs.modules.design as UI
import qs.modules.globals
import qs.modules.services
import "../../../design/Symbols.js" as Symbols

Item {
    id: root

    readonly property string searchText: search.text
    readonly property int cellSize: UI.Design.controlHeight + UI.Design.gap
    readonly property int columns: Math.max(1, Math.floor(width / cellSize))
    readonly property bool searching: searchText.trim().length > 0
    property bool searchPending: false
    property var hoveredEmoji: null
    property string hoveredCategory: ""
    readonly property var preview: hoveredEmoji ?? currentSelectedEmoji

    property var recentEmojis: []
    property var groupMap: ({})
    property var rowsData: []
    property var flatVisibleEmojis: []
    property int focusedFlatIndex: 0
    property string activeCategoryId: recentEmojis.length > 0 ? "recent" : "Smileys & Emotion"

    readonly property var currentSelectedEmoji: (focusedFlatIndex >= 0 && focusedFlatIndex < flatVisibleEmojis.length) ? flatVisibleEmojis[focusedFlatIndex] : null

    onFocusedFlatIndexChanged: {
        if (flatVisibleEmojis && focusedFlatIndex >= 0 && focusedFlatIndex < flatVisibleEmojis.length) {
            var em = flatVisibleEmojis[focusedFlatIndex];
            if (em && em.categoryId && em.categoryId !== activeCategoryId) {
                activeCategoryId = em.categoryId;
            }
        }
    }

    // Skin tone picker state
    property var activeSkinToneEmoji: null
    property point skinTonePopupPos: Qt.point(0, 0)

    readonly property var skinTones: [
        { name: "Default", modifier: "" },
        { name: "Light", modifier: "🏻" },
        { name: "Medium-Light", modifier: "🏼" },
        { name: "Medium", modifier: "🏽" },
        { name: "Medium-Dark", modifier: "🏾" },
        { name: "Dark", modifier: "🏿" }
    ]

    // Categories with Phosphor SVG icons matching theme
    readonly property var categories: [
        { id: "recent", name: "Recent", icon: Icons.clock },
        { id: "Smileys & Emotion", name: "Smileys", icon: Icons.emoji },
        { id: "People & Body", name: "People", icon: Icons.user },
        { id: "Animals & Nature", name: "Nature", icon: Icons.cactus },
        { id: "Food & Drink", name: "Food", icon: Icons.caffeine },
        { id: "Travel & Places", name: "Travel", icon: Icons.paperPlane },
        { id: "Activities", name: "Activities", icon: Icons.gamepad },
        { id: "Objects", name: "Objects", icon: Icons.cube },
        { id: "Symbols", name: "Symbols", icon: Icons.at },
        { id: "Flags", name: "Flags", icon: Icons.globe }
    ]

    function dismiss() {
        if (activeSkinToneEmoji) activeSkinToneEmoji = null;
        else if (searchText) search.clear();
        else GlobalStates.emojiVisible = false;
    }

    onSearchTextChanged: {
        hoveredEmoji = null;
        activeSkinToneEmoji = null;
        focusedFlatIndex = 0;
        searchPending = !!searchText.trim();
        if (!searchPending) {
            searchDebounceTimer.stop();
            rebuildRows();
        } else {
            flatVisibleEmojis = [];
            rowsData = [];
            searchDebounceTimer.restart();
        }
    }

    onColumnsChanged: {
        rebuildRows();
    }

    function moveSelection(dx, dy) {
        hoveredEmoji = null;
        if (!currentSelectedEmoji) return;
        let next = focusedFlatIndex + dx;
        if (dy) {
            const row = rowsData.findIndex(item => item.type === "row"
                && focusedFlatIndex >= item.startIndex
                && focusedFlatIndex < item.startIndex + item.emojis.length);
            if (row < 0) return;
            const column = focusedFlatIndex - rowsData[row].startIndex;
            let target = row + dy;
            while (rowsData[target]?.type === "header") target += dy;
            if (!rowsData[target]) return;
            next = rowsData[target].startIndex + Math.min(column, rowsData[target].emojis.length - 1);
        }
        focusedFlatIndex = Math.max(0, Math.min(next, flatVisibleEmojis.length - 1));
        scrollToFocused();
    }

    function acceptSelection() {
        if (focusedFlatIndex >= 0 && focusedFlatIndex < flatVisibleEmojis.length) {
            copyEmoji(flatVisibleEmojis[focusedFlatIndex]);
        }
    }

    function scrollToFocused() {
        if (focusedFlatIndex < 0 || focusedFlatIndex >= flatVisibleEmojis.length) return;
        for (var i = 0; i < rowsData.length; i++) {
            var item = rowsData[i];
            if (item.type === "row" && focusedFlatIndex >= item.startIndex && focusedFlatIndex < item.startIndex + item.emojis.length) {
                emojiListView.positionViewAtIndex(i, ListView.Contain);
                break;
            }
        }
    }

    function jumpToCategory(catId) {
        hoveredEmoji = null;
        activeCategoryId = catId;
        for (var i = 0; i < rowsData.length; i++) {
            var item = rowsData[i];
            if (item.type === "header" && item.categoryId === catId) {
                emojiListView.positionViewAtIndex(i, ListView.Beginning);
                for (var j = i + 1; j < rowsData.length; j++) {
                    if (rowsData[j].type === "row" && rowsData[j].emojis && rowsData[j].emojis.length > 0) {
                        focusedFlatIndex = rowsData[j].startIndex;
                        break;
                    }
                }
                break;
            }
        }
    }

    function updateCategoryFromScroll() {
        if (root.searchText.trim().length > 0 || rowsData.length === 0) return;
        var topRowIdx = emojiListView.indexAt(20, emojiListView.contentY + 20);
        if (topRowIdx >= 0 && topRowIdx < rowsData.length) {
            var item = rowsData[topRowIdx];
            if (item && item.categoryId && item.categoryId !== activeCategoryId) {
                activeCategoryId = item.categoryId;
            }
        }
    }

    function tonedEmoji(item, modifier) {
        const base = item.baseEmoji || item.emoji;
        if (!modifier) return base;
        // Insert after the first Unicode scalar, before any joined emoji.
        const end = base.codePointAt(0) > 0xffff ? 2 : 1;
        return base.slice(0, end) + modifier + base.slice(end).replace(/^\uFE0F/, "");
    }

    function copyEmoji(emojiObj, modifier) {
        const char = modifier === undefined ? emojiObj.emoji : tonedEmoji(emojiObj, modifier);

        activeSkinToneEmoji = null;
        addToRecent(emojiObj, char);
        ClipboardService.copyAndTypeEmoji(char);

        GlobalStates.emojiVisible = false;
        GlobalStates.commandPaletteVisible = false;
    }

    function addToRecent(emojiObj, usedChar) {
        var baseEmoji = emojiObj.baseEmoji || emojiObj.emoji;
        var updated = [];
        
        var newEntry = {
            emoji: usedChar || baseEmoji,
            baseEmoji: baseEmoji,
            name: emojiObj.name,
            slug: emojiObj.slug,
            group: emojiObj.group,
            search: emojiObj.search,
            skin_tone_support: emojiObj.skin_tone_support
        };

        updated.push(newEntry);

        for (var i = 0; i < recentEmojis.length; i++) {
            if (recentEmojis[i].emoji !== newEntry.emoji && updated.length < 30) {
                updated.push(recentEmojis[i]);
            }
        }

        recentEmojis = updated;
        saveRecentEmojis();
        rebuildRows();
    }

    function clearRecentEmojis() {
        recentEmojis = [];
        saveRecentEmojis();
        rebuildRows();
    }

    function buildSearchRows(filtered) {
        searchPending = false;
        var rows = [];
        var flat = [];
        var cols = Math.max(1, root.columns);

        if (filtered.length) rows.push({
            type: "header",
            categoryId: "search",
            title: `Results · ${filtered.length}`,
            canClear: false
        });

        for (var r = 0; r < filtered.length; r += cols) {
            var chunk = filtered.slice(r, r + cols);
            var rowStartIndex = flat.length;
            for (var c = 0; c < chunk.length; c++) {
                var item = chunk[c];
                item.flatIndex = flat.length;
                item.categoryId = item.group || "Smileys & Emotion";
                flat.push(item);
            }
            rows.push({
                type: "row",
                categoryId: chunk[0].categoryId,
                startIndex: rowStartIndex,
                emojis: chunk
            });
        }

        flatVisibleEmojis = flat;
        rowsData = rows;
        emojiListView.positionViewAtBeginning();
        if (flat.length > 0) {
            focusedFlatIndex = 0;
            if (flat[0] && flat[0].categoryId) {
                activeCategoryId = flat[0].categoryId;
            }
        }
    }

    function rebuildRows() {
        var q = searchText.trim();
        if (q.length > 0) {
            searchDebounceTimer.restart();
            return;
        }

        var rows = [];
        var flat = [];
        var cols = Math.max(1, root.columns);
            // Categorized mode
            // 1. Recently used
            if (recentEmojis.length > 0) {
                rows.push({
                    type: "header",
                    categoryId: "recent",
                    title: "Recently Used",
                    canClear: true
                });

                for (var r = 0; r < recentEmojis.length; r += cols) {
                    var chunk = recentEmojis.slice(r, r + cols);
                    var rowStartIndex = flat.length;
                    for (var c = 0; c < chunk.length; c++) {
                        var e = chunk[c];
                        e.flatIndex = flat.length;
                        e.categoryId = "recent";
                        flat.push(e);
                    }
                    rows.push({
                        type: "row",
                        categoryId: "recent",
                        startIndex: rowStartIndex,
                        emojis: chunk
                    });
                }
            }

            // 2. Categories
            for (var g = 1; g < categories.length; g++) {
                var cat = categories[g];
                var list = groupMap[cat.id] || [];
                if (list.length === 0) continue;

                rows.push({
                    type: "header",
                    categoryId: cat.id,
                    title: cat.name,
                    canClear: false
                });

                for (var r = 0; r < list.length; r += cols) {
                    var chunk = list.slice(r, r + cols);
                    var rowStartIndex = flat.length;
                    for (var c = 0; c < chunk.length; c++) {
                        var e = chunk[c];
                        e.flatIndex = flat.length;
                        e.categoryId = cat.id;
                        flat.push(e);
                    }
                    rows.push({
                        type: "row",
                        categoryId: cat.id,
                        startIndex: rowStartIndex,
                        emojis: chunk
                    });
                }
            }

        flatVisibleEmojis = flat;
        rowsData = rows;
        emojiListView.positionViewAtBeginning();
        focusedFlatIndex = 0;
        if (flat.length > 0) {
            if (flat[focusedFlatIndex] && flat[focusedFlatIndex].categoryId) {
                activeCategoryId = flat[focusedFlatIndex].categoryId;
            }
        } else {
            activeCategoryId = recentEmojis.length > 0 ? "recent" : "Smileys & Emotion";
        }
    }

    // debounce timer for search query
    Timer {
        id: searchDebounceTimer
        interval: 30
        repeat: false
        onTriggered: {
            var q = root.searchText.trim();
            if (q.length > 0) {
                DaemonClient.sendCommand({ type: "search_emojis", query: q, limit: 120 });
            }
        }
    }

    // daemon event connection for emojis
    Connections {
        target: DaemonClient
        function onEmojiGroupsReceived(data) {
            if (!data) return;
            root.groupMap = data;
            if (root.searchText.trim().length === 0) {
                root.rebuildRows();
            }
        }
        function onEmojiSearchResultsReceived(data) {
            if (!data) return;
            if (root.searchText.trim().length > 0) {
                root.buildSearchRows(data);
            }
        }
        function onDaemonConnectedChanged() {
            if (DaemonClient.daemonConnected && Object.keys(root.groupMap).length === 0) {
                DaemonClient.sendCommand({ type: "get_all_emojis" });
            }
        }
    }

    Component.onCompleted: {
        DaemonClient.sendCommand({ type: "get_all_emojis" });
    }

    // Load recents
    Process {
        id: recentProcess
        running: true
        command: ["bash", "-c", "cat " + Quickshell.dataDir + "/emojis.json 2>/dev/null || echo '[]'"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    root.recentEmojis = JSON.parse(text.trim());
                } catch (e) {
                    root.recentEmojis = [];
                }
                root.rebuildRows();
            }
        }
    }

    Process {
        id: saveProcess
        running: false
    }

    function saveRecentEmojis() {
        var jsonStr = JSON.stringify(recentEmojis, null, 2);
        saveProcess.command = ["bash", "-c", "mkdir -p '" + Quickshell.dataDir + "' && cat << 'EOF' > '" + Quickshell.dataDir + "/emojis.json'\n" + jsonStr + "\nEOF"];
        saveProcess.running = true;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: UI.Design.gap

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.cellSize
            color: UI.Design.raised
            radius: UI.Design.innerRadius

            UI.Glyph {
                anchors.left: parent.left
                anchors.leftMargin: 13
                anchors.verticalCenter: parent.verticalCenter
                text: Symbols.search
                color: UI.Design.secondary
            }
            TextField {
                id: search
                anchors.fill: parent
                anchors.leftMargin: root.cellSize
                anchors.rightMargin: root.cellSize
                padding: 0
                background: null
                focus: true
                Component.onCompleted: forceActiveFocus()
                placeholderText: "Search emoji"
                Accessible.name: placeholderText
                placeholderTextColor: UI.Design.secondary
                color: UI.Design.ink
                selectionColor: UI.Design.selected
                selectedTextColor: UI.Design.ink
                font.family: UI.Design.displayFont
                font.pixelSize: UI.Design.bodySize + 3
                onAccepted: root.acceptSelection()
                Keys.onPressed: event => {
                    if (inputMethodComposing) return;
                    switch (event.key) {
                    case Qt.Key_Escape: root.dismiss(); break;
                    case Qt.Key_Left: root.moveSelection(-1, 0); break;
                    case Qt.Key_Right: root.moveSelection(1, 0); break;
                    case Qt.Key_Up: root.moveSelection(0, -1); break;
                    case Qt.Key_Down: root.moveSelection(0, 1); break;
                    default: return;
                    }
                    event.accepted = true;
                }
            }
            UI.Pill {
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                symbol: true
                flat: true
                text: Icons.cancel
                pixels: 15
                foreground: UI.Design.secondary
                focusPolicy: Qt.NoFocus
                hint: search.text ? "Clear search" : "Close"
                onClicked: root.dismiss()
            }
        }

        ListView {
            id: emojiListView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            UI.MenuWheel { id: emojiWheel; view: emojiListView }
            model: root.rowsData
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            onContentYChanged: if (moving || emojiWheel.active) root.updateCategoryFromScroll()

            delegate: Item {
                id: line
                required property var modelData
                width: emojiListView.width
                height: modelData.type === "header" ? UI.Design.controlHeight : root.cellSize

                UI.UiLabel {
                    visible: line.modelData.type === "header"
                    anchors.left: parent.left
                    anchors.leftMargin: UI.Design.gap
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData.title ?? ""
                    font.weight: Font.DemiBold
                }
                UI.Pill {
                    visible: !!line.modelData.canClear
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    flat: true
                    foreground: UI.Design.secondary
                    pixels: UI.Design.bodySize - 2
                    focusPolicy: Qt.NoFocus
                    text: "Clear"
                    hint: "Clear recent emoji"
                    onClicked: root.clearRecentEmojis()
                }
                Row {
                    Repeater {
                        model: line.modelData.emojis ?? []
                        delegate: Rectangle {
                            id: cell
                            required property var modelData
                            width: emojiListView.width / root.columns
                            height: root.cellSize
                            radius: UI.Design.rowRadius
                            readonly property bool selected: root.focusedFlatIndex === modelData.flatIndex
                            color: mouse.pressed ? UI.Design.selected
                                : mouse.containsMouse ? Qt.alpha(UI.Design.ink, 0.15)
                                : selected ? UI.Design.raised : "transparent"
                            border.color: selected ? Qt.alpha(UI.Design.ink, 0.35) : "transparent"
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.name
                            Accessible.onPressAction: root.copyEmoji(modelData)

                            Text {
                                anchors.centerIn: parent
                                text: cell.modelData.emoji
                                font.pixelSize: 27
                            }
                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true
                                onPositionChanged: root.hoveredEmoji = cell.modelData
                                onExited: if (root.hoveredEmoji === cell.modelData) root.hoveredEmoji = null
                                onClicked: event => {
                                    if (event.button === Qt.LeftButton) {
                                        root.copyEmoji(cell.modelData);
                                    } else if (cell.modelData.skin_tone_support) {
                                        root.skinTonePopupPos = cell.mapToItem(root, width / 2, 0);
                                        root.activeSkinToneEmoji = cell.modelData;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            UI.UiLabel {
                anchors.centerIn: parent
                visible: root.searching && !root.searchPending && !root.rowsData.length
                color: UI.Design.secondary
                text: "No emoji found"
            }
        }

        Rectangle {
            visible: root.flatVisibleEmojis.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(UI.Design.ink, 0.1)
        }

        RowLayout {
            visible: root.flatVisibleEmojis.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: root.cellSize
            Layout.leftMargin: UI.Design.gap
            Layout.rightMargin: UI.Design.gap
            spacing: 12
            Text {
                text: root.preview?.emoji ?? ""
                font.pixelSize: 35
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: root.preview?.name ?? ""
                    font.weight: Font.DemiBold
                }
                UI.UiLabel {
                    Layout.fillWidth: true
                    color: UI.Design.secondary
                    text: root.preview?.slug ? ":" + root.preview.slug + ":" : ""
                    font.pixelSize: UI.Design.bodySize - 2
                }
            }
            UI.UiLabel {
                visible: !!root.hoveredCategory || !!root.preview?.skin_tone_support
                text: root.hoveredCategory || "Right-click for tones"
                color: UI.Design.secondary
                font.pixelSize: UI.Design.bodySize - 2
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.cellSize
            radius: height / 2
            color: UI.Design.raised
            readonly property real step: (width - 8) / root.categories.length
            id: rail

            Rectangle {
                visible: !root.searching
                x: 4 + rail.step * root.categories.findIndex(cat => cat.id === root.activeCategoryId)
                y: 4
                width: rail.step
                height: parent.height - 8
                radius: height / 2
                color: UI.Design.ink
                Behavior on x {
                    enabled: UI.Design.motion > 0 && visible
                    NumberAnimation { duration: UI.Design.slideMs; easing.type: Easing.OutCubic }
                }
            }
            Row {
                x: 4
                y: 4
                Repeater {
                    model: root.categories
                    UI.Pill {
                        required property var modelData
                        width: rail.step
                        height: rail.height - 8
                        flat: true
                        symbol: true
                        focusPolicy: Qt.NoFocus
                        enabled: modelData.id !== "recent" || root.recentEmojis.length > 0
                        text: modelData.icon
                        hint: modelData.name
                        filled: !root.searching && root.activeCategoryId === modelData.id
                        foreground: filled ? UI.Design.surface : hovered ? UI.Design.ink : UI.Design.secondary
                        onHoveredChanged: {
                            if (hovered) root.hoveredCategory = hint;
                            else if (root.hoveredCategory === hint) root.hoveredCategory = "";
                        }
                        onClicked: {
                            search.clear();
                            root.jumpToCategory(modelData.id);
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: tones
        visible: !!root.activeSkinToneEmoji
        focus: true
        modal: true
        dim: false
        padding: 6
        x: Math.max(0, Math.min(root.width - width, root.skinTonePopupPos.x - width / 2))
        y: Math.max(0, root.skinTonePopupPos.y - height - 4)
        onClosed: {
            root.activeSkinToneEmoji = null;
            search.forceActiveFocus();
        }
        background: Rectangle {
            color: UI.Design.raised
            radius: UI.Design.innerRadius
            border.color: UI.Design.selected
        }
        contentItem: Row {
            Repeater {
                model: root.skinTones
                Button {
                    id: tone
                    required property var modelData
                    width: Math.min(root.cellSize, (root.width - 12) / root.skinTones.length)
                    padding: 0
                    height: root.cellSize
                    Accessible.name: modelData.name
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: Rectangle {
                        radius: UI.Design.rowRadius
                        color: parent.hovered || parent.visualFocus ? UI.Design.selected : "transparent"
                    }
                    contentItem: Text {
                        text: root.activeSkinToneEmoji
                            ? root.tonedEmoji(root.activeSkinToneEmoji, tone.modelData.modifier) : ""
                        font.pixelSize: 26
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: root.copyEmoji(root.activeSkinToneEmoji, modelData.modifier)
                }
            }
        }
    }
}
