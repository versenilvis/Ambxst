pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.theme

Singleton {
    id: root

    property bool resting: false
    property bool stopwatch: false
    property bool audible: true
    property int minutes: 25
    property bool active: false
    property bool paused: false
    property double startedAt: 0
    property double elapsed: 0

    readonly property color accent: resting ? Colors.green : Colors.yellow
    readonly property int duration: minutes * 60000
    readonly property int seconds: stopwatch ? Math.floor(elapsed / 1000)
        : Math.max(0, Math.ceil((duration - elapsed) / 1000))
    readonly property string label: String(Math.floor(seconds / 60)).padStart(2, "0")
        + ":" + String(seconds % 60).padStart(2, "0")

    function selectMode(isBreak: bool) {
        stopwatch = false;
        resting = isBreak;
        minutes = isBreak ? 5 : 25;
    }

    function start() {
        startedAt = Date.now();
        elapsed = 0;
        paused = false;
        active = true;
        Visibilities.setActiveModule("");
    }

    function togglePause() {
        if (paused) startedAt = Date.now() - elapsed;
        else elapsed = Date.now() - startedAt;
        paused = !paused;
    }

    function stop() {
        active = false;
        paused = false;
        elapsed = 0;
    }

    Timer {
        running: root.active && !root.paused
        repeat: true
        interval: 250
        onTriggered: {
            root.elapsed = Math.max(0, Date.now() - root.startedAt);
            if (root.stopwatch || root.elapsed < root.duration) return;
            root.stop();
            if (Visibilities.currentActiveModule === "pomodoro"
                    || (Visibilities.currentActiveModule === "shelf" && Visibilities.shelfPage === "focus"))
                Visibilities.setActiveModule("");
            LiveActivities.announce({
                title: root.resting ? "Break complete" : "Focus complete",
                detail: root.minutes + " min · Pomodoro",
                glyph: Icons.timer,
                action: () => Visibilities.setActiveModule("pomodoro")
            });
            if (root.audible) Quickshell.execDetached(["canberra-gtk-play", "-i", "complete"]);
        }
    }
}
