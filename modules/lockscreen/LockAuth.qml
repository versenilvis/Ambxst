pragma ComponentBehavior: Bound
import QtQuick
import QtCore as Core
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

// One biometric session across all lock surfaces.
Item {
    id: root
    required property bool locked
    property string method: ""
    property bool fingerprintReady: false
    property bool fingerprintChecked: false
    property bool faceChecked: false
    readonly property bool faceReady: faceChecked && !!face.info.ready && !!face.info.lock
    readonly property bool biometric: method === "fingerprint" || method === "face"
    readonly property bool available: fingerprintReady || faceReady
    property bool pending: false
    property bool failed: false
    property bool succeeded: false
    property bool submitting: false
    readonly property bool blocked: !locked || submitting || succeeded
    signal matched()

    Core.Settings {
        id: preferences
        location: "file://" + Quickshell.statePath("lock-method.ini")
        property string lastMethod: "fingerprint"
    }

    function cancel() {
        pending = false;
        failed = false;
        if (pam.active)
            pam.abort();
        if (presence.running) {
            presence.cancelling = true;
            presence.running = false;
        }
        face.cancel();
    }

    function typePassword() {
        if (submitting || succeeded)
            return;
        cancel();
        method = "password";
    }

    function remember(value: string) {
        preferences.lastMethod = value;
        preferences.sync();
    }

    function chooseDefault() {
        if (blocked || method || !fingerprintChecked || !faceChecked)
            return;
        if (preferences.lastMethod === "password" || !available)
            method = "password";
        else
            scan((preferences.lastMethod === "face" && faceReady) || !fingerprintReady ? "face" : "fingerprint");
    }

    function cycle() {
        if (!blocked && available)
            scan(faceReady && (method === "fingerprint" || !fingerprintReady) ? "face" : "fingerprint");
    }

    function scan(next: string) {
        if (blocked || (next === "face" ? !faceReady : !fingerprintReady))
            return;
        cancel();
        method = next;
        pending = true;
        if (next === "face") {
            if (!presence.cancelling)
                presence.running = true;
        } else if (pam.active || !pam.start()) {
            finish("fingerprint", false);
        }
    }

    function finish(source: string, success: bool) {
        if (blocked || !pending || source !== method)
            return;
        pending = false;
        failed = !success;
        if (success)
            matched();
    }

    onLockedChanged: {
        if (locked) {
            probe.running = true;
        } else {
            cancel();
            method = "";
            succeeded = false;
            submitting = false;
            fingerprintReady = false;
            fingerprintChecked = false;
            faceChecked = false;
            probe.running = false;
        }
    }

    // Presence only starts Howdy. Only PAM may report a match.
    Process {
        id: presence
        property bool cancelling: false
        command: ["/usr/bin/python3", "-I", face.script, "wait-face"]
        onExited: code => {
            const cancelled = cancelling;
            cancelling = false;
            if (root.blocked || !root.pending || root.method !== "face")
                return;
            if (cancelled) {
                running = true;
                return;
            }
            if (code === 0)
                face.scan();
            if (!face.pending)
                root.finish("face", false);
        }
    }

    FaceAuth {
        id: face
        visible: root.locked
        onInfoChanged: {
            root.faceChecked = root.locked;
            root.chooseDefault();
        }
        onFinished: matched => root.finish("face", matched)
    }

    Process {
        id: probe
        command: ["/usr/bin/python3", "-I",
            decodeURIComponent(Qt.resolvedUrl("../../scripts/fingerprint.py").toString().replace("file://", "")),
            "lock-status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.locked)
                    return;
                root.fingerprintReady = !!text.trim() && JSON.parse(text).ready === true;
                root.fingerprintChecked = true;
                root.chooseDefault();
            }
        }
    }

    PamContext {
        id: pam
        configDirectory: decodeURIComponent(Qt.resolvedUrl("../../config/pam").toString().replace("file://", ""))
        config: "fingerprint.conf"
        onPamMessage: {
            if (responseRequired) {
                root.finish("fingerprint", false);
                pam.abort();
            }
        }
        onError: root.finish("fingerprint", false)
        onCompleted: result => root.finish("fingerprint", result === PamResult.Success)
    }
}
