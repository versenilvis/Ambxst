pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.theme
import qs.modules.bar.clock

BaseWidget {
    id: root

    widgetId: "calendar"
    title: "Calendar"
    icon: Icons.calendar

    width: calendarCard.implicitWidth > 0 ? calendarCard.implicitWidth : 440
    height: calendarCard.implicitHeight > 0 ? calendarCard.implicitHeight : 248
    implicitWidth: width
    implicitHeight: height

    defaultX: 32
    defaultY: 32

    hasCardBackground: false

    readonly property bool wantsKeyboard: visible && !agenda.picking && (pointer.hovered || agenda.visible)
    HoverHandler { id: pointer }

    CalendarCard {
        id: calendarCard
        visible: !agenda.visible
        listExistingDays: true
        onDayChosen: (day, showList) => agenda.choose(day, showList)
        anchors.fill: parent
    }

    CalendarAgenda {
        id: agenda
        visible: false
        color: calendarCard.cardBg
        border.color: calendarCard.cardBorder
        anchors.fill: parent
    }

    Shortcut {
        sequence: "Escape"
        enabled: agenda.visible && !agenda.picking
        onActivated: agenda.back()
    }
}
