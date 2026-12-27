pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.modules.globals
import qs.modules.notch
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.defaultview
import qs.config

Item {
    id: root

    implicitHeight: 282
    readonly property color tile: Qt.tint(Colors.background, Qt.rgba(1, 1, 1, 0.075))
    readonly property date now: clock.date
    property int monthShift: 0
    readonly property date month: new Date(now.getFullYear(), now.getMonth() + monthShift, 1)
    readonly property string consumer: "notch-" + (Screen.name || "default")

    Component.onCompleted: CalendarService.loadMonth(month)
    onMonthChanged: CalendarService.loadMonth(month)

    SystemClock { id: clock; precision: SystemClock.Minutes }
    onVisibleChanged: {
        SystemResources.setConsumerActive(consumer, visible);
        if (!visible) monthShift = 0;
    }
    Component.onDestruction: SystemResources.setConsumerActive(consumer, false)

    component Caption: Text {
        font.family: Config.theme.font
        font.pixelSize: Styling.fontSize(-2)
        font.weight: Font.Medium
        color: Colors.overBackground
    }
    component Stat: Row {
        required property string icon
        required property string value
        spacing: 5
        Caption {
            text: parent.icon
            font.family: Icons.font
            font.pixelSize: 15
            color: Colors.primary
            anchors.verticalCenter: parent.verticalCenter
        }
        Caption { text: parent.value; anchors.verticalCenter: parent.verticalCenter }
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 6
        spacing: 15
        height: 32
        Caption {
            text: player.hasValidPlayer ? Qt.formatDateTime(root.now, "hh:mm  ·  ddd, d MMM")
                                       : Qt.formatDate(root.now, "dddd, d MMMM")
            font.pixelSize: Styling.fontSize(1)
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        Stat {
            visible: SystemResources.cpuTemp > 0
            icon: Icons.temperature
            value: SystemResources.cpuTemp + "°C"
        }
        Stat {
            visible: SystemResources.ramTotal > 0
            icon: Icons.ram
            value: Math.round(SystemResources.ramUsage) + "%"
        }
        Stat {
            visible: Battery.available
            icon: Battery.isPluggedIn ? Icons.batteryCharging : Icons.batteryHigh
            value: Math.round(Battery.percentage) + "%"
        }
        NotchAction {
            glyph: Icons.gear
            hint: "Settings"
            implicitWidth: 32
            implicitHeight: 32
            onClicked: {
                Visibilities.setActiveModule("");
                GlobalStates.settingsVisible = true;
            }
        }
    }

    Item {
        anchors.left: parent.left
        anchors.right: calendar.left
        anchors.rightMargin: 10
        y: calendar.y
        height: calendar.height
        NotchMediaView {
            id: player
            dashboardMode: true
            expandedState: true
            visible: hasValidPlayer
            anchors.fill: parent
        }
        Rectangle {
            anchors.fill: parent
            visible: !player.hasValidPlayer
            radius: Styling.radius(4)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.tint("#101016", Qt.rgba(Colors.primary.r, Colors.primary.g, Colors.primary.b, 0.29)) }
                GradientStop { position: 1; color: "#181821" }
            }
            // Static record grooves leave the clock legible without an animated wallpaper.
            ClippingRectangle {
                anchors.fill: parent
                radius: parent.radius
                color: "transparent"
                Repeater {
                    model: 7
                    Rectangle {
                        required property int index
                        width: 42 + 23 * index
                        height: width
                        radius: width / 2
                        x: parent.width * 0.81 - radius
                        y: 64 - radius
                        color: index === 0 ? Colors.primaryFixed : "transparent"
                        border.width: 1
                        border.color: "#22ffffff"
                    }
                }
            }
            Caption {
                x: 22
                y: 24
                color: "white"
                font.pixelSize: 62
                font.weight: Font.Medium
                font.letterSpacing: -2
                text: Qt.formatTime(root.now, "hh:mm")
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 14
                height: 46
                radius: 23
                color: "#8009090e"
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 8
                    NotchAction {
                        ink: "white"
                        glyph: Audio.muted ? Icons.speakerSlash : Audio.isHeadphones ? Icons.headphones : Icons.speakerHigh
                        hint: Audio.muted ? "Unmute" : "Mute"
                        onClicked: Audio.toggleMute()
                    }
                    Slider {
                        id: volume
                        Accessible.name: "Volume"
                        Layout.fillWidth: true
                        value: Audio.volume
                        onMoved: Audio.setVolume(value)
                        background: Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: volume.availableWidth
                            x: volume.leftPadding
                            height: 5
                            radius: 3
                            color: "#35ffffff"
                            Rectangle {
                                width: parent.width * volume.visualPosition
                                height: parent.height
                                radius: parent.radius
                                color: Colors.primaryFixed
                            }
                        }
                        handle: Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: volume.leftPadding + volume.visualPosition * (volume.availableWidth - width)
                            width: 12; height: 12; radius: 6
                            color: "white"
                        }
                    }
                    Caption {
                        Layout.rightMargin: 10
                        color: "white"
                        text: Math.round(Audio.volume * 100) + "%"
                    }
                }
            }
        }
    }

    Rectangle {
        id: calendar
        anchors.right: parent.right
        y: 42
        width: 222
        height: 188
        radius: Styling.radius(4)
        color: root.tile
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 2
            RowLayout {
                spacing: 2
                NotchAction {
                    Layout.fillWidth: true
                    implicitHeight: 26
                    glyph: Icons.clock
                    text: Qt.formatDate(root.month, "MMMM yyyy")
                    hint: "Today"
                    onClicked: root.monthShift = 0
                }
                NotchAction {
                    implicitWidth: 26; implicitHeight: 26
                    glyph: Icons.caretLeft
                    iconSize: 12
                    hint: "Previous month"
                    onClicked: root.monthShift--
                }
                NotchAction {
                    implicitWidth: 26; implicitHeight: 26
                    glyph: Icons.caretRight
                    iconSize: 12
                    hint: "Next month"
                    onClicked: root.monthShift++
                }
            }
            DayOfWeekRow {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                locale: days.locale
                delegate: Caption {
                    required property var model
                    horizontalAlignment: Text.AlignHCenter
                    text: model.narrowName
                    opacity: 0.52
                    font.pixelSize: Styling.fontSize(-3)
                }
            }
            MonthGrid {
                id: days
                Layout.fillWidth: true
                Layout.fillHeight: true
                onClicked: date => {
                    Visibilities.setActiveModule("");
                    CalendarService.openDay(date);
                }
                month: root.month.getMonth()
                year: root.month.getFullYear()
                spacing: 0
                padding: 0
                delegate: Item {
                    required property var model
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: 3
                        height: 3
                        radius: 2
                        z: 1
                        color: parent.today ? Colors.overPrimary : Colors.primary
                        visible: CalendarService.items(CalendarService.key(parent.model.date)).length > 0
                    }
                    readonly property bool today: model.day === root.now.getDate()
                        && model.month === root.now.getMonth() && model.year === root.now.getFullYear()
                    Rectangle {
                        anchors.centerIn: parent
                        width: 20; height: 20; radius: 10
                        visible: parent.today
                        color: Colors.primary
                    }
                    Caption {
                        anchors.centerIn: parent
                        text: parent.model.day
                        color: parent.today ? Colors.overPrimary : Colors.overBackground
                        opacity: parent.model.month === days.month ? 1 : 0.26
                        font.weight: parent.today ? Font.Bold : Font.Medium
                    }
                }
            }
        }
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: 6
        component Toggle: NotchAction {
            Layout.fillWidth: true
            implicitHeight: 40
            fill: root.tile
            Accessible.checkable: true
            Accessible.checked: active
        }
        Toggle {
            glyph: active ? Icons.wifiHigh : Icons.wifiOff
            text: "Wi-Fi"
            active: NetworkService.wifiEnabled
            onClicked: NetworkService.toggleWifi()
        }
        Toggle {
            glyph: Icons.bluetooth
            text: "Bluetooth"
            active: BluetoothService.enabled
            onClicked: BluetoothService.toggle()
        }
        Toggle {
            glyph: active ? Icons.bellSlash : Icons.bell
            text: "DND"
            active: Notifications.silent
            onClicked: Notifications.silent = !Notifications.silent
        }
        Toggle {
            glyph: Icons.nightLight
            text: "Night light"
            active: NightLightService.active
            onClicked: NightLightService.toggle()
        }
        Toggle {
            glyph: Icons.caffeine
            text: "Caffeine"
            active: CaffeineService.inhibit
            onClicked: CaffeineService.toggleInhibit()
        }
    }
}
