pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.design as UI
import qs.modules.services
import qs.modules.theme
import qs.modules.widgets.dashboard.widgets

RowLayout {
    spacing: 4

    ControlButton {
        Layout.preferredWidth: UI.Design.controlHeight - 4
        Layout.preferredHeight: UI.Design.controlHeight - 4
        iconName: {
            if (!NetworkService.wifiEnabled)
                return Icons.wifiOff;
            const strength = NetworkService.networkStrength;
            if (strength === 0)
                return Icons.wifiHigh;
            if (strength < 25)
                return Icons.wifiNone;
            if (strength < 50)
                return Icons.wifiLow;
            if (strength < 75)
                return Icons.wifiMedium;
            return Icons.wifiHigh;
        }
        isActive: NetworkService.wifiEnabled
        tooltipText: NetworkService.wifiEnabled ? "Wi-Fi: On" : "Wi-Fi: Off"
        onClicked: NetworkService.toggleWifi()
    }

    ControlButton {
        Layout.preferredWidth: UI.Design.controlHeight - 4
        Layout.preferredHeight: UI.Design.controlHeight - 4
        iconName: {
            if (!BluetoothService.enabled)
                return Icons.bluetoothOff;
            if (BluetoothService.connected)
                return Icons.bluetoothConnected;
            return Icons.bluetooth;
        }
        isActive: BluetoothService.enabled
        tooltipText: {
            if (!BluetoothService.enabled)
                return "Bluetooth: Off";
            if (BluetoothService.connected)
                return "Bluetooth: Connected";
            return "Bluetooth: On";
        }
        onClicked: BluetoothService.toggle()
    }

    ControlButton {
        Layout.preferredWidth: UI.Design.controlHeight - 4
        Layout.preferredHeight: UI.Design.controlHeight - 4
        iconName: Icons.nightLight
        isActive: NightLightService.active
        tooltipText: NightLightService.active ? "Night Light: On" : "Night Light: Off"
        onClicked: NightLightService.toggle()
    }

    ControlButton {
        Layout.preferredWidth: UI.Design.controlHeight - 4
        Layout.preferredHeight: UI.Design.controlHeight - 4
        iconName: Icons.caffeine
        isActive: CaffeineService.inhibit
        tooltipText: CaffeineService.inhibit ? "Caffeine: On" : "Caffeine: Off"
        onClicked: CaffeineService.toggleInhibit()
    }

    ControlButton {
        Layout.preferredWidth: UI.Design.controlHeight - 4
        Layout.preferredHeight: UI.Design.controlHeight - 4
        iconName: Icons.gameMode
        isActive: GameModeService.toggled
        tooltipText: GameModeService.toggled ? "Game Mode: On" : "Game Mode: Off"
        onClicked: GameModeService.toggle()
    }

    ControlButton {
        Layout.preferredWidth: UI.Design.controlHeight - 4
        Layout.preferredHeight: UI.Design.controlHeight - 4
        iconName: {
            if (Audio.muted)
                return Icons.speakerSlash;
            const vol = Audio.volume;
            if (vol < 0.01)
                return Icons.speakerX;
            if (vol < 0.19)
                return Icons.speakerNone;
            if (vol < 0.49)
                return Icons.speakerLow;
            return Icons.speakerHigh;
        }
        isActive: !Audio.muted
        tooltipText: Audio.muted ? "Audio: Muted" : ("Audio: " + Math.round(Audio.volume * 100) + "%")
        onClicked: Audio.toggleMute()
    }
}
