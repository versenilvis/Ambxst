pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."

TestCase {
    name: "Activities"
    when: windowShown
    width: 440
    height: 720
    visible: true

    Recorder { id: recorder; mono: false; reduced: false }
    Activities { id: gallery; width: 440; y: 186; reduced: true; mono: false }

    function test_recorder() {
        mouseClick(recorder, 105, 130);
        verify(recorder.paused);
        verify(recorder.expanded);
        mouseClick(recorder, 176, 130);
        verify(recorder.muted);
        verify(recorder.expanded);
        mouseClick(recorder, 237, 130);
        verify(!recorder.camera);
        mouseClick(recorder, 47, 130);
        verify(recorder.stopped);
        mouseClick(recorder, 100, 62);
        verify(!recorder.expanded);
        wait(70);
        mouseClick(recorder, 210, 90);
        verify(recorder.expanded);
        tryCompare(recorder, "progress", 1, 1500);
        recorder.reduced = true;
        mouseClick(recorder, 90, 72);
        compare(recorder.progress, 0);
        mouseClick(recorder, 216, 90);
        compare(recorder.progress, 1);
    }
    function test_gallery() {
        compare(gallery.count, 1);
        mouseClick(gallery, 345, 250);
        verify(gallery.running);
        mouseClick(gallery, 345, 250);
        verify(!gallery.running);
        gallery.width = 1060;
        tryCompare(gallery, "count", 3);
        gallery.width = 440;
    }
}
