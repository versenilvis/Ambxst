pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

Item {
    id: root
    required property real progress
    readonly property real fraction: Number.isFinite(progress) ? Math.max(0, Math.min(1, progress)) : 0
    required property color tint
    property int thickness: 6
    property color track: Qt.alpha(tint, 0.14)
    height: width
    readonly property real line: Math.min(Math.max(0, thickness), Math.min(width, height))
    readonly property real radius: Math.max(0, (Math.min(width, height) - line) / 2)
    Shape {
        preferredRendererType: Shape.CurveRenderer
        anchors.fill: parent
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.track
            strokeWidth: root.line
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.radius
                radiusY: radiusX
                startAngle: -90
                sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.tint
            strokeWidth: root.line
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.radius
                radiusY: radiusX
                startAngle: -90
                sweepAngle: root.fraction * 360
            }
        }
    }
}
