pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

BaseWidget {
    id: root

    required property var widgetData

    widgetId: widgetData.id
    title: "Photo"
    icon: Icons.image

    persistToWidgetService: false
    resizable: true
    hasCardBackground: false
    cornerRadius: widgetData.cornerRadius ?? 20

    property string imagePath: widgetData.imagePath || ""
    minWidth: 80
    minHeight: 80
    lockAspectRatio: widgetData.lockAspectRatio === true
    disableAnimations: isResizing

    savedX: widgetData.x ?? 32
    savedY: widgetData.y ?? 300
    savedWidth: Math.max(minWidth, widgetData.width ?? 240)
    savedHeight: Math.max(minHeight, widgetData.height ?? 240)
    x: savedX
    y: savedY
    width: savedWidth
    height: savedHeight
    locked: widgetData.locked === true

    Component.onCompleted: clampPositionToParent()

    onPositionChangedByUser: (newX, newY) => {
        WidgetService.updatePhotoWidget(root.widgetId, { x: newX, y: newY });
    }

    onSizeChangedByUser: (newX, newY, newW, newH) => {
        WidgetService.updatePhotoWidget(root.widgetId, { x: newX, y: newY, width: newW, height: newH });
    }

    onLockChangedByUser: isLocked => {
        WidgetService.updatePhotoWidget(root.widgetId, { locked: isLocked });
    }

    function syncFromData(item) {
        if (!item) return;
        root.savedX = item.x ?? 32;
        root.savedY = item.y ?? 300;
        root.savedWidth = Math.max(root.minWidth, item.width ?? 240);
        root.savedHeight = Math.max(root.minHeight, item.height ?? 240);
        root.locked = item.locked === true;
        root.lockAspectRatio = item.lockAspectRatio === true;
        root.imagePath = item.imagePath || "";
        root.cornerRadius = item.cornerRadius ?? 20;
        root.clampPositionToParent();
    }

    Connections {
        target: WidgetService
        function onPhotoWidgetUpdated(updatedId) {
            if (updatedId !== root.widgetId) return;
            const list = WidgetService.photoWidgets || [];
            for (let i = 0; i < list.length; i++) {
                if (list[i].id === root.widgetId) {
                    root.imagePath = list[i].imagePath || "";
                    root.cornerRadius = list[i].cornerRadius ?? 20;
                    break;
                }
            }
        }
        function onPhotoWidgetsRestored() {
            const list = WidgetService.photoWidgets || [];
            for (let i = 0; i < list.length; i++) {
                if (list[i].id === root.widgetId) {
                    root.syncFromData(list[i]);
                    break;
                }
            }
        }
    }

    function setAspectRatio(ratioW, ratioH) {
        const parentH = root.parent ? root.parent.height : 1080;
        let nextH = Math.round(root.width * ratioH / ratioW);
        nextH = Math.max(root.minHeight, Math.min(parentH - root.y, nextH));
        root.height = nextH;
        root.savedHeight = nextH;
        WidgetService.updatePhotoWidget(root.widgetId, {
            x: root.x,
            y: root.y,
            width: root.width,
            height: root.height
        });
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: "#0c0c11"

        Image {
            id: photoImage
            anchors.fill: parent
            source: (root.visible && root.imagePath) ? ("file://" + root.imagePath) : ""
            sourceSize: Qt.size(Math.max(80, Math.ceil(root.width * 2)), Math.max(80, Math.ceil(root.height * 2)))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            cache: false
        }

        Text {
            anchors.centerIn: parent
            visible: root.imagePath.length === 0 || photoImage.status === Image.Error
            text: Icons.image
            font.family: Icons.font
            font.pixelSize: Math.min(root.width, root.height) * 0.25
            color: Colors.outline
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: "transparent"
        border.width: (root.isResizing || root.isSelected) ? 2 : 1
        border.color: {
            if (root.isResizing || root.isSelected) return Colors.primary;
            if (root.isHovered && !root.locked) return Qt.rgba(1, 1, 1, 0.28);
            return Qt.rgba(1, 1, 1, 0.08);
        }
    }

    function openWidgetMenu() {
        let items = [
            {
                text: "Change Image...",
                icon: Icons.image,
                isSeparator: false,
                onTriggered: function() {
                    WidgetService.browseAndChangePhotoImage(root.widgetId);
                }
            },
            {
                isSeparator: true,
                text: ""
            },
            {
                text: "Ratio 1:1 (Square)",
                icon: Icons.crop,
                isSeparator: false,
                onTriggered: function() { root.setAspectRatio(1, 1); }
            },
            {
                text: "Ratio 16:9 (Wide)",
                icon: Icons.crop,
                isSeparator: false,
                onTriggered: function() { root.setAspectRatio(16, 9); }
            },
            {
                text: "Ratio 4:3",
                icon: Icons.crop,
                isSeparator: false,
                onTriggered: function() { root.setAspectRatio(4, 3); }
            },
            {
                text: "Ratio 9:16 (Tall)",
                icon: Icons.crop,
                isSeparator: false,
                onTriggered: function() { root.setAspectRatio(9, 16); }
            },
            {
                isSeparator: true,
                text: ""
            },
            {
                text: root.lockAspectRatio ? "Unlock Aspect Ratio" : "Lock Aspect Ratio",
                icon: Icons.crop,
                isSeparator: false,
                onTriggered: function() {
                    root.lockAspectRatio = !root.lockAspectRatio;
                    WidgetService.updatePhotoWidget(root.widgetId, { lockAspectRatio: root.lockAspectRatio });
                }
            },
            {
                text: root.locked ? "Unlock Position & Size" : "Lock Position & Size",
                icon: Icons.lock,
                isSeparator: false,
                onTriggered: function() {
                    root.locked = !root.locked;
                    WidgetService.updatePhotoWidget(root.widgetId, { locked: root.locked });
                }
            },
            {
                text: "Remove Photo Widget",
                icon: Icons.trash,
                textColor: Colors.overError,
                highlightColor: Colors.error,
                isSeparator: false,
                onTriggered: function() {
                    WidgetService.removePhotoWidget(root.widgetId);
                }
            }
        ];
        Visibilities.contextMenu.openCustomMenu(items, 210);
    }
}
