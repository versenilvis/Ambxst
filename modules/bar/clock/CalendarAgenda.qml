pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import qs.modules.design as UI
import qs.modules.services
import qs.modules.theme

Rectangle {
    id: root
    radius: 20

    property date selected: new Date()
    readonly property string key: CalendarService.key(selected)
    readonly property var entries: CalendarService.items(key)
    readonly property bool picking: picker.visible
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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: UI.Design.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: UI.Design.gap

            UI.Pill {
                symbol: true
                implicitHeight: 30
                pixels: 15
                text: Icons.arrowLeft
                hint: editor.visible && root.fromList ? "Back to day" : "Back to calendar"
                onClicked: root.back()
            }
            UI.UiLabel {
                text: Qt.formatDate(root.selected, "d")
                color: Colors.red
                font.pixelSize: 34
                font.weight: Font.Black
                font.letterSpacing: -1
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: Qt.formatDate(root.selected, "dddd")
                    font.weight: Font.Bold
                }
                UI.UiLabel {
                    Layout.fillWidth: true
                    text: Qt.formatDate(root.selected, "MMMM yyyy")
                    font.pixelSize: UI.Design.bodySize - 2
                    color: UI.Design.secondary
                }
            }
            UI.Segments {
                visible: editor.visible && !editor.entry.id
                labels: ["Note", "Event"]
                current: editor.note ? 0 : 1
                implicitHeight: 32
                color: UI.Design.raised
                selection: UI.Design.selected
                onChosen: index => editor.changeKind(index === 0)
            }
            UI.Pill {
                visible: !editor.visible
                text: "Import .ics"
                hint: "Import calendar"
                implicitHeight: 30
                flat: true
                pixels: UI.Design.bodySize - 2
                enabled: CalendarService.ready && !CalendarService.busy
                onClicked: picker.open()
            }
            UI.Pill {
                visible: !editor.visible
                text: "Add"
                glyph: Icons.plus
                tint: Colors.red
                selected: true
                implicitHeight: 30
                onClicked: {
                    root.fromList = true;
                    editor.edit({note: true});
                }
            }
            UI.Pill {
                visible: editor.visible && !!editor.entry.id
                symbol: !editor.confirming
                implicitHeight: 30
                pixels: editor.confirming ? 12 : 16
                text: editor.confirming ? (editor.entry.weekly ? "Delete series?" : "Delete?") : Icons.trash
                hint: editor.confirming ? text : "Delete"
                foreground: Colors.red
                enabled: CalendarService.ready && !CalendarService.busy
                onClicked: {
                    if (editor.confirming) CalendarService.change({op: "delete", id: editor.entry.id});
                    else editor.confirming = true;
                }
            }
        }

        ListView {
            id: agenda
            visible: !editor.visible
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.entries
            ScrollBar.vertical: ScrollBar {}
            UI.UiLabel {
                anchors.centerIn: parent
                visible: !agenda.count
                text: "No plans for this day"
                color: UI.Design.secondary
            }
            delegate: ItemDelegate {
                id: row
                required property var modelData
                width: agenda.width
                height: 52
                padding: UI.Design.gap
                hoverEnabled: true
                readonly property color tint: modelData.note ? Colors.yellow : Colors.red
                readonly property string timeLabel: modelData.note ? "Note" : modelData.at || "All day"
                Accessible.name: timeLabel + " " + modelData.title
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: {
                    root.fromList = true;
                    editor.edit(modelData);
                }
                background: Rectangle {
                    radius: UI.Design.rowRadius
                    color: row.down ? UI.Design.selected : row.hovered || row.visualFocus
                        ? UI.Design.raised : "transparent"
                    Behavior on color { ColorAnimation { duration: UI.Design.feedbackMs } }
                }
                contentItem: RowLayout {
                    spacing: 10
                    UI.UiLabel {
                        Layout.preferredWidth: 48
                        text: row.timeLabel
                        font.features: ({"tnum": 1})
                        font.pixelSize: UI.Design.bodySize - 1
                        color: row.tint
                    }
                    Rectangle {
                        implicitWidth: 3
                        implicitHeight: 30
                        radius: 2
                        color: row.tint
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        UI.UiLabel {
                            Layout.fillWidth: true
                            text: row.modelData.title
                            font.weight: Font.DemiBold
                        }
                        UI.UiLabel {
                            Layout.fillWidth: true
                            visible: !!text
                            text: (row.modelData.body || "").split("\n")[0]
                            color: UI.Design.secondary
                            font.pixelSize: UI.Design.bodySize - 2
                        }
                    }
                    UI.Glyph {
                        visible: Object.values(row.modelData.reminders ?? {}).some(r => r.value != null)
                        text: Icons.bell
                        size: 15
                        color: row.tint
                    }
                    UI.Glyph {
                        text: Icons.caretRight
                        size: 13
                        color: row.hovered ? UI.Design.ink : UI.Design.secondary
                    }
                }
            }
        }

        CalendarEditor {
            id: editor
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: false
            day: root.key
            count: root.entries.length
            onShowList: editor.visible = false
            onImportRequested: picker.open()
        }
        UI.UiLabel {
            Layout.fillWidth: true
            visible: !!text
            text: CalendarService.message
            color: Colors.red
            wrapMode: Text.Wrap
            maximumLineCount: editor.visible ? 1 : 2
            font.pixelSize: UI.Design.bodySize - 2
        }
    }
}
