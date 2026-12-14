pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
    id: root

    property alias inhibit: idleInhibitor.enabled
    inhibit: StateService.get("caffeine", false)

    function toggleInhibit() {
        inhibit = !inhibit;
    }

    onInhibitChanged: {
        if (StateService.initialized) {
            StateService.set("caffeine", inhibit);
        }
    }

    Connections {
        ignoreUnknownSignals: true
        enabled: StateService != null
        target: StateService
        function onStateLoaded() {
            root.inhibit = StateService.get("caffeine", false);
        }
    }

    IdleInhibitor {
        id: idleInhibitor
        window: PanelWindow {
            implicitWidth: 1
            implicitHeight: 1
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            anchors {
                right: true
                bottom: true
            }
            mask: Region {
                item: null
            }
        }
    }
}
