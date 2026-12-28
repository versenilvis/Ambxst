pragma ComponentBehavior: Bound

import QtQuick
import qs.config

Behavior {
    id: motion

    property bool expanding: false
    enabled: Config.animDuration > 0

    // Capture the direction once so crossing the target doesn't change the easing.
    onTargetValueChanged: {
        const current = targetProperty.object[targetProperty.name];
        expanding = current > 0 && targetValue > current;
    }

    NumberAnimation {
        duration: Math.round(Config.animDuration * (motion.expanding ? 1.25 : 0.85))
        easing.type: motion.expanding ? Easing.OutBack : Easing.OutQuart
        easing.overshoot: motion.targetProperty.name === "implicitHeight" ? 1.2 : 1.0
    }
}
