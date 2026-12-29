pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    property bool inset: false
    color: inset ? Design.raised : Design.surface
    radius: inset ? Design.innerRadius : Design.panelRadius
}
