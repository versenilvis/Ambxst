pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../design"

TestCase {
    name: "LevelSlider"
    width: 240
    height: 64
    visible: true
    when: windowShown

    LevelSlider {
        id: level
        width: 220
        Accessible.name: "Microphone"
    }

    function init() {
        level.enabled = true;
        level.value = 0.5;
        level.muted = false;
    }

    function test_drag_reversal_and_limits() {
        mousePress(level, 110, 18);
        mouseMove(level, 220, 18);
        compare(level.value, 1);
        mouseMove(level, 0, 18);
        compare(level.value, 0);
        mouseRelease(level, 0, 18);
    }

    function test_drag_one_percent_steps() {
        mousePress(level, 110, 18);
        mouseMove(level, 112, 18);
        fuzzyCompare(level.value, 0.51, 0.001);
        mouseMove(level, 114, 18);
        fuzzyCompare(level.value, 0.52, 0.001);
        mouseRelease(level, 114, 18);
    }

    function test_whole_track_is_clickable() {
        mouseClick(level, 55, 5);
        fuzzyCompare(level.value, 0.25, 0.001);
        mouseClick(level, 165, 30);
        fuzzyCompare(level.value, 0.75, 0.001);
    }

    function test_mute_keeps_level() {
        level.muted = true;
        compare(level.value, 0.5);
        level.forceActiveFocus();
        keyClick(Qt.Key_Right);
        fuzzyCompare(level.value, 0.51, 0.001);
        verify(level.muted);
    }

    function test_wheel_and_disabled() {
        mouseWheel(level, 100, 18, 0, 120);
        fuzzyCompare(level.value, 0.51, 0.001);
        level.enabled = false;
        mouseClick(level, 2, 18);
        fuzzyCompare(level.value, 0.51, 0.001);
    }
}
