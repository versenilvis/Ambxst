import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.bar.workspaces
import qs.modules.theme
import qs.modules.bar.clock
import qs.modules.bar.systray
import qs.modules.widgets.overview
import qs.modules.widgets.dashboard
import qs.modules.widgets.powermenu
import qs.modules.corners
import qs.modules.components
import qs.modules.services
import qs.modules.globals
import qs.modules.bar
import qs.config
import "." as Bar

PanelWindow {
    id: panel

    property string barPosition: ["top", "bottom", "left", "right"].includes(Config.bar.position) ? Config.bar.position : "top"
    property string orientation: barPosition === "left" || barPosition === "right" ? "vertical" : "horizontal"
    readonly property int barMargin: 4
    readonly property int pillSize: 36
    readonly property int barTotalSize: pillSize + barMargin * 2

    // Auto-hide properties
    property bool pinned: GlobalStates.barPinned

    // Fullscreen detection - check if active toplevel is fullscreen on this screen
    readonly property bool activeWindowFullscreen: {
        const toplevel = ToplevelManager.activeToplevel;
        if (!toplevel || !toplevel.activated)
            return false;
        if (screen && toplevel.screens && toplevel.screens.length > 0 && !toplevel.screens.includes(screen))
            return false;

        return toplevel.fullscreen === true;
    }

    // Whether auto-hide should be active
    // When pinned, only auto-hide if fullscreen AND not available on fullscreen
    // When unpinned, always auto-hide
    readonly property bool shouldAutoHide: !pinned || (activeWindowFullscreen && !(Config.bar?.availableOnFullscreen ?? false))

    // Hover state with delay to prevent flickering
    property bool hoverActive: false

    // Track if mouse is over bar area
    readonly property bool isMouseOverBar: barMouseArea.containsMouse

    readonly property HyprlandMonitor hyprlandMonitor: Hyprland.monitorFor(panel.screen)
    readonly property int activeWorkspaceId: hyprlandMonitor?.activeWorkspace?.id ?? 1

    // check if the current workspace is empty or only contains floating windows
    readonly property bool isWorkspaceEmptyOrFloating: {
        const windows = HyprlandData.windowList.filter(w => w.workspace.id === activeWorkspaceId);
        return windows.every(w => w.floating === true);
    }

    // reveal logic: show when pinned, hover, or empty/floating workspace
    readonly property bool reveal: {
        if (activeWindowFullscreen) {
            return (Config.bar?.availableOnFullscreen ?? false) && (Config.bar?.hoverToReveal && hoverActive);
        }

        return panel.pinned 
            || (Config.bar?.hoverToReveal && hoverActive)
            || isWorkspaceEmptyOrFloating;
    }

    // Timer to delay hiding the bar after mouse leaves
    Timer {
        id: hideDelayTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!panel.isMouseOverBar) {
                panel.hoverActive = false;
            }
        }
    }

    // Watch for mouse state changes
    onIsMouseOverBarChanged: {
        // Only process hover if hoverToReveal is enabled
        if (!(Config.bar?.hoverToReveal ?? true))
            return;

        if (isMouseOverBar) {
            hideDelayTimer.stop();
            hoverActive = true;
        } else {
            hideDelayTimer.restart();
        }
    }

    // Integrated dock configuration
    readonly property bool integratedDockEnabled: (Config.dock?.enabled ?? false) && (Config.dock?.theme ?? "default") === "integrated"
    // Map dock position for integrated based on orientation
    readonly property string integratedDockPosition: {
        const pos = Config.dock?.position ?? "center";

        if (panel.orientation === "horizontal") {
            if (pos === "left" || pos === "start")
                return "start";
            if (pos === "right" || pos === "end")
                return "end";
            return "center";
        }

        // Vertical always falls back to center (or default logic) for now
        // to match the reverted behavior where it ignores start/end.
        return "center";
    }

    anchors {
        top: barPosition !== "bottom"
        bottom: barPosition !== "top"
        left: barPosition !== "right"
        right: barPosition !== "left"
    }

    // Unmap the layer surface on fullscreen instead of only sliding it away, so
    // nothing sits above the fullscreen window and the compositor can direct-scanout it.
    readonly property bool unmapForFullscreen: activeWindowFullscreen && !(Config.bar?.availableOnFullscreen ?? false) && (Config.performance?.unmapOnFullscreen ?? true)
    visible: !unmapForFullscreen

    color: "transparent"

    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.layer: WlrLayer.Overlay


    // reserve space only when revealed and pinned (not in auto-hide mode or fullscreen)
    exclusiveZone: (reveal && pinned && !activeWindowFullscreen) ? panel.barTotalSize : 0
    exclusionMode: ExclusionMode.Ignore

    // Altura implicita incluye espacio extra para animaciones / futuros elementos.
    implicitHeight: orientation === "horizontal" ? 200 : Screen.height

    // La mascara siempre apunta al MouseArea (igual que el Dock)
    mask: Region {
        item: barMouseArea
    }

    property string screenName: ""

    Component.onCompleted: {
        if (screen && screen.name) {
            screenName = screen.name;
            Visibilities.registerBar(screenName, bar);
            Visibilities.registerBarPanel(screenName, panel);
        }
    }

    Component.onDestruction: {
        if (screenName !== "") {
            Visibilities.unregisterBar(screenName);
            Visibilities.unregisterBarPanel(screenName);
        }
    }

    // MouseArea for hover detection - contains bar content (like Dock)
    MouseArea {
        id: barMouseArea
        hoverEnabled: true

        // Position and size based on bar position
        states: [
            State {
                name: "top"
                when: panel.barPosition === "top"
                PropertyChanges {
                    target: barMouseArea
                    x: 0
                    y: 0
                    width: panel.width
                    height: panel.reveal ? bar.height : Math.max(Config.bar?.hoverRegionHeight ?? 8, 4)
                }
            },
            State {
                name: "bottom"
                when: panel.barPosition === "bottom"
                PropertyChanges {
                    target: barMouseArea
                    x: 0
                    y: panel.height - (panel.reveal ? bar.height : Math.max(Config.bar?.hoverRegionHeight ?? 8, 4))
                    width: panel.width
                    height: panel.reveal ? bar.height : Math.max(Config.bar?.hoverRegionHeight ?? 8, 4)
                }
            },
            State {
                name: "left"
                when: panel.barPosition === "left"
                PropertyChanges {
                    target: barMouseArea
                    x: 0
                    y: 0
                    width: panel.reveal ? bar.width : Math.max(Config.bar?.hoverRegionHeight ?? 8, 4)
                    height: panel.height
                }
            },
            State {
                name: "right"
                when: panel.barPosition === "right"
                PropertyChanges {
                    target: barMouseArea
                    x: panel.width - (panel.reveal ? bar.width : Math.max(Config.bar?.hoverRegionHeight ?? 8, 4))
                    y: 0
                    width: panel.reveal ? bar.width : Math.max(Config.bar?.hoverRegionHeight ?? 8, 4)
                    height: panel.height
                }
            }
        ]

        Behavior on width {
            enabled: Config.animDuration > 0 && panel.shouldAutoHide && panel.orientation === "vertical"
            NumberAnimation {
                duration: Config.animDuration / 4
                easing.type: Easing.OutCubic
            }
        }
        Behavior on height {
            enabled: Config.animDuration > 0 && panel.shouldAutoHide && panel.orientation === "horizontal"
            NumberAnimation {
                duration: Config.animDuration / 4
                easing.type: Easing.OutCubic
            }
        }
        Behavior on y {
            enabled: Config.animDuration > 0 && panel.shouldAutoHide && panel.barPosition === "bottom"
            NumberAnimation {
                duration: Config.animDuration / 4
                easing.type: Easing.OutCubic
            }
        }
        Behavior on x {
            enabled: Config.animDuration > 0 && panel.shouldAutoHide && panel.barPosition === "right"
            NumberAnimation {
                duration: Config.animDuration / 4
                easing.type: Easing.OutCubic
            }
        }

        // Bar content inside MouseArea (clicks pass through to children)
        Item {
            id: bar

            layer.enabled: true
            layer.effect: Shadow {}

            // Opacity animation
            opacity: panel.reveal ? 1 : 0
            Behavior on opacity {
                enabled: Config.animDuration > 0 && panel.shouldAutoHide
                NumberAnimation {
                    duration: Config.animDuration / 2
                    easing.type: Easing.OutCubic
                }
            }

            // Slide animation
            transform: Translate {
                x: {
                    if (!panel.shouldAutoHide)
                        return 0;
                    if (panel.barPosition === "left")
                        return panel.reveal ? 0 : -bar.width;
                    if (panel.barPosition === "right")
                        return panel.reveal ? 0 : bar.width;
                    return 0;
                }
                y: {
                    if (!panel.shouldAutoHide)
                        return 0;
                    if (panel.barPosition === "top")
                        return panel.reveal ? 0 : -bar.height;
                    if (panel.barPosition === "bottom")
                        return panel.reveal ? 0 : bar.height;
                    return 0;
                }
                Behavior on x {
                    enabled: Config.animDuration > 0 && panel.shouldAutoHide
                    NumberAnimation {
                        duration: Config.animDuration / 2
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    enabled: Config.animDuration > 0 && panel.shouldAutoHide
                    NumberAnimation {
                        duration: Config.animDuration / 2
                        easing.type: Easing.OutCubic
                    }
                }
            }

            states: [
                State {
                    name: "top"
                    when: panel.barPosition === "top"
                    AnchorChanges {
                        target: bar
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: undefined
                    }
                    PropertyChanges {
                        target: bar
                        width: undefined
                        height: panel.barTotalSize
                    }
                },
                State {
                    name: "bottom"
                    when: panel.barPosition === "bottom"
                    AnchorChanges {
                        target: bar
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: undefined
                        anchors.bottom: parent.bottom
                    }
                    PropertyChanges {
                        target: bar
                        width: undefined
                        height: panel.barTotalSize
                    }
                },
                State {
                    name: "left"
                    when: panel.barPosition === "left"
                    AnchorChanges {
                        target: bar
                        anchors.left: parent.left
                        anchors.right: undefined
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                    }
                    PropertyChanges {
                        target: bar
                        width: panel.barTotalSize
                        height: undefined
                    }
                },
                State {
                    name: "right"
                    when: panel.barPosition === "right"
                    AnchorChanges {
                        target: bar
                        anchors.left: undefined
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                    }
                    PropertyChanges {
                        target: bar
                        width: panel.barTotalSize
                        height: undefined
                    }
                }
            ]

            BarBg {
                id: barBg
                anchors.fill: parent
                position: panel.barPosition
            }

            RowLayout {
                id: horizontalLayout
                visible: panel.orientation === "horizontal"
                anchors.fill: parent
                anchors.margins: panel.barMargin
                spacing: 4

                // Obtener referencia al notch de esta pantalla
                readonly property var notchContainer: panel.screen ? Visibilities.getNotchForScreen(panel.screen.name) : null

                LauncherButton {
                    id: launcherButton
                }

                Workspaces {
                    orientation: panel.orientation
                    bar: QtObject {
                        property var screen: panel.screen
                    }
                }

                LayoutSelectorButton {
                    id: layoutSelectorButton
                    bar: panel
                    layerEnabled: Config.showBackground
                }

                // Pin button (horizontal)
                Loader {
                    active: Config.bar?.showPinButton ?? true
                    visible: active
                    Layout.alignment: Qt.AlignVCenter

                    sourceComponent: Button {
                        id: pinButton
                        implicitWidth: 36
                        implicitHeight: 36

                        background: StyledRect {
                            id: pinButtonBg
                            variant: panel.pinned ? "primary" : "bg"
                            enableShadow: Config.showBackground
                            Rectangle {
                                anchors.fill: parent
                                color: Styling.srItem("overprimary")
                                opacity: panel.pinned ? 0 : (pinButton.pressed ? 0.5 : (pinButton.hovered ? 0.25 : 0))
                                radius: parent.radius ?? 0

                                Behavior on opacity {
                                    enabled: (Config.animDuration ?? 0) > 0
                                    NumberAnimation {
                                        duration: (Config.animDuration ?? 0) / 2
                                    }
                                }
                            }
                        }

                        contentItem: Text {
                            text: Icons.pin
                            font.family: Icons.font
                            font.pixelSize: 18
                            color: panel.pinned ? pinButtonBg.item : (pinButton.pressed ? Colors.background : (Styling.srItem("overprimary") || Colors.foreground))
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter

                            rotation: panel.pinned ? 0 : 45
                            Behavior on rotation {
                                enabled: Config.animDuration > 0
                                NumberAnimation {
                                    duration: Config.animDuration / 2
                                }
                            }

                            Behavior on color {
                                enabled: Config.animDuration > 0
                                ColorAnimation {
                                    duration: Config.animDuration / 2
                                }
                            }
                        }

                        onClicked: GlobalStates.barPinned = !GlobalStates.barPinned

                        StyledToolTip {
                            show: pinButton.hovered
                            tooltipText: panel.pinned ? "Unpin bar" : "Pin bar"
                        }
                    }
                }

                WifiIndicator {
                    bar: panel
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: 8
                    visible: panel.orientation === "horizontal"
                }


                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: panel.orientation === "horizontal" && integratedDockEnabled

                    Bar.IntegratedDock {
                        bar: panel
                        orientation: panel.orientation
                        anchors.verticalCenter: parent.verticalCenter

                        // Calculate target position based on config
                        property real targetX: {
                            if (integratedDockPosition === "start")
                                return 0;
                            if (integratedDockPosition === "end")
                                return parent.width - width;

                            // Center logic (reactive using parent.x + margin offset)
                            // RowLayout has anchors.margins: 4, so offset is 4
                            return (bar.width - width) / 2 - (parent.x + 4);
                        }

                        // Clamp the x position so it never leaves the container (preventing overlap)
                        x: Math.max(0, Math.min(parent.width - width, targetX))

                        width: Math.min(implicitWidth, parent.width)
                        height: implicitHeight
                    }
                }

                Item {
                    Layout.fillWidth: true
                    visible: !(panel.orientation === "horizontal" && integratedDockEnabled)
                }

                ToolsButton {
                    id: toolsButton
                }

                SysTray {
                    bar: panel
                    layer.enabled: Config.showBackground
                }

                ControlsButton {
                    id: controlsButton
                    bar: panel
                    layerEnabled: Config.showBackground
                }

                Bar.PeripheralBatteryIndicator {
                    id: keyboardBatteryIndicator
                    bar: panel
                    deviceKind: "keyboard"
                    layerEnabled: Config.showBackground
                }

                Bar.PeripheralBatteryIndicator {
                    id: mouseBatteryIndicator
                    bar: panel
                    deviceKind: "mouse"
                    layerEnabled: Config.showBackground
                }

                Bar.BatteryIndicator {
                    id: batteryIndicator
                    bar: panel
                    layerEnabled: Config.showBackground
                }

                Clock {
                    id: clockComponent
                    bar: panel
                    layerEnabled: Config.showBackground
                }

                Bar.NotifButton {
                    id: notifButton
                    bar: panel
                    layerEnabled: Config.showBackground
                }


                // PowerButton {
                //     id: powerButton
                // }
            }

            ColumnLayout {
                id: verticalLayout
                visible: panel.orientation === "vertical"
                anchors.fill: parent
                anchors.margins: panel.barMargin
                spacing: 4

                LauncherButton {
                    id: launcherButtonVert
                    Layout.preferredHeight: 36
                }

                SysTray {
                    bar: panel
                    layer.enabled: Config.showBackground
                }

                ToolsButton {
                    id: toolsButtonVert
                }

                // Center Group Container
                Item {
                    Layout.fillHeight: true
                    Layout.fillWidth: true

                    ColumnLayout {
                        anchors.horizontalCenter: parent.horizontalCenter

                        // Calculate target position to be absolutely centered in the bar (vertically)
                        property real targetY: {
                            if (!parent || !bar)
                                return 0;
                            var parentPos = parent.mapToItem(bar, 0, 0);
                            return (bar.height - height) / 2 - parentPos.y;
                        }

                        // Clamp y position
                        y: Math.max(0, Math.min(parent.height - height, targetY))

                        height: Math.min(parent.height, implicitHeight)
                        width: parent.width
                        spacing: 4

                        LayoutSelectorButton {
                            id: layoutSelectorButtonVert
                            bar: panel
                            layerEnabled: Config.showBackground
                            Layout.alignment: Qt.AlignHCenter
                        }

                        Workspaces {
                            id: workspacesVert
                            orientation: panel.orientation
                            bar: QtObject {
                                property var screen: panel.screen
                            }
                            Layout.alignment: Qt.AlignHCenter
                        }

                        // Pin button (vertical)
                        Loader {
                            active: Config.bar?.showPinButton ?? true
                            visible: active
                            Layout.alignment: Qt.AlignHCenter

                            sourceComponent: Button {
                                id: pinButtonV
                                implicitWidth: 36
                                implicitHeight: 36

                                background: StyledRect {
                                    id: pinButtonVBg
                                    variant: panel.pinned ? "primary" : "bg"
                                    enableShadow: Config.showBackground
                                    Rectangle {
                                        anchors.fill: parent
                                        color: Styling.srItem("overprimary")
                                        opacity: panel.pinned ? 0 : (pinButtonV.pressed ? 0.5 : (pinButtonV.hovered ? 0.25 : 0))
                                        radius: parent.radius ?? 0

                                        Behavior on opacity {
                                            enabled: (Config.animDuration ?? 0) > 0
                                            NumberAnimation {
                                                duration: (Config.animDuration ?? 0) / 2
                                            }
                                        }
                                    }
                                }

                                contentItem: Text {
                                    text: Icons.pin
                                    font.family: Icons.font
                                    font.pixelSize: 18
                                    color: panel.pinned ? pinButtonVBg.item : (pinButtonV.pressed ? Colors.background : (Styling.srItem("overprimary") || Colors.foreground))
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter

                                    rotation: panel.pinned ? 0 : 45
                                    Behavior on rotation {
                                        enabled: Config.animDuration > 0
                                        NumberAnimation {
                                            duration: Config.animDuration / 2
                                        }
                                    }

                                    Behavior on color {
                                        enabled: Config.animDuration > 0
                                        ColorAnimation {
                                            duration: Config.animDuration / 2
                                        }
                                    }
                                }

                                onClicked: GlobalStates.barPinned = !GlobalStates.barPinned

                                StyledToolTip {
                                    show: pinButtonV.hovered
                                    tooltipText: panel.pinned ? "Unpin bar" : "Pin bar"
                                }
                            }
                        }

                        WifiIndicator {
                            bar: panel
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 8
                            visible: panel.orientation === "vertical"
                        }


                        Bar.IntegratedDock {
                            bar: panel
                            orientation: panel.orientation
                            visible: integratedDockEnabled
                            Layout.fillHeight: true
                            Layout.fillWidth: true
                        }
                    }
                }

                ControlsButton {
                    id: controlsButtonVert
                    bar: panel
                    layerEnabled: Config.showBackground
                }

                Bar.PeripheralBatteryIndicator {
                    id: keyboardBatteryIndicatorVert
                    bar: panel
                    deviceKind: "keyboard"
                    layerEnabled: Config.showBackground
                }

                Bar.PeripheralBatteryIndicator {
                    id: mouseBatteryIndicatorVert
                    bar: panel
                    deviceKind: "mouse"
                    layerEnabled: Config.showBackground
                }

                Bar.BatteryIndicator {
                    id: batteryIndicatorVert
                    bar: panel
                    layerEnabled: Config.showBackground
                }

                Clock {
                    id: clockComponentVert
                    bar: panel
                    vertical: true
                    layerEnabled: Config.showBackground
                }

                Bar.NotifButton {
                    id: notifButtonVert
                    bar: panel
                    isVerticalLayout: true
                    layerEnabled: Config.showBackground
                }


                // PowerButton {
                //     id: powerButtonVert
                //     Layout.preferredHeight: 36
                // }
            }
        }
    }
}
