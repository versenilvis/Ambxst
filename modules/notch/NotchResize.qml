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
        duration: Math.round(Config.animDuration * (motion.expanding ? 1.1 : 0.85))
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.2, 0.78, 0.23, 1, 1, 1]
    }
}
