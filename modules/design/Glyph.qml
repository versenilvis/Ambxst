pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "Symbols.js" as Symbols

Item {
    id: root
    required property string text
    property bool filled: false
    property int size: 20
    property color color: Design.ink
    property string custom: Symbols.artwork[text] ?? ""
    readonly property bool hasArtwork: art.status === Image.Ready
    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    Image {
        id: art
        visible: false
        source: root.custom ? "icons/" + root.custom + ".svg" : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
    }
    Loader {
        anchors.fill: parent
        active: root.hasArtwork
        sourceComponent: MultiEffect {
            source: art
            brightness: 1
            colorization: 1
            colorizationColor: root.color
        }
    }
    Text {
        visible: !root.hasArtwork
        anchors.centerIn: parent
        text: root.text
        color: root.color
        font.family: root.filled ? Symbols.fill : Symbols.bold
        font.pixelSize: root.size
    }
}
