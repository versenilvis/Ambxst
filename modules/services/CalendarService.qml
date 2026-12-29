pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property var months: ({})
    property var rules: ({})
    property string message: ""
    property bool busy: false
    readonly property bool ready: ShellServices.ready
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
        ShellServices.send(Object.assign({service: "calendar"}, request));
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

    Component.onCompleted: send({op: "tick"})

    Connections {
        target: ShellServices
        function onReply(service, data) {
            if (service === "calendar") root.receive(data);
        }
        function onStopped() {
            if (root.busy) root.message = "Calendar interrupted. Check the event before retrying.";
            root.busy = false;
            root.send({op: "tick"});
            for (const month of Object.keys(root.months))
                root.send({op: "month", month});
        }
    }

    Timer {
        running: root.ready
        interval: 15000
        repeat: true
        onTriggered: root.send({op: "tick"})
    }
}
