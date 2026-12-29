pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../design"

TestCase {
    name: "MenuWheel"
    width: 320
    height: 240
    visible: true
    when: windowShown

    Flickable {
        id: viewport
        anchors.fill: parent
        contentHeight: 2000
        Behavior on contentY {
            enabled: !wheel.active
            NumberAnimation { duration: 150 }
        }
        boundsBehavior: Flickable.StopAtBounds
        MenuWheel { id: wheel; view: viewport }
    }

    function test_wheel() {
        viewport.contentY = 0;
        tryCompare(viewport, "contentY", 0);
        for (let i = 1; i <= 3; i++) {
            mouseWheel(viewport, 50, 50, 0, -120);
            compare(viewport.contentY, wheel.step * i);
            verify(!viewport.moving);
        }
        mouseWheel(viewport, 50, 50, 0, 120);
        compare(viewport.contentY, wheel.step * 2);
        mouseWheel(viewport, 50, 50, 0, 60);
        compare(viewport.contentY, wheel.step * 1.5);
    }

    function test_bounds() {
        viewport.contentY = 1;
        tryCompare(viewport, "contentY", 1);
        mouseWheel(viewport, 50, 50, 0, 120);
        compare(viewport.contentY, 0);
        viewport.contentY = viewport.contentHeight - viewport.height - 1;
        tryCompare(viewport, "contentY", viewport.contentHeight - viewport.height - 1);
        mouseWheel(viewport, 50, 50, 0, -120);
        compare(viewport.contentY, viewport.contentHeight - viewport.height);
    }
}
