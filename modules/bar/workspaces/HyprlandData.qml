pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.globals
import qs.modules.services

Singleton {
    id: root
    property var windowList: []
    property var addresses: []
    property var windowByAddress: ({})
    property var monitors: []
    signal snapshotReady()
    property bool pending: false
    property bool dirty: false
    property bool useFallback: false

    function publish(clients, screens) {
        if (Array.isArray(clients) && Array.isArray(screens)) {
            const index = {};
            for (const win of clients) index[win.address] = win;
            windowByAddress = index;
            addresses = clients.map(win => win.address);
            monitors = screens;
            windowList = clients;
        } else {
            console.warn("Hyprland snapshot unavailable");
        }
        pending = false;
        snapshotReady();
        if (dirty) updateWindowList();
    }

    Connections {
        target: DaemonClient
        function onDaemonConnectedChanged() {
            root.useFallback = false;
            if (DaemonClient.daemonConnected) root.updateWindowList();
        }
        function onHyprSnapshotReceived(data) {
            if (!replyTimeout.running) return;
            replyTimeout.stop();
            if (Array.isArray(data.clients) && Array.isArray(data.monitors))
                root.publish(data.clients, data.monitors);
            else
                root.fallback();
        }
    }

    Timer {
        id: replyTimeout
        interval: 1500
        onTriggered: {
            root.useFallback = true;
            root.fallback();
        }
    }

    // Update window list when Hyprland layout becomes ready
    property bool globalStatesLayoutReady: GlobalStates.hyprlandLayoutReady
    onGlobalStatesLayoutReadyChanged: {
        if (GlobalStates.hyprlandLayoutReady) {
            root.updateWindowList()
        }
    }

    Timer {
        id: debounceTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (root.pending) {
                root.dirty = true;
                return;
            }
            root.pending = true;
            root.dirty = false;
            if (!DaemonClient.daemonConnected || root.useFallback) {
                root.fallback();
                return;
            }
            replyTimeout.start();
            DaemonClient.sendCommand({ type: "hypr_snapshot" });
        }
    }

    Timer {
        id: pollTimer
        interval: 30000
        repeat: true
        running: true
        onTriggered: {
            // only poll if the system layout is ready
            if (GlobalStates.hyprlandLayoutReady) {
                root.updateWindowList()
            }
        }
    }

    function updateWindowList() {
        debounceTimer.restart()
    }

    Component.onCompleted: {
        updateWindowList()
    }

    Connections {
        ignoreUnknownSignals: true
        enabled: Hyprland != null
        target: Hyprland

        function onRawEvent(event) {
            const ignoredEvents = [
                "activewindow", "focusedmon", "monitoradded", 
                "createworkspace", "destroyworkspace", "moveworkspace", 
                "activespecial", "windowtitle", "screencast", "screencastv2"
            ];
            if (ignoredEvents.includes(event.name)) return ;
            updateWindowList()
        }
    }

    // Keep the shell usable while the daemon starts or an older build is installed.
    function fallback() {
        getClients.running = true;
    }

    Process {
        id: getClients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {}
        onExited: getMonitors.running = true
    }

    Process {
        id: getMonitors
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {}
        onExited: {
            let clients, screens;
            try {
                clients = JSON.parse(getClients.stdout.text);
                screens = JSON.parse(getMonitors.stdout.text);
            } catch (error) {
                console.warn("Cannot parse hyprctl output", error);
            }
            root.publish(clients, screens);
        }
    }
}
