pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

BaseWidget {
    id: root

    widgetId: "battery"
    title: "Batteries"
    icon: Icons.batteryFull

    resizable: true
    defaultWidth: 212
    defaultHeight: 212
    minWidth: 130
    minHeight: 110
    width: defaultWidth
    height: defaultHeight

    defaultX: 32
    defaultY: 296

    hasCardBackground: true
    cornerRadius: 20

    readonly property bool wideMode: width > height * 1.65
    readonly property bool isLaptopOnly: Quickshell.screens.length === 1 && (Quickshell.screens[0]?.name ?? "").toLowerCase().startsWith("edp")

    component BatteryRingSlot: Item {
        id: slot

        required property bool available
        required property real percentage
        required property bool isCharging
        required property string glyph
        required property string deviceLabel
        property bool useBatteryGlyph: false

        property bool hovered: slotHover.hovered

        Layout.fillWidth: true
        Layout.fillHeight: true

        HoverHandler {
            id: slotHover
        }

        property real sweepAngle: available ? Math.max(0, Math.min(1, percentage / 100)) * Math.PI * 2 : 0
        readonly property real ringSize: Math.max(24, Math.min(width, height))

        Behavior on sweepAngle {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: 400
                easing.type: Easing.OutCubic
            }
        }

        Canvas {
            id: ringCanvas
            anchors.centerIn: parent
            width: slot.ringSize
            height: slot.ringSize
            antialiasing: true

            onPaint: {
                let ctx = getContext("2d");
                ctx.reset();

                const cx = width / 2;
                const cy = height / 2;
                const lineWidth = Math.max(3, Math.round(width * 0.078));
                const radius = Math.max(8, (width / 2) - lineWidth);
                const startAngle = -Math.PI / 2;

                ctx.lineCap = "round";

                ctx.strokeStyle = Qt.rgba(Colors.outlineVariant.r, Colors.outlineVariant.g, Colors.outlineVariant.b, slot.available ? 0.35 : 0.16);
                ctx.lineWidth = lineWidth;
                ctx.beginPath();
                ctx.arc(cx, cy, radius, 0, Math.PI * 2, false);
                ctx.stroke();

                if (slot.available && slot.sweepAngle > 0.01) {
                    ctx.strokeStyle = Battery.getColorForPercentage(slot.percentage, Colors.red, Colors.yellow, Colors.green);
                    ctx.lineWidth = lineWidth;
                    ctx.beginPath();
                    ctx.arc(cx, cy, radius, startAngle, startAngle + slot.sweepAngle, false);
                    ctx.stroke();
                }
            }

            property var _triggers: [slot.sweepAngle, slot.available, slot.percentage, slot.isCharging, slot.ringSize, Colors.red, Colors.yellow, Colors.green]
            on_TriggersChanged: ringCanvas.requestPaint()
        }

        SvgIcon {
            anchors.centerIn: parent
            visible: !slot.useBatteryGlyph
            source: slot.glyph
            size: Math.max(12, Math.round(slot.ringSize * 0.27))
            color: slot.available ? Colors.overBackground : Colors.outline
            opacity: slot.available ? 1.0 : 0.28
        }

        BatteryGlyph {
            anchors.centerIn: parent
            visible: slot.useBatteryGlyph
            size: root.isLaptopOnly ? Math.max(16, Math.round(slot.ringSize * 0.28)) : Math.max(12, Math.round(slot.ringSize * 0.23))
            percentage: slot.percentage
            isCharging: slot.isCharging
            showPercentage: root.isLaptopOnly
            color: slot.available ? Colors.overBackground : Colors.outline
            fillColor: slot.available ? Colors.overBackground : Colors.outline
            chargingColor: slot.available ? Colors.overBackground : Colors.outline
            opacity: slot.available ? 1.0 : 0.28
        }

        StyledToolTip {
            show: slot.hovered
            tooltipText: slot.available
                ? (slot.deviceLabel + ": " + Math.round(slot.percentage) + "%" + (slot.isCharging ? " (Charging)" : ""))
                : (slot.deviceLabel + ": Not connected")
        }
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: Math.max(12, Math.round(Math.min(root.width, root.height) * 0.085))
        columns: root.wideMode ? 4 : 2
        rows: root.wideMode ? 1 : 2
        rowSpacing: Math.max(8, Math.round(Math.min(root.width, root.height) * 0.06))
        columnSpacing: Math.max(8, Math.round(Math.min(root.width, root.height) * 0.06))

        BatteryRingSlot {
            available: Battery.available
            percentage: Battery.percentage
            isCharging: Battery.isCharging || Battery.isPluggedIn
            glyph: Qt.resolvedUrl("../../assets/icons/streamline/lightning.svg")
            useBatteryGlyph: true
            deviceLabel: "Laptop"
        }

        BatteryRingSlot {
            available: Battery.mouseAvailable
            percentage: Battery.mousePercentage
            isCharging: Battery.mouseCharging
            glyph: Qt.resolvedUrl("../../assets/icons/streamline/mouse.svg")
            deviceLabel: Battery.mouseModel
        }

        BatteryRingSlot {
            available: Battery.keyboardAvailable
            percentage: Battery.keyboardPercentage
            isCharging: Battery.keyboardCharging
            glyph: Qt.resolvedUrl("../../assets/icons/streamline/keyboard.svg")
            deviceLabel: Battery.keyboardModel
        }

        BatteryRingSlot {
            available: Battery.headphonesAvailable
            percentage: Battery.headphonesPercentage
            isCharging: Battery.headphonesCharging
            glyph: Qt.resolvedUrl("../../assets/icons/streamline/earpods.svg")
            deviceLabel: Battery.headphonesModel
        }
    }
}
