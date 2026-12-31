pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../../modules/widgets/dashboard/clipboard/clipboard_utils.js" as ClipboardUtils

TestCase {
    id: test
    name: "ClipboardHistory"
    width: 292
    height: 526
    visible: true
    when: windowShown

    ListView {
        id: history
        anchors.fill: parent
        cacheBuffer: 120
        model: ListModel {}
        delegate: Item {
            required property int index
            width: history.width
            height: 56
        }
    }

    function test_reopenAfterRefresh() {
        const entries = Array.from({length: 50}, (_, i) => ({id: String(i)}));
        ClipboardUtils.replaceHistory(history, entries);
        history.currentIndex = 37;
        history.positionViewAtIndex(37, ListView.End);
        tryVerify(() => history.contentY > history.height);
        history.visible = false;
        entries.unshift({id: "new"});
        ClipboardUtils.replaceHistory(history, entries);
        history.visible = true;
        history.currentIndex = 0;
        history.positionViewAtBeginning();
        history.forceLayout();
        for (const index of [0, 1, 0]) {
            history.currentIndex = index;
            compare(history.indexAt(10, history.contentY + index * 56 + 20), index);
            compare(history.currentItem.y, index * 56);
        }
    }
}
