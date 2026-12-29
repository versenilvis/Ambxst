pragma Singleton
pragma ComponentBehavior: Bound

// From https://github.com/caelestia-dots/shell with modifications.
// License: GPLv3

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtQml
import QtQml.Models

/**
 * For managing brightness of monitors. Supports both brightnessctl and ddcutil.
 */
Singleton {
    id: root

    signal brightnessChanged

    property var ddcMonitors: []
    property var monitors: []

    Instantiator {
        id: monitorsInstantiator
        model: Quickshell.screens
        delegate: BrightnessMonitor {
            required property ShellScreen modelData
            screen: modelData
        }

        onObjectAdded: (index, object) => { updateMonitorsList(); }
        onObjectRemoved: (index, object) => { updateMonitorsList(); }

        function updateMonitorsList() {
            let list = [];
            for (let i = 0; i < count; i++) {
                let obj = objectAt(i);
                if (obj) {
                    list.push(obj);
                }
            }
            root.monitors = list;
        }
    }

    property bool syncBrightness: StateService.get("syncBrightness", false)

    onSyncBrightnessChanged: {
        if (StateService.initialized) {
            StateService.set("syncBrightness", syncBrightness);
        }
    }

    Connections {
        ignoreUnknownSignals: true
        enabled: StateService != null
        target: StateService
        function onStateLoaded() {
            root.syncBrightness = StateService.get("syncBrightness", false);
        }
    }

    function isInternalScreen(screen: ShellScreen): bool {
        if (!screen || !screen.name)
            return false;
        const lower = screen.name.toLowerCase();
        return lower.includes("edp") || lower.includes("lvds") || lower.includes("dsi");
    }

    function getMonitorForScreen(screen: ShellScreen): var {
        return monitors.find(m => m.screen === screen);
    }

    function refresh(): void {
        for (let i = 0; i < monitors.length; ++i) {
            const mon = monitors[i];
            if (mon)
                mon.refresh();
        }
    }

    function increaseBrightness(): void {
        if (!Hyprland.focusedMonitor)
            return;
        const focusedName = Hyprland.focusedMonitor.name;
        const monitor = monitors.find(m => m.screen && focusedName === m.screen.name);
        if (monitor)
            monitor.setBrightness(monitor.brightness + 0.05);
    }

    function decreaseBrightness(): void {
        if (!Hyprland.focusedMonitor)
            return;
        const focusedName = Hyprland.focusedMonitor.name;
        const monitor = monitors.find(m => m.screen && focusedName === m.screen.name);
        if (monitor)
            monitor.setBrightness(monitor.brightness - 0.05);
    }

    reloadableId: "brightness"

    onMonitorsChanged: {
        if (monitors.some(mon => !mon.useBrightnessctl))
            ddcDetectTimer.restart();
        else
            ddcDetectTimer.stop();
    }

    Timer {
        id: ddcDetectTimer
        interval: 300
        repeat: false
        onTriggered: {
            root.ddcMonitors = [];
            ddcProc.running = true;
        }
    }

    Process {
        id: ddcProc

        command: ["ddcutil", "detect", "--brief"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const block of text.split(/\n\s*\n/))
                    parseDisplay(block);
                root.ddcMonitorsChanged();
            }

            function parseDisplay(data) {
                const trimmed = data.trim();
                if (!trimmed.startsWith("Display "))
                    return;

                const lines = trimmed.split("\n").map(l => l.trim()).filter(l => l.length > 0);
                const busLine = lines.find(l => l.startsWith("I2C bus:"));
                if (!busLine)
                    return;

                const busSplit = busLine.split("/dev/i2c-");
                const busNum = busSplit.length > 1 ? busSplit[1] : "";
                if (!busNum)
                    return;

                const modelLine = lines.find(l => l.startsWith("Model:"));
                const monitorLine = lines.find(l => l.startsWith("Monitor:"));
                const manufacturerLine = lines.find(l => l.startsWith("Mfg id:"));

                let model = "";
                if (modelLine) {
                    model = modelLine.split(":").slice(1).join(":").trim();
                } else if (monitorLine) {
                    model = monitorLine.split(":").slice(1).join(":").trim();
                }

                if (manufacturerLine && model) {
                    const manufacturer = manufacturerLine.split(":").slice(1).join(":").trim();
                    if (manufacturer && !model.startsWith(manufacturer))
                        model = `${manufacturer} ${model}`;
                }

                root.ddcMonitors.push({
                    model,
                    busNum
                });
            }
        }
    }

    component BrightnessMonitor: QtObject {
        id: monitor

        required property ShellScreen screen
        readonly property int monitorIndex: root.monitors.indexOf(this)
        readonly property bool useBrightnessctl: root.isInternalScreen(screen)
        readonly property var ddcEntry: {
            if (useBrightnessctl || root.ddcMonitors.length === 0)
                return null;

            const usedBuses = [];
            for (let i = 0; i < monitorIndex; ++i) {
                const mon = root.monitors[i];
                if (mon && mon.ddcEntry && mon.ddcEntry.busNum && !usedBuses.includes(mon.ddcEntry.busNum))
                    usedBuses.push(mon.ddcEntry.busNum);
            }

            const screenModel = screen && screen.model ? screen.model.toLowerCase() : "";
            if (screenModel) {
                const modelMatch = root.ddcMonitors.find(entry => entry.model && entry.model.toLowerCase() === screenModel && !usedBuses.includes(entry.busNum));
                if (modelMatch)
                    return modelMatch;
            }

            for (let i = 0; i < root.ddcMonitors.length; ++i) {
                const entry = root.ddcMonitors[i];
                if (entry && entry.busNum && !usedBuses.includes(entry.busNum))
                    return entry;
            }

            return null;
        }
        readonly property bool isDdc: !useBrightnessctl && !!ddcEntry
        readonly property string busNum: isDdc ? ddcEntry.busNum : ""
        property int rawMaxBrightness: 100
        property real brightness
        property bool ready: false

        onBrightnessChanged: {
            if (monitor.ready) {
                root.brightnessChanged();
            }
        }

        function initialize() {
            monitor.ready = false;
            refresh();
        }

        function refresh() {
            if (!useBrightnessctl && !isDdc)
                return;
            if (isDdc && !busNum)
                return;
            if (initProc.running || setTimer.running || setProc.running)
                return;
            initProc.command = isDdc ? ["ddcutil", "-b", busNum, "getvcp", "10", "--brief"] : ["brightnessctl", "-c", "backlight", "-m", "info"];
            initProc.running = true;
        }

        function applyReading(value, maximum) {
            if (!isFinite(value) || !isFinite(maximum) || maximum <= 0 || value < 0
                    || value > maximum || setProc.running || setTimer.running || writePending)
                return;
            const initial = !ready;
            rawMaxBrightness = maximum;
            brightness = value / maximum;
            ready = true;
            if (initial) root.brightnessChanged();
        }

        readonly property Connections backlightEvents: Connections {
            target: DaemonClient
            enabled: monitor.useBrightnessctl
            function onBacklightChanged(value, maximum) {
                monitor.applyReading(value, maximum);
            }
        }

        readonly property Process initProc: Process {
            stdout: SplitParser {
                onRead: data => {
                    if (monitor.isDdc) {
                        const tokens = data.trim().split(/\s+/);
                        monitor.applyReading(parseInt(tokens[tokens.length - 2]), parseInt(tokens[tokens.length - 1]));
                    } else {
                        const fields = data.trim().split(",");
                        monitor.applyReading(parseInt(fields[2]), parseInt(fields[4]));
                    }
                }
            }
        }

        property bool writePending: false
        readonly property Process setProc: Process {
            onExited: code => {
                if (monitor.writePending && !monitor.setTimer.running)
                    monitor.syncBrightness();
                else if (code !== 0) {
                    console.warn("Brightness write failed", monitor.screen.name, code);
                    monitor.refresh();
                }
            }
        }

        // We need a delay for DDC monitors because they can be quite slow and might act weird with rapid changes
        property var setTimer: Timer {
            id: setTimer
            interval: monitor.isDdc ? 300 : 40
            onTriggered: {
                syncBrightness();
            }
        }

        function syncBrightness() {
            if (isDdc && !busNum)
                return;
            writePending = setProc.running;
            if (writePending) return;
            const rounded = Math.round(monitor.brightness * monitor.rawMaxBrightness);
            setProc.command = isDdc ? ["ddcutil", "-b", busNum, "setvcp", "10", rounded] : ["brightnessctl", "--class", "backlight", "s", rounded, "--quiet"];
            setProc.running = true;
        }

        function setBrightness(value: real): void {
            if (!ready) return;
            value = Math.max(0.01, Math.min(1, value));
            if (monitor.brightness === value) return;
            monitor.brightness = value;
            if (isDdc || !setTimer.running) setTimer.restart();
        }

        Component.onCompleted: {
            initialize();
        }

        onBusNumChanged: {
            initialize();
        }
    }

    // monitorComp removed, using Instantiator instead

    IpcHandler {
        target: "brightness"

        function increment() {
            root.increaseBrightness();
        }

        function decrement() {
            root.decreaseBrightness();
        }

        function set(value: real, monitorName: string) {
            if (!monitorName || monitorName === "") {
                // Set all monitors
                for (let i = 0; i < root.monitors.length; ++i) {
                    const mon = root.monitors[i];
                    if (mon && mon.ready) {
                        mon.setBrightness(value);
                    }
                }
            } else {
                // set specific monitor
                const monitor = root.monitors.find(m => m.screen && m.screen.name === monitorName);
                if (monitor && monitor.ready) {
                    monitor.setBrightness(value);
                } else {
                    console.warn("Monitor not found or not ready:", monitorName);
                }
            }
        }

        function adjust(delta: real, monitorName: string) {
            if (!monitorName || monitorName === "") {
                // Adjust all monitors
                for (let i = 0; i < root.monitors.length; ++i) {
                    const mon = root.monitors[i];
                    if (mon && mon.ready) {
                        mon.setBrightness(mon.brightness + delta);
                    }
                }
            } else {
                // adjust specific monitor
                const monitor = root.monitors.find(m => m.screen && m.screen.name === monitorName);
                if (monitor && monitor.ready) {
                    monitor.setBrightness(monitor.brightness + delta);
                } else {
                    console.warn("Monitor not found or not ready:", monitorName);
                }
            }
        }
    }

    GlobalShortcut {
        name: "brightnessIncrease"
        description: "Increase brightness"
        onPressed: root.increaseBrightness()
    }

    GlobalShortcut {
        name: "brightnessDecrease"
        description: "Decrease brightness"
        onPressed: root.decreaseBrightness()
    }
}
