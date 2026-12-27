pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Templates as T
import qs.config

Translate {
    id: motion

    required property T.AbstractButton button
    readonly property bool enabled: button !== null && button.visible && Config.animDuration > 0
    property real offset: !enabled ? 0 : button.pressed ? 2 : button.hovered ? -2 : 0
    property real bounce: 0
    y: enabled ? offset + bounce : 0

    Behavior on offset {
        enabled: motion.enabled
        NumberAnimation {
            duration: Config.animDuration / 4
            easing.type: Easing.OutQuad
        }
    }

    property Connections clicks: Connections {
        target: motion.button
        function onPressed() {
            motion.jump.stop();
            motion.bounce = 0;
        }
        function onClicked() {
            if (motion.enabled) motion.jump.restart();
        }
    }

    property SequentialAnimation jump: SequentialAnimation {
        NumberAnimation {
            target: motion
            property: "bounce"
            to: -5
            duration: Config.animDuration / 3
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: motion
            property: "bounce"
            to: 0
            duration: Config.animDuration * 2 / 3
            easing.type: Easing.OutBounce
        }
    }
}
