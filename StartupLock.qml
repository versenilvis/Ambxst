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
    Component.onCompleted: Quickshell.watchFiles = false

    WlSessionLock {
        id: sessionLock
        locked: true

        LockScreen {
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
