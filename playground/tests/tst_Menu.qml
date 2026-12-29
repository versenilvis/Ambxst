pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."

TestCase {
    name: "Menu"
    width: 920
    height: 600
    visible: true
    when: windowShown
    CommandMenu {
        id: menu
        width: 920
        mono: false
        reduced: true
        artwork: ""
        apps: [{name: "Files", detail: "Files", icon: "", tint: "#ffffff"}]
    }

    function test_navigation() {
        const query = findChild(menu, "query");
        verify(query);
        compare(menu.tab, 1);
        compare(menu.results.length, 5);
        mouseClick(menu, 116, 147);
        compare(menu.filter, 1);
        compare(menu.results.length, 2);
        query.forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(menu.item.name, "Ambxst");
        mouseClick(menu, 786, 464);
        verify(menu.isPinned);
        query.text = "glisse";
        compare(menu.results.length, 1);
        verify(!menu.isPinned);
        query.text = "missing";
        compare(menu.item, null);
        menu.activate();
        mouseClick(menu, 59, 82);
        compare(menu.tab, 0);
        compare(query.text, "");
        compare(menu.item.name, "Files");
        mouseClick(menu, 240, 85);
        compare(menu.tab, 2);
        verify(menu.settingOn);
        menu.activate();
        verify(!menu.settingOn);
        menu.width = 440;
        verify(menu.narrow);
        menu.tab = 1;
        menu.filter = 1;
        menu.move(1);
        verify(menu.isPinned);
    }
}
