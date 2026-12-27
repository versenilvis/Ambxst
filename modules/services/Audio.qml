pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.services
import qs.modules.theme
import qs.config

/**
 * A nice wrapper for default Pipewire audio sink and source.
 * Provides volume control, mute toggling, and access to app nodes and devices.
 * Includes volume protection to prevent sudden loud spikes ("ear-bang" protection).
 */
Singleton {
    id: root

    property bool ready: Pipewire.defaultAudioSink?.ready ?? false
    property PwNode sink: Pipewire.defaultAudioSink
    property PwNode source: Pipewire.defaultAudioSource
    readonly property real hardMaxValue: 2.00
    property real value: sink?.audio?.volume ?? 0
    property real volume: sink?.audio?.volume ?? 0
    property bool muted: sink?.audio?.muted ?? false
    property real micVolume: source?.audio?.volume ?? 0
    property bool micMuted: source?.audio?.muted ?? false
    property list<string> detectedHeadphoneSinks: []
    property string physicalOutputName: ""
    readonly property bool isHeadphones: isHeadphoneOutput(physicalOutputName)

    function isHeadphoneOutput(name: string): bool {
        return detectedHeadphoneSinks.includes(name) || Config.system.headphoneSinks.includes(name);
    }

    function detectHeadphones(sinkInfo): bool {
        const port = (sinkInfo.active_port || "").toLowerCase();
        const name = (sinkInfo.name || "").toLowerCase();
        const desc = (sinkInfo.description || "").toLowerCase();
        const form = (sinkInfo.properties?.["device.form_factor"] || "").toLowerCase();
        const icon = (sinkInfo.properties?.["device.icon_name"] || "").toLowerCase();

        return port.includes("headphone") || port.includes("headset") || port.includes("earphone")
            || form === "headphone" || form === "headset" || form === "hands-free"
            || icon.includes("headphone") || icon.includes("headset")
            || (name.startsWith("bluez") && (desc.includes("pods") || desc.includes("buds")
                || desc.includes("head")));
    }

    Component.onCompleted: outputCheckProcess.running = true
    onSinkChanged: outputCheckTimer.restart()

    Timer {
        id: outputCheckTimer
        interval: 60
        onTriggered: {
            if (!outputCheckProcess.running) {
                outputCheckProcess.running = true;
            }
        }
    }

    Process {
        id: pactlSubscribeProcess
        running: true
        command: ["pactl", "subscribe"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("sink") || line.includes("server") || line.includes("card")) {
                    outputCheckTimer.restart();
                }
            }
        }
    }

    Process {
        id: outputCheckProcess
        command: ["sh", "-c", "pactl get-default-sink; pactl -f json list sinks"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                const nl = raw.indexOf("\n");
                if (nl === -1) return;

                const defaultName = raw.slice(0, nl).trim();
                const jsonStr = raw.slice(nl + 1).trim();
                try {
                    const sinks = JSON.parse(jsonStr);
                    let target = sinks.find(s => s.name === defaultName);
                    if (!target || target.name === "easyeffects_sink") {
                        target = sinks.find(s => s.name !== "easyeffects_sink" && s.state === "RUNNING")
                            || sinks.find(s => s.name !== "easyeffects_sink")
                            || target;
                    }
                    root.detectedHeadphoneSinks = sinks.filter(s => root.detectHeadphones(s))
                        .map(s => s.name);
                    root.physicalOutputName = target?.name ?? "";
                } catch (e) {
                    console.warn("Audio: failed to parse sink output", e);
                }
            }
        }
    }

    // Volume protection settings (persisted via StateService)
    property bool protectionEnabled: true
    readonly property real maxVolumeJump: 0.15  // 15% max jump
    property bool protectionTriggered: false

    // Load protection state when StateService is ready
    Connections {
        ignoreUnknownSignals: true
        enabled: StateService != null
        target: StateService
        function onStateLoaded() {
            root.protectionEnabled = StateService.get("volumeProtectionEnabled", true);
        }
    }

    // Toggle protection and persist
    function setProtectionEnabled(enabled: bool) {
        root.protectionEnabled = enabled;
        StateService.set("volumeProtectionEnabled", enabled);
    }

    signal sinkProtectionTriggered(string reason);

    PwObjectTracker {
        objects: [sink, source]
    }

    // Helper functions
    function friendlyDeviceName(node) {
        return (node?.nickname || node?.description || "Unknown");
    }

    function appNodeDisplayName(node) {
        return (node?.properties?.["application.name"] || node?.description || node?.name || "Unknown");
    }

    // Filter functions for nodes
    function correctType(node, isSink) {
        return (node?.isSink === isSink) && node?.audio;
    }

    function appNodes(isSink) {
        return Pipewire.nodes.values.filter((node) => {
            return root.correctType(node, isSink) && node.isStream;
        });
    }

    function devices(isSink) {
        return Pipewire.nodes.values.filter(node => {
            return root.correctType(node, isSink) && !node.isStream;
        });
    }

    // Filtered lists for output and input
    readonly property list<var> outputAppNodes: root.appNodes(true)
    readonly property list<var> inputAppNodes: root.appNodes(false)
    readonly property list<var> outputDevices: root.devices(true)
    readonly property list<var> inputDevices: root.devices(false)

    // Volume protection - limit sudden jumps
    function protectedSetVolume(node, targetVolume: real, currentVolume: real) {
        if (!root.protectionEnabled) {
            return targetVolume;
        }

        const jump = targetVolume - currentVolume;
        
        // Only protect against increases, not decreases
        if (jump <= 0) {
            root.protectionTriggered = false;
            return targetVolume;
        }

        // Check if jump exceeds maximum
        if (jump > root.maxVolumeJump) {
            root.protectionTriggered = true;
            root.sinkProtectionTriggered("Volume jump limited");
            
            // Clear the trigger after a short delay
            protectionResetTimer.restart();
            
            return currentVolume + root.maxVolumeJump;
        }

        root.protectionTriggered = false;
        return targetVolume;
    }

    Timer {
        id: protectionResetTimer
        interval: 1500
        onTriggered: root.protectionTriggered = false
    }

    // Control functions
    function toggleMute() {
        if (sink?.audio) {
            sink.audio.muted = !sink.audio.muted;
        }
    }

    function toggleMicMute() {
        if (source?.audio) {
            source.audio.muted = !source.audio.muted;
        }
    }

    function incrementVolume() {
        if (sink?.audio) {
            const currentVolume = sink.audio.volume;
            const step = currentVolume < 0.1 ? 0.01 : 0.02;
            sink.audio.volume = Math.min(1, sink.audio.volume + step);
        }
    }

    function decrementVolume() {
        if (sink?.audio) {
            const currentVolume = sink.audio.volume;
            const step = currentVolume < 0.1 ? 0.01 : 0.02;
            sink.audio.volume = Math.max(0, sink.audio.volume - step);
        }
    }

    function setVolume(volume: real) {
        if (sink?.audio) {
            const current = sink.audio.volume;
            const safeVolume = protectedSetVolume(sink, volume, current);
            sink.audio.volume = Math.max(0, Math.min(hardMaxValue, safeVolume));
        }
    }

    function setMicVolume(volume: real) {
        if (source?.audio) {
            source.audio.volume = Math.max(0, Math.min(hardMaxValue, volume));
        }
    }

    // Set node volume with protection
    function setNodeVolume(node, volume: real) {
        if (node?.audio) {
            const current = node.audio.volume;
            const safeVolume = protectedSetVolume(node, volume, current);
            node.audio.volume = Math.max(0, Math.min(hardMaxValue, safeVolume));
        }
    }

    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }

    // Volume icon helper
    function volumeIcon(volume: real, muted: bool): string {
        if (muted) return Icons.speakerX;
        if (volume <= 0) return Icons.speakerNone;
        if (volume < 0.33) return Icons.speakerLow;
        return Icons.speakerHigh;
    }

    onVolumeChanged: {
        if (sink && sink.ready && sink.audio) {
            if (isNaN(sink.audio.volume) || sink.audio.volume === undefined || sink.audio.volume === null) {
                sink.audio.volume = 0;
            }
        }
    }
}
