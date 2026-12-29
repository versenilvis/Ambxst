pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.design as UI
import qs.modules.globals
import qs.modules.services
import qs.modules.theme

Item {
    id: root
    required property string searchText

    function selectNext() {
        if (results.count)
            results.currentIndex = Math.min(results.currentIndex + 1, results.count - 1);
    }

    function selectPrevious() {
        if (results.count)
            results.currentIndex = Math.max(results.currentIndex - 1, 0);
    }

    function activateCurrent() {
        if (!FileSearch.searching && results.currentIndex >= 0)
            root.openFile(FileSearch.searchResults[results.currentIndex].path);
    }

    function openFile(path: string) {
        if (!path) return;
        Quickshell.execDetached(["xdg-open", path]);
        GlobalStates.commandPaletteVisible = false;
    }

    onSearchTextChanged: FileSearch.searchFiles(searchText)
    Component.onDestruction: FileSearch.clearSearch()

    ListView {
        id: results
        anchors.fill: parent
        clip: true
        reuseItems: true
        boundsBehavior: Flickable.StopAtBounds
        UI.MenuWheel { view: results }
        model: FileSearch.searching ? [] : FileSearch.searchResults
        onCountChanged: currentIndex = count ? 0 : -1
        highlightMoveDuration: UI.Design.feedbackMs

        delegate: UI.ResultRow {
            required property var modelData
            required property int index
            width: results.width
            current: results.currentIndex === index
            text: modelData.name
            detail: modelData.dir
            glyph: Icons.file
            focusPolicy: Qt.NoFocus
            onClicked: root.openFile(modelData.path)
            HoverHandler {
                onPointChanged: {
                    if (!results.moving && GlobalStates.checkPaletteHover(parent, point.position.x, point.position.y))
                        results.currentIndex = parent.index;
                }
            }
        }
    }

    UI.UiLabel {
        anchors.centerIn: parent
        visible: !results.count
        color: UI.Design.secondary
        text: !root.searchText.trim() ? "Type to search files"
            : !DaemonClient.daemonConnected ? "File search unavailable"
            : FileSearch.searching ? "Searching…" : "No files found"
    }
}
