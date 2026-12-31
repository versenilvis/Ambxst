import QtQuick
import QtQuick.Controls
import Quickshell.Services.Mpris
import qs.modules.theme
import qs.modules.services
import qs.modules.notch
import qs.modules.components
import qs.config

Item {
    id: root
    anchors.top: parent.top
    focus: false

    // Layout constants
    readonly property int notificationPadding: 16
    readonly property int notificationPaddingBottom: 12
    readonly property bool codexBanner: notificationView.currentNotification?.completionAgent === "Codex"
    readonly property int notificationPaddingTop: codexBanner ? 8 : 12

    // State
    required property bool showActivities
    readonly property bool hasSystemEvent: notchEvents.active
    readonly property bool hasActiveNotifications: Notifications.popupList.length > 0
    readonly property var activePlayer: MprisController.activePlayer
    property bool notchHovered: false
    property bool isNavigating: false

    readonly property bool isNotchOpen: Visibilities.currentActiveModule !== ""

    visible: !isNotchOpen && opacity > 0
    opacity: isNotchOpen ? 0.0 : 1.0

    Behavior on opacity {
        enabled: isNotchOpen && Config.animDuration > 0
        NumberAnimation {
            duration: Config.animDuration * 0.4
            easing.type: Easing.OutQuart
        }
    }

    HoverHandler {
        id: contentHoverHandler
    }

    readonly property bool expandedState: contentHoverHandler.hovered || notchHovered || isNavigating || Visibilities.playerMenuOpen

    readonly property bool hoverFeedback: expandedState && showActivities && !isNotchOpen
        && !notchContainer.closingPanel && !notchContainer.hoverBlocked
        && !hasActiveNotifications && !notchEvents.active && !banner.visible
    readonly property bool canPreviewMedia: showActivities && !agentActive && notchMedia.hasValidPlayer
    readonly property size mediaPreviewSize: canPreviewMedia
        ? Qt.size(notchMedia.expandedWidth, notchMedia.expandedHeight) : Qt.size(0, 0)
    readonly property bool wantsPreview: hoverFeedback && canPreviewMedia
    property bool previewReady: false
    readonly property bool mediaPreview: wantsPreview && (previewReady || Visibilities.playerMenuOpen
        || Config.animDuration === 0)
    readonly property bool lifted: hoverFeedback && !mediaPreview

    // Passing across the bar should not switch the compact controls to the full player.
    Timer {
        interval: 140
        running: root.wantsPreview && !root.mediaPreview
        onTriggered: root.previewReady = true
    }
    onWantsPreviewChanged: if (!wantsPreview) previewReady = false

    readonly property real backdropProgress: notchMedia.expansion
    readonly property string backdropUrl: backdropProgress > 0 ? notchMedia.mediaArtUrl : ""

    property real mainRowMargin: (Config.notchTheme === "island" && hasActiveNotifications) ? 64 : 16

    Behavior on mainRowMargin {
        enabled: Config.animDuration > 0
        NumberAnimation {
            duration: Config.animDuration
            easing.type: Easing.OutQuart
        }
    }

    readonly property bool codexActive: LiveActivities.codexTasks > 0 && !MprisController.isPlaying
        && !notchEvents.active
    readonly property bool antigravityActive: LiveActivities.antigravityTasks > 0 && !codexActive
        && !MprisController.isPlaying && !notchEvents.active
    readonly property bool agentActive: codexActive || antigravityActive

    // Computed dimensions
    readonly property real mainRowContentWidth: banner.visible
        ? banner.implicitWidth + mainRowMargin : notchEvents.active
        ? (notchEvents.implicitWidth + mainRowMargin)
        : agentActive ? codexView.implicitWidth : notchMedia.implicitWidth
    readonly property real mainRowHeight: banner.visible
        ? banner.implicitHeight : notchEvents.active
        ? notchEvents.implicitHeight
        : agentActive ? codexView.implicitHeight : notchMedia.implicitHeight
    // Widening a wrapped message can move its bottom edge above a stationary pointer.
    readonly property real notificationMinWidth: expandedState && codexBanner ? 450 : 380
    readonly property real notificationContainerHeight: notificationView.implicitHeight + notificationPaddingTop + notificationPaddingBottom

    implicitWidth: Math.round((notchContainer.notificationExpanded && hasActiveNotifications)
        ? Math.max(notificationMinWidth + (notificationPadding * 2), mainRowContentWidth)
        : mainRowContentWidth + (lifted ? 14 : 0))

    implicitHeight: (notchContainer.notificationExpanded && hasActiveNotifications)
        ? notificationContainerHeight
        : lifted ? Math.max(mainRowHeight, notchContainer.collapsedHeight) + 4 : mainRowHeight

    Keys.onPressed: event => {
        if (expandedState && activePlayer) {
            if (event.key === Qt.Key_Space) {
                activePlayer.togglePlaying();
                event.accepted = true;
            } else if (event.key === Qt.Key_Left && activePlayer.canSeek) {
                activePlayer.position = Math.max(0, activePlayer.position - 10);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right && activePlayer.canSeek) {
                activePlayer.position = Math.min(activePlayer.length, activePlayer.position + 10);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up && activePlayer.canGoPrevious) {
                activePlayer.previous();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down && activePlayer.canGoNext) {
                activePlayer.next();
                event.accepted = true;
            }
        }
    }

    Item {
        anchors.fill: parent

        // clickable notch background
        MouseArea {
            id: notchBgClickArea
            anchors.fill: parent
            z: -1
            enabled: !hasActiveNotifications && !notchEvents.active
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                Visibilities.toggleModule("shelf");
            }
        }

        // mainRow - ẩn khi có notification
        Item {
            id: mainRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: notchContainer.closingPanel
                ? Math.min(0, (notchContainer.collapsedHeight - parent.height) / 2) : 0
            width: parent.width - mainRowMargin
            height: mainRowHeight

            opacity: hasActiveNotifications ? 0 : 1
            visible: !banner.visible && opacity > 0 && !root.isNotchOpen

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: hasActiveNotifications ? Config.animDuration * 0.2 : Config.animDuration
                    easing.type: Easing.OutQuart
                }
            }

            CodexView {
                id: codexView
                anchors.centerIn: parent
                visible: root.showActivities && root.agentActive
                iconSource: root.codexActive ? LiveActivities.codexIcon : LiveActivities.antigravityIcon
                statusText: root.codexActive ? LiveActivities.codexStatus : LiveActivities.antigravityStatus
                focusCallback: root.codexActive ? LiveActivities.focusCodex : LiveActivities.focusAntigravity
            }

            NotchMediaView {
                id: notchMedia
                expandedState: root.mediaPreview
                width: Math.min(root.width, expandedWidth)
                height: root.height
                anchors.centerIn: parent
                opacity: (!root.agentActive && !notchEvents.active && notchMedia.hasValidPlayer) ? 1 : 0
                visible: root.showActivities && !root.agentActive && opacity > 0 && !root.isNotchOpen

                Behavior on opacity {
                    enabled: Config.animDuration > 0
                    SequentialAnimation {
                        PauseAnimation { duration: notchEvents.active ? 0 : Config.animDuration * 0.35 }
                        NumberAnimation {
                            duration: notchEvents.active ? 80 : Config.animDuration
                            easing.type: Easing.OutQuart
                        }
                    }
                }
            }

            NotchEvents {
                id: notchEvents
                anchors.centerIn: parent
                opacity: notchEvents.active ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    enabled: Config.animDuration > 0
                    SequentialAnimation {
                        PauseAnimation { duration: notchEvents.active ? Config.animDuration * 0.3 : 0 }
                        NumberAnimation {
                            duration: notchEvents.active ? Config.animDuration : 130
                            easing.type: Easing.OutQuart
                        }
                    }
                }
            }
        }

        ActivityBanner {
            id: banner
            anchors.centerIn: parent
            visible: !!event && !root.hasActiveNotifications && !root.isNotchOpen
        }

        // notification container - drop xuống từ trên
        Item {
            id: notificationContainer
            width: parent.width
            height: notificationContainerHeight
            anchors.verticalCenter: parent.verticalCenter

            // drop từ trên xuống - sync với bung ra của notchRect
            anchors.verticalCenterOffset: (notchContainer.notificationExpanded && hasActiveNotifications) ? 0 : -12

            Behavior on anchors.verticalCenterOffset {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutCubic
                }
            }

            opacity: (notchContainer.notificationExpanded && hasActiveNotifications) ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: notchContainer.notificationExpanded ? Config.animDuration * 0.35 : Config.animDuration * 0.5
                    easing.type: Easing.OutQuart
                }
            }

            NotchNotificationView {
                id: notificationView
                anchors.fill: parent
                anchors.topMargin: notificationPaddingTop
                anchors.leftMargin: notificationPadding
                anchors.rightMargin: notificationPadding
                anchors.bottomMargin: notificationPaddingBottom
                notchHovered: expandedState
                onIsNavigatingChanged: root.isNavigating = isNavigating
            }
        }
    }
}
