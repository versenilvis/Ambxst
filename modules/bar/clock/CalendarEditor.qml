pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.design as UI
import qs.modules.services
import qs.modules.theme
import qs.config

ColumnLayout {
    id: root

    required property string day
    required property int count
    signal showList()
    signal importRequested()
    spacing: 6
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

    function changeKind(isNote: bool) {
        entry = {note: isNote};
        if (!note) subject.syncRules();
        subject.forceActiveFocus();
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

    component LabelText: UI.UiLabel {
        font.pixelSize: UI.Design.bodySize - 2
    }

    component Field: TextField {
        id: field
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(0)
        color: Colors.overBackground
        placeholderTextColor: Colors.outline
        implicitHeight: 28
        padding: 6
        selectByMouse: true
        background: Rectangle {
            color: UI.Design.raised
            radius: Styling.radius(-6)
            border.width: field.activeFocus ? 1 : 0
            border.color: Colors.red
        }
    }

    component Choice: Switch {
        id: choice
        implicitHeight: 24
        padding: 0
        spacing: 6
        indicator: Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 29
            height: 17
            radius: height / 2
            color: choice.checked ? Colors.red : UI.Design.selected
            border.color: choice.visualFocus || choice.hovered ? UI.Design.ink : "transparent"
            Behavior on color { ColorAnimation { duration: UI.Design.feedbackMs } }
            Rectangle {
                x: 2 + choice.visualPosition * (parent.width - width - 4)
                y: 2
                width: 13
                height: width
                radius: width / 2
                color: choice.checked ? UI.Design.surface : UI.Design.ink
                Behavior on x {
                    enabled: !choice.pressed && UI.Design.motion > 0
                    NumberAnimation { duration: UI.Design.slideMs; easing.type: Easing.OutCubic }
                }
            }
        }
        contentItem: LabelText {
            leftPadding: choice.indicator.width + choice.spacing
            text: choice.text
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
            spacing: 4
            Choice {
                id: enabledBox
                onToggled: reminder.edited = true
                Layout.fillWidth: true
                text: reminder.relative ? "Before event" : "Fixed time"
            }
            Field {
                id: valueField
                onTextEdited: reminder.edited = true
                Layout.preferredWidth: reminder.relative ? 48 : 62
                visible: enabledBox.checked
                horizontalAlignment: TextInput.AlignHCenter
                Accessible.name: reminder.relative ? "Minutes before event" : "Fixed time, HH:mm"
                maximumLength: reminder.relative ? 4 : 5
                inputMethodHints: reminder.relative ? Qt.ImhDigitsOnly : Qt.ImhTime
                placeholderText: reminder.relative ? "10" : "HH:mm"
            }
            LabelText {
                visible: enabledBox.checked && reminder.relative
                text: "min"
                font.pixelSize: Styling.fontSize(-2)
                color: Colors.outline
            }
        }
        Choice {
            id: shared
            onToggled: reminder.edited = true
            visible: enabledBox.checked || checked
            text: enabledBox.checked ? "All with this title"
                : "Disable for same title"
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        radius: UI.Design.rowRadius
        color: UI.Design.raised
        border.color: Qt.alpha(UI.Design.ink, 0.06)

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            anchors.topMargin: 4
            anchors.bottomMargin: 4
            spacing: 0

            RowLayout {
                Field {
                    id: subject
                    property string lastTitle: ""
                    readonly property string normalized: text.trim().toLowerCase().replace(/\s+/g, " ")
                    Layout.fillWidth: true
                    readOnly: root.imported
                    placeholderText: root.note ? "Note title" : "Event title"
                    Accessible.name: placeholderText
                    font.pixelSize: UI.Design.bodySize + 3
                    font.weight: Font.Bold
                    padding: 0
                    leftPadding: 0
                    background: null
                    onAccepted: body.forceActiveFocus()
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
                    Layout.preferredWidth: 72
                    readOnly: root.imported
                    placeholderText: root.imported ? "All day" : "HH:mm"
                    horizontalAlignment: TextInput.AlignHCenter
                    maximumLength: 5
                    font.features: ({"tnum": 1})
                    font.weight: Font.Bold
                    color: Colors.red
                    Accessible.name: "Event time, HH:mm"
                    background: Rectangle {
                        radius: UI.Design.rowRadius
                        color: Qt.alpha(Colors.red, 0.11)
                        border.color: start.activeFocus ? Colors.red : "transparent"
                    }
                }
            }
            ScrollView {
                padding: 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 18
                clip: true
                TextArea {
                    id: body
                    readOnly: root.imported
                    placeholderText: root.imported ? "No description"
                        : root.note ? "Write a note…" : "Add details…"
                    Accessible.name: root.note ? "Note" : "Event details"
                    font.family: Config.theme.font
                    font.pixelSize: UI.Design.bodySize
                    color: UI.Design.ink
                    placeholderTextColor: UI.Design.secondary
                    selectByMouse: true
                    padding: 0
                    leftPadding: 0
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    background: null
                }
            }
        }
    }

    RowLayout {
        visible: !root.note
        Layout.fillWidth: true
        uniformCellSizes: true
        spacing: UI.Design.inset
        Reminder { id: fixed; relative: false; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop }
        Reminder { id: before; relative: true; Layout.fillWidth: true; Layout.alignment: Qt.AlignTop }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: UI.Design.gap
        UI.Pill {
            visible: !root.entry.id && root.count > 0
            glyph: Icons.list
            text: String(root.count)
            hint: "View this day"
            implicitHeight: 30
            onClicked: root.showList()
        }
        UI.Pill {
            visible: !root.entry.id
            glyph: Icons.arrowUp
            text: ".ics"
            hint: "Import calendar"
            implicitHeight: 30
            enabled: CalendarService.ready && !CalendarService.busy
            onClicked: root.importRequested()
        }
        Choice {
            id: weekly
            text: "Repeat weekly"
            visible: !root.note && !root.imported
        }
        LabelText {
            visible: root.imported
            Layout.fillWidth: true
            text: root.entry.startDay !== root.entry.endDay
                ? root.entry.startDay + " – " + root.entry.endDay
                : !root.entry.at ? "All-day reminders start at 00:00" : root.entry.startDay || ""
            color: UI.Design.secondary
        }
        Item { Layout.fillWidth: true; visible: !root.imported }
        UI.Pill {
            text: root.entry.weekly ? "Save series" : "Save"
            implicitHeight: 30
            selected: true
            tint: root.note ? Colors.yellow : Colors.red
            enabled: !CalendarService.busy && CalendarService.ready && !!subject.text.trim()
            onClicked: root.save()
        }
    }
}
