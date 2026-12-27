pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.config

Rectangle {
    id: root
    radius: 20

    property date selected: new Date()
    readonly property string key: CalendarService.key(selected)
    readonly property var entries: CalendarService.items(key)
    readonly property bool picking: picker.visible
    readonly property color minor: Colors.outline
    property bool fromList: false

    function choose(day: date, showList: bool) {
        selected = day;
        CalendarService.loadMonth(day);
        agenda.positionViewAtBeginning();
        editor.visible = false;
        if (CalendarService.ready) CalendarService.message = "";
        visible = true;
        fromList = false;
        if (!showList) editor.edit({note: true});
    }

    function back() {
        if (editor.visible && fromList) editor.visible = false;
        else visible = false;
        if (CalendarService.ready) CalendarService.message = "";
    }

    FileDialog {
        id: picker
        title: "Import calendar"
        nameFilters: ["iCalendar (*.ics *.ICS)"]
        onAccepted: CalendarService.change({
            op: "import", path: decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
        })
    }

    component LabelText: Text {
        font.family: Config.theme.font
        font.pixelSize: 12
        textFormat: Text.PlainText
        color: Colors.overBackground
        elide: Text.ElideRight
    }

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7
        visible: !editor.visible
        RowLayout {
            spacing: 4
            LabelText {
                Layout.fillWidth: true
                text: Qt.formatDate(root.selected, "ddd, d MMM yyyy")
                font.pixelSize: 13
                font.weight: Font.Bold
            }
            Repeater {
                model: ["Event", "Note"]
                NotchAction {
                    required property int index
                    required property string modelData
                    implicitHeight: 29
                    iconSize: 15
                    glyph: index ? Icons.note : Icons.plus
                    text: modelData
                    fill: index ? Qt.alpha("white", 0.08) : Colors.primary
                    ink: index ? Colors.overBackground : Colors.overPrimary
                    onClicked: { root.fromList = true; editor.edit({note: index === 1}); }
                }
            }
            NotchAction {
                glyph: Icons.arrowDown
                text: ".ics"
                hint: "Import .ics"
                implicitHeight: 29
                iconSize: 15
                fill: Qt.alpha("white", 0.06)
                enabled: CalendarService.ready && !CalendarService.busy
                onClicked: picker.open()
            }
            NotchAction {
                glyph: Icons.cancel
                hint: "Back to calendar"
                implicitHeight: 29
                onClicked: root.back()
            }
        }
        ListView {
            id: agenda
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.entries
            ScrollBar.vertical: ScrollBar {}
            LabelText {
                anchors.centerIn: parent
                visible: !agenda.count
                text: "No plans for this day"
                color: root.minor
            }
            delegate: ItemDelegate {
                id: row
                required property var modelData
                width: agenda.width
                height: 35
                hoverEnabled: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: { root.fromList = true; editor.edit(modelData); }
                background: Rectangle {
                    radius: 7
                    color: Qt.alpha("white", row.hovered || row.visualFocus ? 0.11 : 0.045)
                    Rectangle {
                        x: 1
                        y: 5
                        height: 25
                        width: 3
                        radius: 2
                        color: row.modelData.note ? Colors.yellow : Colors.primary
                    }
                }
                contentItem: RowLayout {
                    spacing: 5
                    LabelText {
                        text: row.modelData.note ? "Note" : row.modelData.at || "All day"
                        color: row.modelData.note ? Colors.yellow : Colors.primary
                        font.pixelSize: 11
                    }
                    LabelText {
                        Layout.fillWidth: true
                        text: row.modelData.title
                        font.weight: Font.Medium
                    }
                    LabelText {
                        visible: Object.values(row.modelData.reminders).some(r => r.value != null)
                        text: Icons.bell
                        font.family: Icons.font
                        color: root.minor
                    }
                }
            }
        }
        LabelText {
            Layout.fillWidth: true
            visible: !!text
            text: CalendarService.message
            color: Colors.primary
            wrapMode: Text.Wrap
            maximumLineCount: 3
            font.pixelSize: 11
        }
    }

    CalendarEditor {
        id: editor
        anchors.fill: parent
        anchors.margins: 12
        visible: false
        day: root.key
        count: root.entries.length
        onShowList: editor.visible = false
        onImportRequested: picker.open()
        onCancelled: root.back()
    }
}
