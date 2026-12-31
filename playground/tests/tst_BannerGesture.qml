pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../design"

TestCase {
    name: "BannerGesture"
    when: windowShown
    visible: true
    width: 400
    height: 100

    BannerGesture {
        id: banner
        anchors.fill: parent
        messageId: 1
        label: "Message"
    }
    SignalSpy { id: opens; target: banner; signalName: "opened" }
    SignalSpy { id: hides; target: banner; signalName: "dismissed" }

    function init() {
        opens.clear();
        hides.clear();
        banner.messageId = 1;
    }

    function test_click() {
        mouseClick(banner, 30, 20);
        compare(opens.count, 1);
        compare(hides.count, 0);
    }

    function test_dragUp() {
        mousePress(banner, 90, 50);
        mouseMove(banner, 90, 20);
        compare(banner.lift, 30);
        mouseRelease(banner, 90, 20);
        compare(hides.count, 1);
        compare(opens.count, 0);
    }

    function test_reversal() {
        mousePress(banner, 90, 50);
        mouseMove(banner, 90, 20);
        mouseMove(banner, 90, 50);
        mouseRelease(banner, 90, 50);
        compare(hides.count + opens.count, 0);
    }

    function test_replacement() {
        mousePress(banner, 90, 50);
        banner.messageId = 2;
        mouseRelease(banner, 90, 50);
        compare(hides.count + opens.count, 0);
    }
}
