pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick

QtObject {
    // Standalone defaults. The desktop binds these to the active theme.
    property string bodyFont: "SF Pro Text"
    property string displayFont: "SF Pro Display"
    property int bodySize: 14
    property int rowRadius: 13
    property int panelRadius: 28
    property int innerRadius: 18
    property int motion: 300
    property color ink: "#f5f5f5"
    property color secondary: "#ababaf"
    property color accent: "#c6b4ff"
    property color surface: "#0b0b0d"
    property color raised: "#151518"
    property color selected: "#39393d"

    readonly property int gap: 8
    readonly property int inset: 16
    readonly property int controlHeight: 36
    readonly property int feedbackMs: Math.round(Math.max(0, motion) / 3)
    readonly property int slideMs: Math.round(Math.max(0, motion) * 0.63)
}
