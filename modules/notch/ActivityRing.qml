pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.design as UI

UI.ProgressRing {
    required property color accent
    tint: accent
    thickness: 2
    track: Qt.alpha(accent, 0.22)
}
