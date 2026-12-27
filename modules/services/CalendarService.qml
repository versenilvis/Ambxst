pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var months: ({})
    property var rules: ({})
    property string message: ""
    property bool busy: false
    property bool ready: false
    property var queue: []
    signal saved()
    signal openDay(date day)

    function key(day: date): string {
        return Qt.formatDate(day, "yyyy-MM-dd");
    }

    function loadMonth(day: date) {
        const month = key(day).slice(0, 7);
        if (!month) return;
        if (months[month] !== undefined) return;
        months[month] = null;
        send({op: "month", month});
    }

    function items(day: string): var {
        return months[day.slice(0, 7)]?.[day] ?? [];
    }

    function send(request) {
        if (!ready) {
            queue.push(request);
            return;
        }
        worker.write(JSON.stringify(request) + "\n");
    }

    function change(request) {
        if (busy) return;
        busy = true;
        message = "";
        send(request);
    }

    function receive(data) {
        if (data.error) {
            busy = false;
            message = data.error;
            console.warn("Calendar:", message);
        } else if (data.changed) {
            busy = false;
            const keys = Object.keys(months);
            months = ({});
            for (const month of keys) {
                months[month] = null;
                send({op: "month", month});
            }
            message = data.imported ? "Imported " + data.imported + " calendar entries" : "";
            saved();
            send({op: "tick"});
        } else if (data.month) {
            rules = data.rules;
            months = Object.assign({}, months, { [data.month]: data.days });
        } else if (data.alerts) {
            for (const alert of data.alerts) {
                const detail = alert.day + " · " + (alert.at || "All day")
                    + (alert.mode === "before" ? " · In " + alert.value + " min" : "");
                Quickshell.execDetached(["notify-send", "-a", "Calendar", "-i",
                    "x-office-calendar", "--", alert.title, detail]);
            }
        }
    }

    Process {
        id: worker
        command: ["python3", "-B", Quickshell.shellDir + "/scripts/calendar_store.py",
            Quickshell.dataPath("calendar.json")]
        stdinEnabled: true
        running: true
        onStarted: {
            root.ready = true;
            root.send({op: "tick"});
            for (const request of root.queue) root.send(request);
            root.queue = [];
        }
        stdout: SplitParser {
            onRead: line => root.receive(JSON.parse(line))
        }
        onExited: code => {
            root.ready = false;
            root.busy = false;
            root.message = "Calendar unavailable. Check the calendar file and restart the shell.";
            console.warn("Calendar worker stopped", code);
        }
    }

    Timer {
        running: root.ready
        interval: 15000
        repeat: true
        onTriggered: root.send({op: "tick"})
    }
}
