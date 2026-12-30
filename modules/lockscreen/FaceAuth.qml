pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Item {
    id: root
    readonly property string script: decodeURIComponent(Qt.resolvedUrl("../../scripts/face-auth.py").toString().replace("file://", ""))
    property var info: ({})
    property bool pending: false
    readonly property bool busy: pam.active || pending
    signal finished(bool matched)

    function refresh() {
        if (!probe.running)
            probe.running = true;
    }

    function scan() {
        if (busy || !visible || !info.ready)
            return;
        pending = true;
        timeout.restart();
        if (!pam.start())
            finish(false);
    }

    function finish(matched: bool) {
        if (!pending)
            return;
        pending = false;
        timeout.stop();
        finished(matched && visible);
    }

    function cancel() {
        pending = false;
        timeout.stop();
        if (pam.active)
            pam.abort();
    }

    Component.onCompleted: if (visible) refresh()
    Component.onDestruction: cancel()
    onVisibleChanged: visible ? refresh() : cancel()

    Process {
        id: probe
        command: ["/usr/bin/python3", "-I", root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: root.info = text.trim() ? JSON.parse(text) : ({})
        }
    }

    Timer {
        id: timeout
        interval: 12000
        onTriggered: {
            root.finish(false);
            root.cancel();
        }
    }

    PamContext {
        id: pam
        configDirectory: decodeURIComponent(Qt.resolvedUrl("../../config/pam").toString().replace("file://", ""))
        config: "face.conf"
        onPamMessage: {
            if (responseRequired) {
                root.finish(false);
                root.cancel();
            }
        }
        onError: root.finish(false)
        onCompleted: result => root.finish(result === PamResult.Success)
    }
}
