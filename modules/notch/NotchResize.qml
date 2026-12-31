pragma ComponentBehavior: Bound

import QtQuick
import qs.config

Behavior {
    id: motion

    property bool expanding: false
    enabled: Config.animDuration > 0

    // Sample direction once so an interrupted resize starts from the current bounds.
    onTargetValueChanged: {
        const current = targetProperty.object[targetProperty.name];
        expanding = current > 0 && targetValue > current;
    }

    NumberAnimation {
        duration: Math.round(Config.animDuration * (motion.expanding ? 1.1 : 1))
        easing.type: Easing.BezierSpline
        // Let the opening settle slightly past its target. Close without reversing.
        easing.bezierCurve: motion.expanding
            ? [0.12, 0, 0.22, 1.02, 0.7, 1.015, 0.8, 1.015, 0.9, 1, 1, 1]
            : [0.08, 0, 0.19, 0.62, 0.38, 0.81, 0.56, 0.99, 0.8, 1, 1, 1]
    }
}
