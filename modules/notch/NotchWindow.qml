import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.globals
import qs.modules.bar.workspaces
import qs.modules.theme
import qs.modules.widgets.defaultview
import qs.modules.widgets.dashboard
import qs.modules.widgets.powermenu
import qs.modules.widgets.tools
import qs.modules.services
import qs.modules.components
import qs.config

PanelWindow {
    id: notchPanel

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Keep the fullscreen surface unmapped except while showing a menu or popup.
    readonly property bool unmapForFullscreen: activeWindowFullscreen && !screenNotchOpen
        && !hasActiveNotifications && !(Config.bar?.availableOnFullscreen ?? false)
        && (Config.performance?.unmapOnFullscreen ?? true)
    visible: !unmapForFullscreen

    color: "transparent"

    WlrLayershell.keyboardFocus: screenNotchOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: notchPanel.screenNotchOpen
        onActivated: {
            Visibilities.setActiveModule("");
        }
    }

    // Get this screen's visibility state
    readonly property var screenVisibilities: screen ? Visibilities.getForScreen(screen.name) : null
    readonly property bool isScreenFocused: (screen && Hyprland.focusedMonitor) ? Hyprland.focusedMonitor.name === screen.name : false

    readonly property bool isDashboardOpen: screenVisibilities ? screenVisibilities.dashboard : false
    readonly property bool isPowermenuOpen: screenVisibilities ? screenVisibilities.powermenu : false
    readonly property bool isToolsOpen: screenVisibilities ? screenVisibilities.tools : false

    readonly property bool isPomodoroOpen: screenVisibilities?.pomodoro ?? false
    onIsPomodoroOpenChanged: {
        if (isPomodoroOpen) {
            notchContainer.stackView.push(pomodoroView);
            Qt.callLater(() => notchContainer.forceActiveFocus());
        } else if (notchContainer.stackView.currentItem === pomodoroView) {
            notchContainer.stackView.pop();
        }
    }

    onIsDashboardOpenChanged: {
        if (isDashboardOpen) {
            notchContainer.stackView.push(dashboardView);
            Qt.callLater(() => notchContainer.forceActiveFocus());
        } else {
            if (notchContainer.stackView.depth > 1) {
                notchContainer.stackView.pop();
                notchContainer.isShowingDefault = true;
                notchContainer.isShowingNotifications = false;
            }
        }
    }

    onIsPowermenuOpenChanged: {
        if (isPowermenuOpen) {
            notchContainer.stackView.push(powermenuView);
            Qt.callLater(() => notchContainer.forceActiveFocus());
        } else {
            if (notchContainer.stackView.depth > 1) {
                notchContainer.stackView.pop();
                notchContainer.isShowingDefault = true;
                notchContainer.isShowingNotifications = false;
            }
        }
    }

    onIsToolsOpenChanged: {
        if (isToolsOpen) {
            notchContainer.stackView.push(toolsMenuView);
            Qt.callLater(() => notchContainer.forceActiveFocus());
        } else {
            if (notchContainer.stackView.depth > 1) {
                notchContainer.stackView.pop();
                notchContainer.isShowingDefault = true;
                notchContainer.isShowingNotifications = false;
            }
        }
    }

    // Get the bar position for this screen
    readonly property string barPosition: Config.bar?.position ?? "top"

    // Get the bar panel for this screen to check its state
    readonly property var barPanelRef: screen ? Visibilities.barPanels[screen.name] : null

    // Check if bar is pinned (use centralized state)
    readonly property bool barPinned: GlobalStates.barPinned
    
    // Check if bar is hovering (for synchronized reveal when bar is at top)
    readonly property bool barHoverActive: {
        if (barPosition !== "top")
            return false;
        if (barPanelRef && typeof barPanelRef.hoverActive !== 'undefined') {
            return barPanelRef.hoverActive;
        }
        return false;
    }

    // Fullscreen detection - check if active toplevel is fullscreen on this screen
    readonly property bool activeWindowFullscreen: {
        const toplevel = ToplevelManager.activeToplevel;
        if (!toplevel || !toplevel.activated)
            return false;
        if (screen && toplevel.screens && toplevel.screens.length > 0 && !toplevel.screens.includes(screen))
            return false;

        return toplevel.fullscreen === true;
    }

    // Should auto-hide: when bar is not top, bar is unpinned, or fullscreen
    // Notch hides together with bar, but can be revealed independently by hover
    readonly property bool shouldAutoHide: barPosition !== "top" || !barPinned || (activeWindowFullscreen && !(Config.bar?.availableOnFullscreen ?? false))

    // Check if the bar for this screen is vertical
    readonly property bool isBarVertical: barPosition === "left" || barPosition === "right"

    // Notch state properties
    readonly property bool screenNotchOpen: screenVisibilities ? (screenVisibilities.dashboard || screenVisibilities.powermenu || screenVisibilities.tools
        || screenVisibilities.pomodoro) : false
    readonly property bool hasActiveNotifications: Notifications.popupList.length > 0

    // Hover state with delay to prevent flickering
    property bool hoverActive: false

    // Track if mouse is over any notch-related area
    readonly property bool isMouseOverNotch: notchMouseAreaHover.hovered || notchRegionHover.hovered
        || activities.hovered

    readonly property HyprlandMonitor hyprlandMonitor: Hyprland.monitorFor(notchPanel.screen)
    readonly property int activeWorkspaceId: hyprlandMonitor?.activeWorkspace?.id ?? 1

    // check if the current workspace is empty or only contains floating windows
    readonly property bool isWorkspaceEmptyOrFloating: {
        const windows = HyprlandData.windowList.filter(w => w.workspace.id === activeWorkspaceId);
        return windows.every(w => w.floating === true);
    }

    // reveal logic: show when pinned, open, notification, hover, or empty workspace
    readonly property bool reveal: {
        // If not auto-hiding (pinned and not fullscreen), always show
        if (!shouldAutoHide) return true;
        
        // Show on interaction (hover, open, notifications)
        // This works even in fullscreen, ensuring hover always works
        if (screenNotchOpen || hasActiveNotifications || hoverActive
                || LiveActivities.banner || LiveActivities.downloads > 0 || LiveActivities.codexTasks > 0
                || Pomodoro.active) {
            return true;
        }
        
        // show on empty or floating workspace (or desktop with no active window)
        if (!activeWindowFullscreen && (isWorkspaceEmptyOrFloating || !ToplevelManager.activeToplevel?.activated)) {
            return true;
        }
        
        return false;
    }



    // Timer to delay hiding the notch after mouse leaves
    Timer {
        id: hideDelayTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!notchPanel.isMouseOverNotch) {
                notchPanel.hoverActive = false;
            }
        }
    }

    // Watch for mouse state changes
    onIsMouseOverNotchChanged: {
        if (isMouseOverNotch) {
            // Immediately show when mouse enters any notch area
            hideDelayTimer.stop();
            hoverActive = true;
        } else {
            // Delay hiding when mouse leaves
            hideDelayTimer.restart();
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        windows: {
            let windowList = [notchPanel];
            // Agregar la barra de esta pantalla al focus grab cuando el notch este abierto
            if (barPanelRef && (screenVisibilities.dashboard || screenVisibilities.powermenu || screenVisibilities.tools)) {
                windowList.push(barPanelRef);
            }
            return windowList;
        }
        active: notchPanel.screenNotchOpen

        onCleared: {
            if (active && !Visibilities.contextMenuVisible) {
                Visibilities.setActiveModule("");
            }
        }
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay

    mask: Region {
        item: notchPanel.reveal ? notchRegionContainer : notchHoverRegion
        Region { item: notchPanel.reveal && activities.enabled ? activities.leftSide : null }
        Region { item: notchPanel.reveal && activities.enabled ? activities.rightSide : null }
    }

    property string screenName: ""

    Component.onCompleted: {
        if (screen && screen.name) {
            screenName = screen.name;
            Visibilities.registerNotchPanel(screenName, notchPanel);
            Visibilities.registerNotch(screenName, notchContainer);
        }
    }

    Component.onDestruction: {
        if (screenName !== "") {
            Visibilities.unregisterNotchPanel(screenName);
            Visibilities.unregisterNotch(screenName);
        }
    }

    // Default view component - user@host text
    Component {
        id: defaultViewComponent
        DefaultView {}
    }

    // preloaded views to avoid frame drops and lag on first open
    DashboardView {
        id: dashboardView
        visible: false
    }

    PowerMenuView {
        id: powermenuView
        visible: false
    }

    ToolsMenuView {
        id: toolsMenuView
        visible: false
    }

    PomodoroPanel {
        id: pomodoroView
        visible: false
    }

    // Notification view component
    Component {
        id: notificationViewComponent
        NotchNotificationView {}
    }

    // Hover region for detecting mouse when notch is hidden (doesn't block clicks)
    // Placed outside notchRegionContainer so it can work with mask independently
    Item {
        id: notchHoverRegion

        // Width follows the notch, height is small hover region when hidden
        width: notchRegionContainer.width + 20
        height: notchPanel.reveal ? notchRegionContainer.height : Math.max(Config.notch?.hoverRegionHeight ?? 8, 8)

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top

        Behavior on height {
            enabled: Config.animDuration > 0 && notchPanel.shouldAutoHide
            NumberAnimation {
                duration: Config.animDuration / 4
                easing.type: Easing.OutCubic
            }
        }

        // HoverHandler doesn't block mouse events
        HoverHandler {
            id: notchMouseAreaHover
            enabled: notchPanel.shouldAutoHide
        }
    }

    Item {
        id: notchRegionContainer
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: Math.max(notchAnimationContainer.width, notificationPopupContainer.visible ? notificationPopupContainer.width : 0)
        height: notchAnimationContainer.height + (notificationPopupContainer.visible ? notificationPopupContainer.height + notificationPopupContainer.anchors.topMargin : 0)

        // HoverHandler to detect when mouse is over the revealed notch
        HoverHandler {
            id: notchRegionHover
        }

        // Animation container for reveal/hide
        Item {
            id: notchAnimationContainer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: notchContainer.width
            height: Math.max(notchContainer.height + notchContainer.anchors.topMargin, activities.height + activities.y)

            // Stop child animations after the fade without hiding the hover region.
            opacity: notchPanel.reveal ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                enabled: Config.animDuration > 0 && notchPanel.shouldAutoHide
                NumberAnimation {
                    duration: Config.animDuration / 2
                    easing.type: Easing.OutCubic
                }
            }

            // Slide animation (slide up when hidden)
            transform: Translate {
                y: notchPanel.reveal ? 0 : -(notchContainer.height + 16)
                Behavior on y {
                    enabled: Config.animDuration > 0 && notchPanel.shouldAutoHide
                    NumberAnimation {
                        duration: Config.animDuration / 2
                        easing.type: Easing.OutCubic
                    }
                }
            }

            // Center notch
            Notch {
                id: notchContainer
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top

                anchors.topMargin: (Config.notchTheme === "default" ? 0 : (Config.notchTheme === "island" ? 4 : 0))

                layer.enabled: true
                layer.effect: Shadow {}

                defaultViewComponent: defaultViewComponent
                notificationViewComponent: notificationViewComponent
                visibilities: screenVisibilities

                // Handle global keyboard events
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape && notchPanel.screenNotchOpen) {
                        Visibilities.setActiveModule("");
                        event.accepted = true;
                    }
                }
            }

            NotchActivities {
                id: activities
                anchors.horizontalCenter: parent.horizontalCenter
                width: notchContainer.width
                y: notchContainer.anchors.topMargin + 4
                expanded: notchPanel.screenNotchOpen || notchContainer.stackView.busy
                showTimer: notchRegionHover.hovered && !notchPanel.hasActiveNotifications
            }
        }

        // Popup de notificaciones debajo del notch
        StyledRect {
            id: notificationPopupContainer
            variant: "bg"
            anchors.top: notchAnimationContainer.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 4
            width: Math.round(popupHovered ? 420 + 48 : 320 + 48)
            height: shouldShowNotificationPopup ? ((notificationPopupLoader.item ? notificationPopupLoader.item.implicitHeight : 0) + 32) : 0
            clip: false
            visible: height > 0
            z: 999
            radius: Styling.radius(20)

            // Apply same reveal animation as notch
            opacity: notchPanel.reveal ? 1 : 0
            Behavior on opacity {
                enabled: Config.animDuration > 0 && notchPanel.shouldAutoHide
                NumberAnimation {
                    duration: Config.animDuration / 2
                    easing.type: Easing.OutCubic
                }
            }

            transform: Translate {
                y: notchPanel.reveal ? 0 : -(notchContainer.height + 16)
                Behavior on y {
                    enabled: Config.animDuration > 0 && notchPanel.shouldAutoHide
                    NumberAnimation {
                        duration: Config.animDuration / 2
                        easing.type: Easing.OutCubic
                    }
                }
            }

            layer.enabled: true
            layer.effect: Shadow {}

            property bool popupHovered: false

            readonly property bool shouldShowNotificationPopup: {
                // Mostrar solo si hay notificaciones y el notch esta expandido
                if (!notchPanel.hasActiveNotifications || !notchPanel.screenNotchOpen)
                    return false;

                // NO mostrar si estamos en el launcher (widgets tab con currentTab === 0)
                if (screenVisibilities.dashboard) {
                    // Solo ocultar si estamos en el widgets tab (dashboard tab 0) Y mostrando el launcher (widgetsTab index 0)
                    return !(GlobalStates.dashboardCurrentTab === 0 && GlobalStates.widgetsTabCurrentIndex === 0);
                }

                return true;
            }

            Behavior on width {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.2
                }
            }

            Behavior on height {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutQuart
                }
            }

            HoverHandler {
                id: popupHoverHandler
                enabled: notificationPopupContainer.shouldShowNotificationPopup

                onHoveredChanged: {
                    notificationPopupContainer.popupHovered = hovered;
                }
            }

            Loader {
                id: notificationPopupLoader
                anchors.fill: parent
                anchors.margins: 16
                active: notificationPopupContainer.shouldShowNotificationPopup

                sourceComponent: NotchNotificationView {
                    notchHovered: notificationPopupContainer.popupHovered
                }
            }
        }
    }


}
