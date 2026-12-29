import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.components
import qs.modules.theme

ActionGrid {
    id: root

    signal itemSelected

    layout: "row"
    buttonSize: 48
    iconSize: 20
    spacing: 8

    Process {
        id: windowsRestart
        command: ["bash", Quickshell.shellDir + "/scripts/restart-windows.sh"]
    }

    Component.onCompleted: {
        root.forceActiveFocus();
    }

    Component {
        id: windowsLogo

        Grid {
            id: windowsMark
            columns: 2
            spacing: 2
            Repeater {
                model: 4
                Rectangle {
                    width: Math.round(root.iconSize * 0.35)
                    height: width
                    color: windowsMark.parent.iconColor
                }
            }
        }
    }

    actions: [
        {
            icon: Icons.shutdown,
            tooltip: "Power Off",
            command: "systemctl poweroff"
        },
        {
            icon: Icons.suspend,
            tooltip: "Suspend",
            command: "systemctl suspend"
        },
        {
            icon: Icons.lock,
            tooltip: "Lock Session",
            command: "loginctl lock-session"
        },
        {
            icon: Icons.hibernate,
            tooltip: "Hibernate",
            command: "systemctl hibernate"
        },
        {
            icon: Icons.logout,
            tooltip: "Exit Hyprland",
            command: "hyprctl dispatch 'hl.dsp.exit()' 2>/dev/null || hyprctl dispatch exit 2>/dev/null"
        },
        {
            icon: Icons.reboot,
            tooltip: "Reboot",
            command: "systemctl reboot"
        },
        {
            iconComponent: windowsLogo,
            tooltip: "Restart to Windows",
            restartWindows: true,
            enabled: !windowsRestart.running
        }
    ]

    onActionTriggered: action => {
        // ActionGrid already runs the standard power commands.
        if (action.restartWindows && !windowsRestart.running)
            windowsRestart.running = true;
        root.itemSelected();
    }
}
