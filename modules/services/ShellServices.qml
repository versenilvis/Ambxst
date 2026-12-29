pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string executable: {
        const url = StandardPaths.findExecutable("ambxst-services", [
            Quickshell.shellDir + "/bin",
            Quickshell.shellDir + "/ambxst-daemon/target/release"
        ]);
        return decodeURIComponent(url.toString().replace(/^file:\/\//, ""));
    }

    property bool ready: false
    property var pending: []
    signal reply(string service, var data)
    signal stopped()

    function send(request) {
        if (!executable) {
            reply(request.service, {error: "Rebuild ambxst-services to enable desktop services."});
            return;
        }
        const line = JSON.stringify(request) + "\n";
        if (ready) worker.write(line);
        else pending.push(line);
    }

    Process {
        id: worker
        command: [root.executable, Quickshell.dataPath(""), Quickshell.statePath("")]
        stdinEnabled: true
        running: root.executable !== ""
        onStarted: {
            for (const line of root.pending) worker.write(line);
            root.pending = [];
            root.ready = true;
        }
        stdout: SplitParser {
            onRead: line => {
                const message = JSON.parse(line);
                root.reply(message.service, message.data);
            }
        }
        onExited: code => {
            root.ready = false;
            console.warn("Desktop services stopped", code);
            root.stopped();
            retry.restart();
        }
    }

    Timer {
        id: retry
        interval: 2000
        onTriggered: worker.running = true
    }
}
