pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../design"

TestCase {
    name: "RulerSlider"
    width: 320
    height: 60
    visible: true
    when: windowShown

    RulerSlider {
        id: ruler
        width: 300
        to: 200
        Accessible.name: "Playback position"
    }

    function init() {
        ruler.enabled = true;
        ruler.value = 50;
        mouseMove(ruler, 0, 48);
    }

    function test_hover_does_not_seek() {
        mouseMove(ruler, 225, 15);
        tryCompare(ruler, "previewing", true);
        fuzzyCompare(ruler.preview, 0.75, 0.01);
        compare(ruler.value, 50);
        mouseMove(ruler, 0, 48);
        tryCompare(ruler, "previewing", false);
    }

    function test_drag() {
        mousePress(ruler, 75, 15);
        mouseMove(ruler, 240, 15);
        fuzzyCompare(ruler.preview, 0.8, 0.01);
        mouseRelease(ruler, 240, 15);
        fuzzyCompare(ruler.value, 160, 1);
    }

    function test_unavailable() {
        ruler.enabled = false;
        mouseClick(ruler, 225, 15);
        verify(!ruler.previewing);
        compare(ruler.value, 50);
    }
}
