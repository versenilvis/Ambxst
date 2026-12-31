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

    anchors.top: true

    // Fit the shelf and compact view in one surface. Resizing a full-screen
    // buffer on Escape can briefly stretch the previous frame across the bar.
    // Keep the Wayland surface stable across hover. A resize can send a pointer
    // leave, which collapses the player and triggers another enter at the same spot.
    readonly property size mediaSize: notchContainer.stackView.currentItem?.mediaPreviewSize ?? Qt.size(0, 0)
    readonly property real sideSpace: activities.enabled
        ? 2 * Math.max(activities.leftSide.width, activities.rightSide.width) : 0
    readonly property int compactWidth: Math.max(560,
        Math.ceil((mediaSize.width + notchContainer.totalCornerWidth + sideSpace + 64) / 32) * 32)
    readonly property int compactHeight: Math.max(288, Math.ceil(mediaSize.height + notchContainer.anchors.topMargin + 32))
    readonly property int previewWidth: 896
    readonly property int previewHeight: 320
    readonly property real contentWidth: notchRegionContainer.width + sideSpace
    readonly property real contentHeight: notchRegionContainer.height + 32
    readonly property bool largePanel: isDashboardOpen || isPowermenuOpen || isToolsOpen
    readonly property bool compact: contentWidth <= compactWidth - 64 && contentHeight <= compactHeight
    Timer {
        id: collapse
        property size surfaceSize
        interval: Config.animDuration
    }
    implicitWidth: collapse.running ? collapse.surfaceSize.width : largePanel || contentWidth > previewWidth - 64
        ? Screen.width : Math.min(Screen.width, compact ? compactWidth : previewWidth)
    implicitHeight: collapse.running ? collapse.surfaceSize.height : largePanel || contentHeight > previewHeight
        ? Screen.height : Math.min(Screen.height, compact ? compactHeight : previewHeight)

    readonly property bool unmapForFullscreen: activeWindowFullscreen && !screenNotchOpen && !hasAlert
        && !(Config.bar?.availableOnFullscreen ?? false)
        && (Config.performance?.unmapOnFullscreen ?? true)
    visible: !unmapForFullscreen

    color: "transparent"

    WlrLayershell.keyboardFocus: screenNotchOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: notchPanel.screenNotchOpen
        autoRepeat: false
        onActivated: notchPanel.dismissWithEscape()
    }

    function beginCollapse() {
        if (Config.animDuration > 0) {
            collapse.surfaceSize = Qt.size(width, height);
            collapse.restart();
        }
        notchContainer.hoverBlocked = notchContainer.isHovered;
    }

    function dismissWithEscape() {
        if (!screenNotchOpen) return;
        beginCollapse();
        Visibilities.setActiveModule("");
        notchContainer.dismissPanel();
    }

    // Get this screen's visibility state
    readonly property var screenVisibilities: screen ? Visibilities.getForScreen(screen.name) : null
    readonly property bool isScreenFocused: (screen && Hyprland.focusedMonitor) ? Hyprland.focusedMonitor.name === screen.name : false

    readonly property bool isDashboardOpen: screenVisibilities ? screenVisibilities.dashboard : false
    readonly property bool isPowermenuOpen: screenVisibilities ? screenVisibilities.powermenu : false
    readonly property bool isToolsOpen: screenVisibilities ? screenVisibilities.tools : false

    readonly property Item targetView: screenVisibilities?.shelf ? shelfView
        : isDashboardOpen ? dashboardView
        : isPowermenuOpen ? powermenuView : isToolsOpen ? toolsMenuView
        : screenVisibilities?.pomodoro ? pomodoroView : null

    onTargetViewChanged: {
        if (targetView)
            collapse.stop();
        else if (!collapse.running && notchContainer.stackView.depth > 1)
            beginCollapse();
        Qt.callLater(syncStack);
    }

    function syncStack() {
        const stack = notchContainer.stackView;
        if (!targetView) {
            notchContainer.dismissPanel();
            return;
        }
        if (stack.busy || stack.currentItem === targetView) return;
        if (stack.depth > 1) stack.replace(targetView);
        else stack.push(targetView);
        const openedView = targetView;
        // Route arrows to the action grid as soon as the menu starts opening.
        if (openedView === powermenuView) {
            powermenuView.forceActiveFocus();
            return;
        }
        Qt.callLater(() => {
            if (targetView === openedView && stack.currentItem === openedView)
                notchContainer.forceActiveFocus();
        });
    }

    Connections {
        target: notchContainer.stackView
        function onBusyChanged() {
            if (!notchContainer.stackView.busy) Qt.callLater(notchPanel.syncStack);
        }
    }

    // Get the bar position for this screen
    readonly property string barPosition: Config.bar?.position ?? "top"

    // Get the bar panel for this screen to check its state
    readonly property var barPanelRef: screen ? Visibilities.barPanels[screen.name] : null

    // Check if bar is pinned (use centralized state)
    readonly property bool barPinned: GlobalStates.barPinned
    
    readonly property bool activeWindowFullscreen: barPanelRef?.activeWindowFullscreen ?? false
    readonly property bool shouldAutoHide: barPosition !== "top" || !barPinned || activeWindowFullscreen
    readonly property bool canHoverReveal: (Config.bar?.hoverToReveal ?? true)
        && (!activeWindowFullscreen || (Config.bar?.availableOnFullscreen ?? false))

    // Notch state properties
    readonly property bool screenNotchOpen: screenVisibilities ? (screenVisibilities.dashboard || screenVisibilities.powermenu || screenVisibilities.tools
        || screenVisibilities.pomodoro || screenVisibilities.shelf) : false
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

    readonly property bool hasAlert: hasActiveNotifications || !!LiveActivities.banner
        || !!notchContainer.stackView.currentItem?.hasSystemEvent
    readonly property bool reveal: normalReveal || hasAlert

    // Alerts can wake the notch without revealing persistent activities.
    readonly property bool normalReveal: {
        if (screenNotchOpen || (canHoverReveal && hoverActive))
            return true;

        if (barPosition === "top")
            return !!barPanelRef?.visible && !!barPanelRef?.reveal;

        if (activeWindowFullscreen)
            return false;

        return LiveActivities.downloads > 0
            || LiveActivities.codexTasks > 0 || LiveActivities.antigravityTasks > 0
            || Pomodoro.active || isWorkspaceEmptyOrFloating
            || !ToplevelManager.activeToplevel?.activated;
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

    // Only the input surface spans the screen. Leave the shelf itself interactive.
    PanelWindow {
        id: outsideArea
        screen: notchPanel.screen
        visible: notchPanel.screenNotchOpen && !notchPanel.largePanel
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {
            item: outsideArea.contentItem
            Region {
                intersection: Intersection.Subtract
                x: Math.floor((outsideArea.width - notchRegionContainer.width) / 2)
                width: Math.ceil(notchRegionContainer.width)
                height: Math.ceil(notchRegionContainer.height)
            }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: Visibilities.setActiveModule("")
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
        active: notchPanel.largePanel

        onCleared: {
            if (active && !Visibilities.contextMenuVisible) {
                Visibilities.setActiveModule("");
            }
        }
    }

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay

    mask: Region {
        item: notchPanel.reveal ? notchRegionContainer : (notchPanel.canHoverReveal ? notchHoverRegion : null)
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
        DefaultView {
            showActivities: notchPanel.normalReveal
        }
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

    NotchDashboard {
        id: shelfView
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
        // Rounding the center mid-resize can reverse the trailing bubble by a fraction of a pixel.
        anchors.alignWhenCentered: false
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
            anchors.alignWhenCentered: false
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
                closingPanel: collapse.running
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top

                anchors.topMargin: (Config.notchTheme === "default" ? 0 : (Config.notchTheme === "island" ? 4 : 0))

                defaultViewComponent: defaultViewComponent
                notificationViewComponent: notificationViewComponent
                visibilities: screenVisibilities

                // Handle global keyboard events
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape && notchPanel.screenNotchOpen) {
                        notchPanel.dismissWithEscape();
                        event.accepted = true;
                    }
                }
            }

            NotchActivities {
                id: activities
                visible: notchPanel.normalReveal && opacity > 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: notchContainer.width
                y: notchContainer.y + Math.round((notchContainer.collapsedHeight - height) / 2)
                expanded: notchPanel.screenNotchOpen || collapse.running || notchContainer.stackView.busy
            }
        }

        // Popup de notificaciones debajo del notch
        StyledRect {
            id: notificationPopupContainer
            variant: "bg"
            anchors.top: notchAnimationContainer.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 4
            width: popupHovered && notificationPopupLoader.item?.currentNotification?.completionAgent === "Codex"
                ? 420 + 48 : 320 + 48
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
                    easing.type: Easing.OutQuart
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
