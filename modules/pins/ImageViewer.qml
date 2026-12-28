pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.notch
import qs.modules.theme
import qs.config

Item {
    id: root

    property Item image: null
    property bool alreadyPinned: false
    readonly property alias frame: frame
    readonly property bool active: image !== null
    readonly property bool closing: motion.running && motion.to === 0
    property rect origin
    property real progress: 0
    readonly property real fit: Math.min(width * 0.94 / Math.max(1, origin.width),
        height * 0.92 / Math.max(1, origin.height))
    signal returned()
    signal pinRequested()

    visible: active

    function open(item: Item) {
        if (active || !item.paintedWidth || !item.paintedHeight) return;
        const pos = item.mapToItem(root, (item.width - item.paintedWidth) / 2,
            (item.height - item.paintedHeight) / 2);
        origin = Qt.rect(pos.x, pos.y, item.paintedWidth, item.paintedHeight);
        image = item;
        forceActiveFocus();
        moveTo(1);
    }

    function close() {
        if (active && !closing) moveTo(0);
    }

    function reset() {
        motion.stop();
        image = null;
        progress = 0;
    }

    function moveTo(destination: real) {
        motion.stop();
        motion.to = destination;
        motion.duration = Math.round(Config.animDuration * (destination ? 1 : 0.8)
            * Math.abs(destination - progress));
        motion.start();
    }

    NumberAnimation {
        id: motion
        target: root
        property: "progress"
        easing.type: Easing.InOutCubic
        onFinished: {
            if (to === 0) {
                root.reset();
                root.returned();
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.88 * root.progress
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.close()
        }
    }

    // Move the existing image so animated GIFs keep their playback position.
    Item {
        id: frame
        readonly property real factor: 1 + (root.fit - 1) * root.progress
        width: root.origin.width * factor
        height: root.origin.height * factor
        x: root.origin.x * (1 - root.progress) + (root.width - root.origin.width * root.fit) / 2 * root.progress
        y: root.origin.y * (1 - root.progress) + (root.height - root.origin.height * root.fit) / 2 * root.progress
        MouseArea { anchors.fill: parent }
    }

    NotchAction {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 20
        glyph: root.alreadyPinned ? Icons.unpin : Icons.pin
        text: root.alreadyPinned ? "Pinned" : "Pin"
        hint: root.alreadyPinned ? "Already pinned" : "Pin to screen"
        enabled: !root.alreadyPinned
        fill: Colors.surfaceContainer
        ink: root.alreadyPinned ? Colors.outline : Colors.overBackground
        visible: root.active && !root.closing
        onClicked: root.pinRequested()
    }
}
