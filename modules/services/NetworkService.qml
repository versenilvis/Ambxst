pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.theme

Singleton {
    id: root

    property bool wifi: true
    property bool ethernet: false

    property bool wifiEnabled: false
    property bool wifiScanning: false
    property bool wifiConnecting: connectProc.running
    property WifiAccessPoint wifiConnectTarget: null
    property var wifiNetworks: []
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    property var friendlyWifiNetworks: []
    property string wifiStatus: "disconnected"

    property string networkName: ""
    property int networkStrength: 0

    function clearWifiNetworks(): void {
        while (root.wifiNetworks.length > 0) {
            const ap = root.wifiNetworks.pop();
            if (ap)
                ap.destroy();
        }
        friendlyWifiNetworks = [];
    }

    function updateFriendlyNetworks(): void {
        if (!wifiEnabled) {
            friendlyWifiNetworks = [];
            return;
        }
        const sorted = [...wifiNetworks].sort((a, b) => {
            if (a.active && !b.active)
                return -1;
            if (!a.active && b.active)
                return 1;
            return b.strength - a.strength;
        });
        // Replacing the list resets scroll and expanded rows even when only signal strength changed.
        if (sorted.length !== friendlyWifiNetworks.length
                || sorted.some((ap, i) => ap !== friendlyWifiNetworks[i]))
            friendlyWifiNetworks = sorted;
    }

    function applyNetworkState(netState): void {
        if (!netState) return;

        root.wifiEnabled = netState.wifi_enabled === true;
        root.ethernet = netState.ethernet === true;
        root.wifi = netState.wifi === true;
        root.wifiStatus = netState.wifi_status || "disconnected";
        root.networkName = netState.network_name || "";
        root.networkStrength = (typeof netState.network_strength === "number") ? netState.network_strength : 0;

        if (!root.wifiEnabled) {
            root.wifiScanning = false;
            root.clearWifiNetworks();
            return;
        }

        const incoming = (netState.networks && netState.networks.length !== undefined) ? netState.networks : [];
        const rNetworks = [...root.wifiNetworks];
        const nextNetworks = [];
        for (let i = 0; i < rNetworks.length; i++) {
            const rn = rNetworks[i];
            let found = false;
            for (let j = 0; j < incoming.length; j++) {
                const n = incoming[j];
                if (n.frequency === rn.frequency && n.ssid === rn.ssid && n.bssid === rn.bssid) {
                    found = true;
                    break;
                }
            }
            if (!found) {
                rn.destroy();
            } else {
                nextNetworks.push(rn);
            }
        }

        for (let j = 0; j < incoming.length; j++) {
            const network = incoming[j];
            const match = nextNetworks.find(n => n.frequency === network.frequency && n.ssid === network.ssid && n.bssid === network.bssid);
            if (match) {
                match.lastIpcObject = network;
            } else {
                nextNetworks.push(apComp.createObject(root, {
                    lastIpcObject: network
                }));
            }
        }

        root.wifiNetworks = nextNetworks;
        root.wifiScanning = false;
        root.updateFriendlyNetworks();

        // fallback: if daemon reported an intermediate state while an AP is active, re-query once after 1s
        if (root.wifiEnabled && (root.wifiStatus === "connecting" || (root.active && (!root.wifi || root.networkName === "")))) {
            stateSyncTimer.restart();
        }
    }

    Timer {
        id: stateSyncTimer
        interval: 1000
        repeat: false
        onTriggered: root.update()
    }

    function enableWifi(enabled = true): void {
        root.wifiEnabled = enabled;
        if (!enabled) {
            root.wifiStatus = "disabled";
            root.wifiScanning = false;
            root.networkName = "";
            root.networkStrength = 0;
            clearWifiNetworks();
        }
        const cmd = enabled ? "on" : "off";
        enableWifiProc.running = false;
        enableWifiProc.command = ["nmcli", "radio", "wifi", cmd];
        enableWifiProc.running = true;
    }

    function toggleWifi(): void {
        enableWifi(!wifiEnabled);
    }

    function rescanWifi(): void {
        if (!wifiEnabled)
            return;
        wifiScanning = true;
        if (DaemonClient && DaemonClient.daemonConnected) {
            DaemonClient.sendCommand({ type: "rescan_wifi" });
        }
        rescanFallbackTimer.restart();
    }

    Timer {
        id: rescanFallbackTimer
        interval: 4000
        repeat: false
        onTriggered: {
            root.wifiScanning = false;
            root.update();
        }
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint, password = ""): void {
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        if (password && password.length > 0) {
            connectProc.environment = {
                LANG: "C",
                LC_ALL: "C",
                SSID: accessPoint.ssid,
                PASSWORD: password
            };
            connectProc.command = ["bash", "-c", 'nmcli dev wifi connect "$SSID" password "$PASSWORD"'];
        } else {
            connectProc.environment = {
                LANG: "C",
                LC_ALL: "C",
                SSID: accessPoint.ssid
            };
            connectProc.command = ["bash", "-c", 'nmcli dev wifi connect "$SSID"'];
        }
        connectProc.running = false;
        connectProc.running = true;
    }

    function disconnectWifiNetwork(): void {
        disconnectProc.command = ["bash", "-c", `
            nmcli -t -f UUID,TYPE connection show --active | while IFS=: read -r uuid type; do
                if [ "$type" = "802-11-wireless" ]; then
                    nmcli connection down uuid "$uuid"
                fi
            done
        `];
        disconnectProc.running = true;
    }

    function deleteWifiNetwork(ssid: string): void {
        deleteProc.environment = {
            LANG: "C",
            LC_ALL: "C",
            SSID: ssid
        };
        deleteProc.command = ["bash", "-c", `
            nmcli -t -f UUID,TYPE connection show | while IFS=: read -r uuid type; do
                if [ "$type" = "802-11-wireless" ]; then
                    s=$(nmcli -t -f 802-11-wireless.ssid connection show "$uuid" 2>/dev/null | cut -d: -f2)
                    if [ "$s" = "$SSID" ]; then
                        nmcli connection delete uuid "$uuid"
                    fi
                fi
            done
        `];
        deleteProc.running = true;
    }

    function getWifiPassword(ssid: string, callback): void {
        const proc = Quickshell.createChildProcess({
            environment: {
                LANG: "C",
                LC_ALL: "C",
                SSID: ssid
            },
            command: ["bash", "-c", `
                nmcli -t -f UUID,TYPE connection show | while IFS=: read -r uuid type; do
                    if [ "$type" = "802-11-wireless" ]; then
                        s=$(nmcli -t -f 802-11-wireless.ssid connection show "$uuid" 2>/dev/null | cut -d: -f2)
                        if [ "$s" = "$SSID" ]; then
                            p=$(nmcli -t -s -f 802-11-wireless-security.psk connection show "$uuid" 2>/dev/null | cut -d: -f2-)
                            if [ -n "$p" ]; then
                                echo "$p"
                                break
                            fi
                        fi
                    fi
                done
            `],
            onExited: (exitCode) => {
                if (exitCode === 0) {
                    callback(proc.stdout.readAll().trim());
                } else {
                    callback("");
                }
                proc.destroy();
            }
        });
        proc.running = true;
    }

    function changePassword(network: WifiAccessPoint, password: string): void {
        connectToWifiNetwork(network, password);
    }

    function openPublicWifiPortal() {
        Quickshell.execDetached(["xdg-open", "https://nmcheck.gnome.org/"]);
    }

    function wifiIconForStrength(strength: int): string {
        if (!root.wifiEnabled)
            return Icons.wifiOff;
        if (root.ethernet)
            return Icons.ethernet;
        if (!root.wifi && root.networkName === "")
            return Icons.wifiOff;

        if (strength <= 0) {
            if (root.active && root.active.strength > 0)
                strength = root.active.strength;
            else
                return Icons.wifiMedium;
        }

        if (strength > 80) return Icons.wifiHigh;
        if (strength > 55) return Icons.wifiMedium;
        if (strength > 30) return Icons.wifiLow;
        if (strength > 0) return Icons.wifiNone;
        return Icons.wifiMedium;
    }

    Process {
        id: enableWifiProc
        running: false
        onExited: root.update()
    }

    Process {
        id: connectProc
        running: false
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stderr: SplitParser {
            onRead: line => {
                if ((line.includes("Secrets were required") || line.includes("no-secrets") || line.includes("No agents were available")) && root.wifiConnectTarget) {
                    root.wifiConnectTarget.askingPassword = true;
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (root.wifiConnectTarget) {
                if (exitCode !== 0) {
                    root.wifiConnectTarget.askingPassword = true;
                } else {
                    root.wifiConnectTarget.askingPassword = false;
                    root.wifiConnectTarget = null;
                }
            }
            root.update();
        }
    }

    Process {
        id: disconnectProc
        running: false
        onExited: root.update()
    }

    Process {
        id: deleteProc
        running: false
        onExited: root.update()
    }

    function update() {
        if (DaemonClient && DaemonClient.daemonConnected) {
            DaemonClient.sendCommand({ type: "get_network" });
        }
    }

    Connections {
        ignoreUnknownSignals: true
        enabled: DaemonClient != null
        target: DaemonClient
        function onNetworkStateReceived(data) {
            root.applyNetworkState(data);
        }
        function onDaemonConnectedChanged() {
            if (DaemonClient.daemonConnected) {
                root.update();
            }
        }
    }

    Component {
        id: apComp
        WifiAccessPoint {}
    }

    Component.onCompleted: {
        root.update();
    }
}
