pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.services

Singleton {
    id: root

    property var searchResults: []
    property bool searching: false
    property string _pendingQuery: ""

    property Timer searchTimer: Timer {
        id: searchTimer
        interval: 120
        repeat: false
        onTriggered: DaemonClient.searchFiles(root._pendingQuery)
    }

    function searchFiles(query) {
        if (!DaemonClient.daemonConnected) {
            console.warn("Cannot search files: daemon disconnected");
            return;
        }

        root._pendingQuery = query || "";
        root.searching = root._pendingQuery.trim().length > 0;
        if (!root.searching) {
            searchTimer.stop();
            root.searchResults = [];
            return;
        }

        searchTimer.restart();
    }

    function clearSearch() {
        searchTimer.stop();
        root.searching = false;
        root._pendingQuery = "";
        root.searchResults = [];
    }

    Connections {
        ignoreUnknownSignals: true
        enabled: DaemonClient != null
        target: DaemonClient

        function onFileSearchResultsReceived(data) {
            if (!root.searching || searchTimer.running) return;
            root.searching = false;
            root.searchResults = data || [];
        }

        function onDaemonConnectedChanged() {
            if (!DaemonClient.daemonConnected) root.clearSearch();
        }
    }
}
