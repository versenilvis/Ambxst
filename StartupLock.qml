//@ pragma UseQApplication
//@ pragma ShellId AmbxstStartupLock
//@ pragma DataDir $BASE/Ambxst
//@ pragma StateDir $BASE/Ambxst
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.lockscreen

ShellRoot {
    id: root

    readonly property string gate: Quickshell.env("AMBXST_STARTUP_GATE") || ""
    property bool framePresented: false
    readonly property bool ready: framePresented && sessionLock.secure

    onReadyChanged: {
        const prefix = Quickshell.env("XDG_RUNTIME_DIR") + "/ambxst-startup.";
        if (ready && gate.startsWith(prefix) && /^[a-zA-Z0-9]{8}$/.test(gate.slice(prefix.length)))
            Quickshell.execDetached(["rmdir", "--", gate]);
    }

    Component.onCompleted: Quickshell.watchFiles = false

    LockAuth {
        id: lockAuth
        locked: sessionLock.secure && sessionLock.locked
    }

    WlSessionLock {
        id: sessionLock
        locked: true

        LockScreen {
            id: surface
            auth: lockAuth

            Connections {
                target: root.framePresented || !root.gate ? null : surface.contentItem.Window.window
                function onFrameSwapped() {
                    root.framePresented = true;
                }
            }

            lockActive: sessionLock.locked
            onAuthenticated: {
                if (!sessionLock.secure)
                    return;
                sessionLock.locked = false;
                Qt.callLater(Qt.quit);
            }
        }
    }
}
