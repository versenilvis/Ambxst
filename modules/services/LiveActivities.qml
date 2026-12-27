pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int downloads: 0
    property real progress: -1
    property real bytes: 0
    property var banner: null
    property var pending: []

    function sizeLabel(bytes: real): string {
        const unit = Math.min(3, Math.floor(Math.log(Math.max(1, bytes)) / Math.log(1024)));
        return (bytes / Math.pow(1024, unit)).toFixed(unit > 1 ? 1 : 0)
            + " " + ["B", "KB", "MB", "GB"][unit];
    }

    function announce(event) {
        if (banner) {
            pending.push(event);
            return;
        }
        banner = event;
        dismissTimer.restart();
    }

    function dismiss() {
        banner = pending.shift() ?? null;
        if (banner) dismissTimer.restart();
        else dismissTimer.stop();
    }

    Timer {
        id: dismissTimer
        interval: 6500
        onTriggered: root.dismiss()
    }

    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/scripts/watch_downloads.py"]
        stdout: SplitParser {
            onRead: line => {
                const data = JSON.parse(line);
                if (data.url) {
                    root.announce({title: data.name, url: data.url,
                        detail: root.sizeLabel(data.size) + " · " + data.folder});
                } else {
                    root.downloads = data.count;
                    root.progress = data.progress;
                    root.bytes = data.size;
                }
            }
        }
        onExited: code => {
            root.downloads = 0;
            if (code) console.warn("Download watcher stopped. Check PyGObject and Downloads directory.", code);
        }
    }
}
