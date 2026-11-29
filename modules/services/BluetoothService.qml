pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property bool enabled: false
    property bool discovering: false
    property bool connected: false
    property int connectedDevices: 0
    property var connectedDeviceList: []
    property var knownConnectedAddresses: []
    property bool initialCheckDone: false

    signal deviceConnected(string address, string name)
    signal deviceDisconnected(string address, string name)

    property var devices: []
    property list<var> friendlyDeviceList: []

    function updateFriendlyList() {
        friendlyDeviceList = [...devices].sort((a, b) => {
            if (a.connected && !b.connected) return -1;
            if (!a.connected && b.connected) return 1;
            if (a.paired && !b.paired) return -1;
            if (!a.paired && b.paired) return 1;
            return (a.name || "").localeCompare(b.name || "");
        });
    }

    function applyBluetoothState(btState) {
        if (!btState) return;
        root.enabled = btState.enabled === true;
        root.discovering = btState.discovering === true;

        const incoming = (btState.devices && btState.devices.length !== undefined) ? btState.devices : [];
        const prevDevices = [...root.devices];
        const nextDevices = [];

        // remove devices no longer present
        for (let i = 0; i < prevDevices.length; i++) {
            const rd = prevDevices[i];
            let found = false;
            for (let j = 0; j < incoming.length; j++) {
                if (incoming[j].address === rd.address) {
                    found = true;
                    break;
                }
            }
            if (!found) {
                rd.destroy();
            } else {
                nextDevices.push(rd);
            }
        }

        // add or update devices from daemon snapshot
        const currentConnected = [];
        for (let j = 0; j < incoming.length; j++) {
            const item = incoming[j];
            if (!item || !item.address) continue;
            let dev = nextDevices.find(d => d.address === item.address);
            if (!dev) {
                dev = deviceComp.createObject(root, {
                    address: item.address,
                    name: item.name || "Unknown"
                });
                nextDevices.push(dev);
            }
            dev.name = item.name || "Unknown";
            dev.icon = item.icon || "bluetooth";
            dev.paired = item.paired === true;
            dev.connected = item.connected === true;
            dev.trusted = item.trusted === true;
            dev.battery = (typeof item.battery === "number") ? item.battery : -1;
            dev.connecting = false;

            if (dev.connected) {
                currentConnected.push({ address: dev.address, name: dev.name });
            }
        }

        root.devices = nextDevices;

        root.connectedDeviceList = currentConnected;
        root.connectedDevices = currentConnected.length;
        root.connected = currentConnected.length > 0;

        const currentAddrs = currentConnected.map(d => d.address);
        if (!root.initialCheckDone) {
            root.initialCheckDone = true;
            root.knownConnectedAddresses = currentAddrs;
        } else {
            const prevAddrs = root.knownConnectedAddresses || [];
            for (const dev of currentConnected) {
                if (!prevAddrs.includes(dev.address)) {
                    root.deviceConnected(dev.address, dev.name);
                }
            }
            for (const addr of prevAddrs) {
                if (!currentAddrs.includes(addr)) {
                    const prevDev = nextDevices.find(d => d.address === addr);
                    root.deviceDisconnected(addr, prevDev ? prevDev.name : "");
                }
            }
            root.knownConnectedAddresses = currentAddrs;
        }

        root.updateFriendlyList();
    }

    Connections {
        target: DaemonClient
        ignoreUnknownSignals: true
        function onBluetoothStateReceived(data) {
            root.applyBluetoothState(data);
        }
        function onDaemonConnectedChanged() {
            if (DaemonClient.daemonConnected) {
                DaemonClient.sendCommand({ type: "get_bluetooth" });
            }
        }
    }

    // control functions delegated to ambxst-daemon (event-driven bluez zbus)
    function toggle() {
        setEnabled(!enabled);
    }

    function setEnabled(value: bool) {
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "power", enabled: value });
    }

    function startDiscovery() {
        if (enabled) {
            discovering = true;
            DaemonClient.sendCommand({ type: "bluetooth_action", action: "scan_on" });
            scanTimer.restart();
        }
    }

    function stopDiscovery() {
        discovering = false;
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "scan_off" });
        scanTimer.stop();
    }

    function connectDevice(address: string) {
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "connect", address: address });
    }

    function disconnectDevice(address: string) {
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "disconnect", address: address });
    }

    function pairDevice(address: string) {
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "pair", address: address });
    }

    function trustDevice(address: string) {
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "trust", address: address, enabled: true });
    }

    function removeDevice(address: string) {
        DaemonClient.sendCommand({ type: "bluetooth_action", action: "remove", address: address });
    }

    function updateStatus() {
        if (DaemonClient && DaemonClient.daemonConnected) {
            DaemonClient.sendCommand({ type: "get_bluetooth" });
        }
    }

    function checkConnected() {}
    function updateDevices() { updateStatus(); }

    Timer {
        id: scanTimer
        interval: 15000
        running: false
        repeat: false
        onTriggered: root.stopDiscovery()
    }

    Component {
        id: deviceComp
        BluetoothDevice {}
    }

    Component.onCompleted: {
        updateStatus();
    }
}
