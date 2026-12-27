pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.modules.globals

Item {
    id: root

    property string currentTime: ""
    property string currentDayAbbrev: ""
    property string currentHours: ""
    property string currentMinutes: ""
    property string currentSeconds: ""
    property string currentFullDate: ""

    required property var bar
    property bool vertical: false
    property bool isHovered: false
    property bool layerEnabled: true

    // Popup visibility state
    property bool popupOpen: clockPopup.visible

    Layout.preferredWidth: vertical ? 36 : buttonBg.implicitWidth
    Layout.preferredHeight: vertical ? buttonBg.implicitHeight : 36

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    // Main button
    StyledRect {
        id: buttonBg
        variant: root.popupOpen ? "primary" : "bg"
        anchors.fill: parent
        enableShadow: root.layerEnabled

        implicitWidth: vertical ? 36 : rowLayout.implicitWidth + 24
        implicitHeight: vertical ? columnLayout.implicitHeight + 24 : 36

        Rectangle {
            anchors.fill: parent
            color: Styling.srItem("overprimary")
            opacity: root.popupOpen ? 0 : (root.isHovered ? 0.25 : 0)
            radius: parent.radius ?? 0

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        RowLayout {
            id: rowLayout
            visible: !root.vertical
            anchors.centerIn: parent
            spacing: 8

            Text {
                id: dayDisplay
                text: root.currentDayAbbrev
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
                font.pixelSize: Config.theme.fontSize
                font.family: Config.theme.font
                font.bold: true
            }

            Separator {
                id: separator
                vert: true
            }

            Text {
                id: timeDisplay
                text: root.currentTime
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
                font.pixelSize: Config.theme.fontSize
                font.family: Config.theme.font
                font.bold: true
            }
        }

        ColumnLayout {
            id: columnLayout
            visible: root.vertical
            anchors.centerIn: parent
            spacing: 4
            Layout.alignment: Qt.AlignHCenter

            Text {
                id: dayDisplayV
                text: root.currentDayAbbrev
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
                font.pixelSize: Config.theme.fontSize
                font.family: Config.theme.font
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignHCenter
            }

            Separator {
                id: separatorV
                vert: false
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                id: hoursDisplayV
                text: root.currentHours
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
                font.pixelSize: Config.theme.fontSize
                font.family: Config.theme.font
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                id: minutesDisplayV
                text: root.currentMinutes
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
                font.pixelSize: Config.theme.fontSize
                font.family: Config.theme.font
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignHCenter
            }

            // Text {
            //     id: secondsDisplayV
            //     text: root.currentSeconds
            //     color: root.popupOpen ? buttonBg.item : Colors.outline
            //     font.pixelSize: Config.theme.fontSize - 2
            //     font.family: Config.theme.font
            //     horizontalAlignment: Text.AlignHCenter
            //     wrapMode: Text.NoWrap
            //     Layout.alignment: Qt.AlignHCenter
            // }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            cursorShape: Qt.PointingHandCursor
            onClicked: clockPopup.toggle()
        }
    }

    // A keyboard-capable layer keeps editing in the same card as the month grid.
    PanelWindow {
        id: clockPopup
        screen: root.bar.screen
        visible: false
        color: "transparent"
        implicitWidth: calendarCard.implicitWidth
        implicitHeight: calendarCard.implicitHeight
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "ambxst-calendar"
        WlrLayershell.keyboardFocus: agenda.picking ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
        anchors {
            top: root.bar.barPosition !== "bottom"
            bottom: root.bar.barPosition === "bottom"
            right: root.bar.barPosition !== "left"
            left: root.bar.barPosition === "left"
        }
        readonly property int inset: root.bar.barTotalSize + 4
        property int offset: 8
        margins {
            top: root.vertical ? clockPopup.offset : clockPopup.inset
            bottom: clockPopup.inset
            left: clockPopup.inset
            right: root.vertical ? clockPopup.inset : clockPopup.offset
        }

        function showDay(day) {
            const pos = buttonBg.mapToItem(root.bar.contentItem, 0, 0);
            offset = root.vertical
                ? Math.max(8, Math.min(screen.height - implicitHeight - 8, pos.y - implicitHeight / 2))
                : Math.max(8, Math.min(screen.width - implicitWidth - 8, screen.width - pos.x - buttonBg.width - 40));
            calendarCard.now = new Date();
            const now = calendarCard.now;
            calendarCard.monthShift = day ? (day.getFullYear() - now.getFullYear()) * 12
                + day.getMonth() - now.getMonth() : 0;
            if (day) agenda.choose(day, false);
            else agenda.visible = false;
            visible = true;
            reveal.restart();
        }

        NumberAnimation {
            id: reveal
            target: clockPopup.contentItem
            property: "opacity"
            from: 0
            to: 1
            duration: Config.animDuration
            easing.type: Easing.OutCubic
        }

        function toggle() {
            if (visible) visible = false;
            else showDay(null);
        }

        HyprlandFocusGrab {
            windows: [clockPopup]
            active: clockPopup.visible && !agenda.picking
            onCleared: if (!agenda.picking) clockPopup.visible = false
        }
        Shortcut {
            sequence: "Escape"
            enabled: clockPopup.visible && !agenda.picking
            onActivated: {
                if (agenda.visible) agenda.back();
                else clockPopup.visible = false;
            }
        }
        CalendarCard {
            id: calendarCard
            visible: !agenda.visible
            onDayChosen: (day, showList) => agenda.choose(day, showList)
        }
        CalendarAgenda {
            id: agenda
            anchors.fill: parent
            visible: false
            color: calendarCard.cardBg
            border.color: calendarCard.cardBorder
        }
    }

    Connections {
        target: CalendarService
        function onOpenDay(day) {
            if (root.vertical === (root.bar.orientation === "vertical") && root.bar.screen.name === Hyprland.focusedMonitor?.name)
                clockPopup.showDay(day);
        }
    }

    Connections {
        target: GlobalStates
        function onToggleCalendar() {
            if ((root.vertical && root.bar.orientation === "vertical") || (!root.vertical && root.bar.orientation !== "vertical")) {
                clockPopup.toggle()
            }
        }
    }

    function scheduleNextDayUpdate() {
        var now = new Date();
        var next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 0, 0, 1);
        var ms = next - now;
        dayUpdateTimer.interval = ms;
        dayUpdateTimer.start();
    }

    function updateDay() {
        var now = new Date();
        var day = Qt.formatDateTime(now, Qt.locale(), "ddd");
        root.currentDayAbbrev = day.slice(0, 3).charAt(0).toUpperCase() + day.slice(1, 3);
        root.currentFullDate = Qt.formatDateTime(now, Qt.locale(), "dddd, MMMM d, yyyy");
        scheduleNextDayUpdate();
    }

    Timer {
        id: timeTimer
        interval: Math.max(100, (60 - new Date().getSeconds()) * 1000 - new Date().getMilliseconds() + 50)
        running: true
        repeat: true
        onTriggered: {
            var now = new Date();
            var formatted = Qt.formatDateTime(now, "hh:mm");
            var parts = formatted.split(":");
            root.currentTime = formatted;
            root.currentHours = parts[0];
            root.currentMinutes = parts[1];
            // root.currentSeconds = parts[2];
            timeTimer.interval = Math.max(100, (60 - now.getSeconds()) * 1000 - now.getMilliseconds() + 50);
        }
    }

    Timer {
        id: dayUpdateTimer
        repeat: false
        running: false
        onTriggered: updateDay()
    }

    Component.onCompleted: {
        var now = new Date();
        var formatted = Qt.formatDateTime(now, "hh:mm");
        var parts = formatted.split(":");
        root.currentTime = formatted;
        root.currentHours = parts[0];
        root.currentMinutes = parts[1];
        // root.currentSeconds = parts[2];
        updateDay();
    }
}
