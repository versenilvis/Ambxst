pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.config

ColumnLayout {
    id: root

    required property string day
    required property int count
    signal cancelled()
    signal showList()
    signal importRequested()
    spacing: 5
    property var entry: ({})
    property bool confirming: false
    readonly property bool imported: !!entry.imported
    readonly property bool note: !!entry.note

    function edit(item) {
        visible = true;
        if (CalendarService.ready) CalendarService.message = "";
        entry = item;
        confirming = false;
        subject.text = item.title || "";
        subject.lastTitle = subject.normalized;
        body.text = item.body || "";
        start.text = item.at ?? "09:00";
        weekly.checked = !!item.weekly;
        fixed.load(item.reminders?.fixed);
        before.load(item.reminders?.before);
        if (!imported) subject.forceActiveFocus();
    }

    function save() {
        CalendarService.change({op: "save", entry: {
            id: entry.id, day: entry.origin || day, imported, note,
            title: subject.text, body: body.text, at: start.text,
            weekly: !note && weekly.checked,
            reminders: {fixed: fixed.settings(), before: before.settings()}
        }});
    }

    Connections {
        target: CalendarService
        function onSaved() { root.visible = false; }
    }

    component LabelText: Text {
        textFormat: Text.PlainText
        color: Colors.overBackground
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(0)
        elide: Text.ElideRight
    }

    component Field: TextField {
        id: field
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(0)
        color: Colors.overBackground
        placeholderTextColor: Colors.outline
        implicitHeight: 30
        padding: 6
        selectByMouse: true
        background: Rectangle {
            color: Qt.alpha("white", 0.08)
            radius: Styling.radius(-6)
            border.width: field.activeFocus ? 1 : 0
            border.color: Colors.primary
        }
    }

    component Choice: CheckBox {
        id: choice
        implicitHeight: 24
        font.family: Config.theme.font
        font.pixelSize: 12
        padding: 0
        spacing: 8
        indicator: Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 17
            height: width
            radius: 5
            color: choice.checked ? Colors.primary : Qt.alpha("white", 0.08)
            border.color: choice.checked || choice.hovered || choice.visualFocus ? Colors.primary : Colors.outline
            LabelText {
                anchors.centerIn: parent
                visible: choice.checked
                text: Icons.accept
                font.family: Icons.font
                font.pixelSize: 13
                color: Colors.overPrimary
            }
        }
        contentItem: LabelText {
            leftPadding: choice.indicator.width + choice.spacing
            verticalAlignment: Text.AlignVCenter
            text: choice.text
            font.pixelSize: 12
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    component Reminder: ColumnLayout {
        id: reminder
        required property bool relative
        property bool edited: false
        spacing: 0

        function load(setting) {
            edited = false;
            enabledBox.checked = setting?.value != null;
            shared.checked = !!setting?.shared;
            valueField.text = String(setting?.value ?? (relative ? 10 : "08:00"));
        }

        function inherit(value) {
            if (!edited && (shared.checked || !enabledBox.checked))
                load({value: value, shared: value != null});
        }

        function settings() {
            const v = relative ? (/^\d+$/.test(valueField.text) ? Number(valueField.text) : 0)
                               : valueField.text;
            return {value: enabledBox.checked ? v : null, shared: shared.checked};
        }

        RowLayout {
            Choice {
                id: enabledBox
                onToggled: reminder.edited = true
                Layout.fillWidth: true
                text: reminder.relative ? "Before event" : "Fixed time"
            }
            Field {
                id: valueField
                onTextEdited: reminder.edited = true
                Layout.preferredWidth: 56
                visible: enabledBox.checked
                horizontalAlignment: TextInput.AlignHCenter
                Accessible.name: reminder.relative ? "Minutes before event" : "Fixed time, HH:mm"
                maximumLength: reminder.relative ? 4 : 5
                inputMethodHints: reminder.relative ? Qt.ImhDigitsOnly : Qt.ImhTime
                placeholderText: reminder.relative ? "10" : "HH:mm"
            }
            LabelText {
                visible: enabledBox.checked
                Layout.preferredWidth: 23
                text: reminder.relative ? "min" : "24h"
                font.pixelSize: Styling.fontSize(-2)
                color: Colors.outline
            }
        }
        Choice {
            id: shared
            onToggled: reminder.edited = true
            Layout.leftMargin: 3
            visible: enabledBox.checked || checked
            text: enabledBox.checked ? "All with this title"
                : "Disable for all with this title"
        }
    }

    RowLayout {
        spacing: 4
        NotchAction {
            glyph: Icons.arrowLeft
            hint: "Back to calendar"
            implicitHeight: 28
            onClicked: root.cancelled()
        }
        LabelText {
            Layout.fillWidth: true
            font.weight: Font.DemiBold
            text: Qt.formatDate(new Date(root.day + "T12:00:00"), "ddd, d MMM")
        }
        Repeater {
            model: root.entry.id ? [] : ["Note", "Event"]
            NotchAction {
                required property int index
                required property string modelData
                implicitHeight: 28
                glyph: index ? Icons.clock : Icons.note
                text: modelData
                active: root.note === (index === 0)
                iconSize: 14
                onClicked: {
                    root.entry = {note: index === 0};
                    if (!root.note) subject.syncRules();
                }
            }
        }
        NotchAction {
            visible: !root.entry.id && root.count > 0
            glyph: Icons.list
            text: String(root.count)
            hint: "View this day"
            implicitHeight: 28
            onClicked: root.showList()
        }
        NotchAction {
            visible: !root.entry.id
            glyph: Icons.arrowDown
            hint: "Import .ics"
            implicitHeight: 28
            enabled: CalendarService.ready && !CalendarService.busy
            onClicked: root.importRequested()
        }
        NotchAction {
            visible: !!root.entry.id
            glyph: Icons.trash
            implicitHeight: 28
            hint: "Delete"
            ink: Colors.red
            text: root.confirming ? (root.entry.weekly ? "Delete series?" : "Delete?") : ""
            enabled: CalendarService.ready && !CalendarService.busy
            onClicked: {
                if (root.confirming) CalendarService.change({op: "delete", id: root.entry.id});
                else root.confirming = true;
            }
        }
        NotchAction {
            glyph: Icons.accept
            implicitHeight: 28
            text: root.entry.weekly ? "Save series" : "Save"
            fill: Colors.primary
            ink: Colors.overPrimary
            enabled: !CalendarService.busy && CalendarService.ready && !!subject.text.trim()
            onClicked: root.save()
        }
    }
    RowLayout {
        Field {
            id: subject
            property string lastTitle: ""
            readonly property string normalized: text.trim().toLowerCase().replace(/\s+/g, " ")
            Layout.fillWidth: true
            readOnly: root.imported
            placeholderText: root.note ? "Note title" : "Event title"
            onTextEdited: syncRules()
            function syncRules() {
                if (root.note || root.imported || normalized === lastTitle) return;
                lastTitle = normalized;
                const rule = CalendarService.rules[normalized];
                fixed.inherit(rule?.fixed);
                before.inherit(rule?.before);
            }
        }
        Field {
            id: start
            visible: !root.note
            Layout.preferredWidth: 84
            readOnly: root.imported
            placeholderText: root.imported ? "All day" : "HH:mm"
            horizontalAlignment: TextInput.AlignHCenter
            maximumLength: 5
            Accessible.name: "Event time, HH:mm"
        }
    }
    ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 25
        TextArea {
            id: body
            readOnly: root.imported
            placeholderText: root.imported ? "No description" : "Write a note…"
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(0)
            color: Colors.overBackground
            placeholderTextColor: Colors.outline
            selectByMouse: true
            padding: 6
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            background: Rectangle {
                color: Qt.alpha("white", 0.08)
                radius: Styling.radius(-6)
                border.width: body.activeFocus ? 1 : 0
                border.color: Colors.primary
            }
        }
    }
    RowLayout {
        visible: !root.note
        LabelText {
            Layout.fillWidth: true
            visible: !root.note
            text: root.imported && !root.entry.at ? "Reminders · All-day events start at 00:00"
                : root.entry.weekly ? "Reminders · Weekly series" : "Reminders"
            font.weight: Font.DemiBold
        }
        Choice {
            id: weekly
            text: "Repeat weekly"
            visible: !root.imported
        }
        LabelText {
            Layout.fillWidth: true
            visible: root.imported
            text: root.entry.startDay !== root.entry.endDay
                ? root.entry.startDay + " – " + root.entry.endDay : root.entry.startDay || ""
            font.pixelSize: Styling.fontSize(-2)
        }
    }
    RowLayout {
        visible: !root.note
        Layout.preferredHeight: 55
        uniformCellSizes: true
        spacing: 10
        Reminder { id: fixed; relative: false; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop }
        Reminder { id: before; relative: true; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop }
    }
    LabelText {
        Layout.fillWidth: true
        text: CalendarService.message
        visible: text.length > 0
        wrapMode: Text.Wrap
        maximumLineCount: 2
        font.pixelSize: 12
    }
}
