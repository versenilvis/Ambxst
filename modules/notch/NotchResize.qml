pragma ComponentBehavior: Bound

import QtQuick
import qs.config

Behavior {
    id: motion

    property bool expanding: false
    property bool closing: false
    enabled: Config.animDuration > 0

    // Sample direction once so an interrupted resize starts from the current bounds.
    onTargetValueChanged: {
        const current = targetProperty.object[targetProperty.name];
        expanding = current > 0 && targetValue > current;
    }

    NumberAnimation {
        duration: motion.closing ? Config.animDuration : Math.round(Config.animDuration * (motion.expanding ? 1.1 : 0.85))
        easing.type: Easing.BezierSpline
        easing.bezierCurve: motion.closing ? [0.3, 0.12, 0.34, 1, 1, 1] : [0.2, 0.78, 0.23, 1, 1, 1]
    }
}
