pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

Item {
    id: root

    // Unique identifier for position saving and identification
    required property string widgetId

    // Display metadata
    property string title: ""
    property string icon: ""
    property bool showHeader: false

    // Positioning and persistence
    property int defaultX: 32
    property int defaultY: 32
    property int defaultWidth: 0
    property int defaultHeight: 0
    property int minWidth: 80
    property int minHeight: 80
    property bool draggable: true
    property bool resizable: false
    property bool locked: false
    property bool lockAspectRatio: false
    property bool desktopManaged: true
    property bool persistToWidgetService: desktopManaged
    property bool disableAnimations: false
    property bool _clamping: false
    property bool _groupMoving: false
    property real savedX: defaultX
    property real savedY: defaultY
    property real savedWidth: defaultWidth
    property real savedHeight: defaultHeight
    property bool isResizing: false
    property bool isRatioLocked: false
    property bool isSymmetricResize: false

    signal activated()
    signal positionChangedByUser(real newX, real newY)
    signal sizeChangedByUser(real newX, real newY, real newW, real newH)
    signal lockChangedByUser(bool isLocked)

    // Styling
    property bool hasCardBackground: true
    property int cornerRadius: 20
    property color cardBg: "#0c0c11"
    property color cardBorder: Qt.rgba(1, 1, 1, 0.08)

    // Interaction states
    readonly property bool isHovered: hoverArea.hovered
    readonly property bool isDragging: dragArea.draggingActive
    readonly property bool isSelected: desktopManaged && WidgetService.selectedWidgetIds.indexOf(root.widgetId) !== -1

    // Main content slot
    default property alias content: contentContainer.data

    scale: isDragging ? 1.02 : 1.0
    opacity: isDragging ? 0.92 : 1.0

    Behavior on scale {
        enabled: Config.animDuration > 0
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    Behavior on opacity {
        enabled: Config.animDuration > 0
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    Behavior on x {
        enabled: !root.isDragging && !root.isResizing && !root.disableAnimations && !root._clamping && !root._groupMoving && Config.animDuration > 0
        NumberAnimation {
            duration: Config.animDuration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on y {
        enabled: !root.isDragging && !root.isResizing && !root.disableAnimations && !root._clamping && !root._groupMoving && Config.animDuration > 0
        NumberAnimation {
            duration: Config.animDuration
            easing.type: Easing.OutCubic
        }
    }

    function clampPositionToParent() {
        if (!root.parent || root.parent.width <= 0 || root.parent.height <= 0) return;
        root._clamping = true;
        if (root.resizable && root.savedWidth > 0 && root.savedHeight > 0) {
            root.width = Math.max(root.minWidth, Math.min(root.parent.width, root.savedWidth));
            root.height = Math.max(root.minHeight, Math.min(root.parent.height, root.savedHeight));
        }
        const maxX = Math.max(0, root.parent.width - root.width);
        const maxY = Math.max(0, root.parent.height - root.height);
        root.x = Math.max(0, Math.min(maxX, root.savedX));
        root.y = Math.max(0, Math.min(maxY, root.savedY));
        root._clamping = false;
    }

    // Load saved position from WidgetService
    function applyPosition() {
        if (!root.persistToWidgetService) return;
        let pos = WidgetService.getPosition(
            root.widgetId, root.defaultX, root.defaultY,
            root.defaultWidth > 0 ? root.defaultWidth : undefined,
            root.defaultHeight > 0 ? root.defaultHeight : undefined
        );
        root.savedX = pos.x;
        root.savedY = pos.y;
        if (root.resizable && pos.width !== undefined && pos.height !== undefined) {
            root.savedWidth = pos.width;
            root.savedHeight = pos.height;
        }
        root.locked = pos.locked;
        root.clampPositionToParent();
    }

    Connections {
        target: root.parent
        ignoreUnknownSignals: true
        function onWidthChanged() {
            if (!root.isDragging && !root.disableAnimations) {
                root.clampPositionToParent();
            }
        }
        function onHeightChanged() {
            if (!root.isDragging && !root.disableAnimations) {
                root.clampPositionToParent();
            }
        }
    }

    Connections {
        target: WidgetService
        function onPositionsReady() {
            if (!root.isDragging) {
                root.applyPosition();
            }
        }
    }

    Component.onCompleted: {
        if (!desktopManaged) return;
        WidgetService.registerWidget(root.widgetId, root);
        if (WidgetService.positionsLoaded) {
            root.applyPosition();
        }
    }

    Component.onDestruction: {
        if (desktopManaged) WidgetService.unregisterWidget(root.widgetId);
    }

    // Optional card background
    Rectangle {
        id: cardBgRect
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.cardBg
        border.color: root.isSelected ? Colors.primary : root.cardBorder
        border.width: root.isSelected ? 2 : 1
        visible: root.hasCardBackground || root.isSelected
    }

    // Background drag mouse area
    MouseArea {
        id: dragArea
        anchors.fill: parent
        z: 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        property bool draggingActive: false
        property bool groupDragging: false
        property point startMouse: Qt.point(0, 0)
        property real startX: 0
        property real startY: 0

        onPressed: mouse => {
            if (mouse.button !== Qt.LeftButton || !root.draggable || root.locked || !root.parent) return;
            if (root.desktopManaged) WidgetService.isInteracting = true;
            startMouse = mapToItem(root.parent, mouse.x, mouse.y);
            startX = root.x;
            startY = root.y;
            draggingActive = false;
            groupDragging = root.isSelected && WidgetService.selectedWidgetIds.length > 1;
            if (root.desktopManaged && !root.isSelected) {
                WidgetService.clearSelection();
            }
            if (groupDragging) {
                WidgetService.beginGroupMove();
            }
        }

        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton) || !root.draggable || root.locked || !root.parent) return;
            const cur = mapToItem(root.parent, mouse.x, mouse.y);
            let dx = cur.x - startMouse.x;
            let dy = cur.y - startMouse.y;
            if (!draggingActive && Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
            draggingActive = true;

            const axisLock = ((mouse.modifiers & Qt.ShiftModifier) !== 0) || ((Qt.application.keyboardModifiers & Qt.ShiftModifier) !== 0);
            if (axisLock) {
                if (Math.abs(dx) >= Math.abs(dy)) {
                    dy = 0;
                } else {
                    dx = 0;
                }
            }

            if (groupDragging) {
                WidgetService.moveGroupBy(dx, dy);
                return;
            }

            const maxX = Math.max(0, root.parent.width - root.width);
            const maxY = Math.max(0, root.parent.height - root.height);
            const rawX = Math.max(0, Math.min(maxX, startX + dx));
            const rawY = Math.max(0, Math.min(maxY, startY + dy));
            const snapped = root.desktopManaged
                ? WidgetService.computeSnapForMove(root.widgetId, rawX, rawY, root.width, root.height, 10)
                : Qt.point(rawX, rawY);
            root.x = Math.max(0, Math.min(maxX, (axisLock && dx === 0) ? startX : snapped.x));
            root.y = Math.max(0, Math.min(maxY, (axisLock && dy === 0) ? startY : snapped.y));
        }

        onCanceled: {
            draggingActive = false;
            groupDragging = false;
            if (root.desktopManaged) WidgetService.isInteracting = false;
        }

        onReleased: mouse => {
            if (root.desktopManaged) WidgetService.isInteracting = false;
            if (!draggingActive && mouse.button === Qt.LeftButton && containsMouse)
                root.activated();
            if (draggingActive) {
                draggingActive = false;
                if (groupDragging) {
                    groupDragging = false;
                    WidgetService.commitGroupMove();
                    return;
                }
                root.savedX = root.x;
                root.savedY = root.y;
                root.positionChangedByUser(root.x, root.y);
                if (root.persistToWidgetService) {
                    WidgetService.setPosition(
                        root.widgetId, root.x, root.y, root.locked,
                        root.resizable ? root.width : undefined,
                        root.resizable ? root.height : undefined
                    );
                }
            }
            groupDragging = false;
        }

        onClicked: mouse => {
            if (root.desktopManaged && mouse.button === Qt.RightButton) {
                root.openWidgetMenu();
            }
        }
    }

    // Hover tracker for controls
    HoverHandler {
        id: hoverArea
    }

    // Container for widget content
    Item {
        id: contentContainer
        anchors.fill: parent
        z: 1
    }

    // Header bar if enabled
    Item {
        id: headerItem
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 36
        visible: root.showHeader
        z: 2

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 8

            Text {
                visible: root.icon !== ""
                text: root.icon
                font.family: Icons.font
                font.pixelSize: 14
                color: Colors.primary
            }

            Text {
                text: root.title
                font.family: Config.theme.font
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.overBackground
                Layout.fillWidth: true
            }

            Item {
                width: 24
                height: 24

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: lockMouseArea.containsMouse ? "#20ffffff" : "transparent"
                }

                Text {
                    anchors.centerIn: parent
                    text: root.locked ? Icons.lock : Icons.handGrab
                    font.family: Icons.font
                    font.pixelSize: 13
                    color: root.locked ? Colors.primary : Colors.outline
                }

                MouseArea {
                    id: lockMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.locked = !root.locked;
                        root.lockChangedByUser(root.locked);
                        if (root.persistToWidgetService) {
                            WidgetService.setPosition(root.widgetId, root.x, root.y, root.locked);
                        }
                    }
                }
            }
        }
    }

    // Floating lock status button in corner when hovered (when showHeader is false)
    Item {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 10
        width: 26
        height: 26
        visible: root.desktopManaged && !root.showHeader && (root.isHovered || root.locked)
        z: 10
        opacity: root.isHovered ? 1.0 : (root.locked ? 0.35 : 0.0)

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation { duration: 150 }
        }

        Rectangle {
            anchors.fill: parent
            radius: 13
            color: quickLockMouseArea.containsMouse ? "#2a2a38" : "#181824"
            border.color: Qt.rgba(1, 1, 1, 0.12)
            border.width: 1
        }

        Text {
            anchors.centerIn: parent
            text: root.locked ? Icons.lock : Icons.handGrab
            font.family: Icons.font
            font.pixelSize: 12
            color: root.locked ? Colors.primary : Colors.outline
        }

        MouseArea {
            id: quickLockMouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.locked = !root.locked;
                root.lockChangedByUser(root.locked);
                if (root.persistToWidgetService) {
                    WidgetService.setPosition(
                        root.widgetId, root.x, root.y, root.locked,
                        root.resizable ? root.width : undefined,
                        root.resizable ? root.height : undefined
                    );
                }
            }
        }
    }

    function formatRatioLabel(w, h) {
        if (h <= 0) return "";
        const ratio = w / h;
        const presets = [
            { label: "1:1", val: 1.0 },
            { label: "16:9", val: 16 / 9 },
            { label: "9:16", val: 9 / 16 },
            { label: "4:3", val: 4 / 3 },
            { label: "3:4", val: 3 / 4 },
            { label: "21:9", val: 21 / 9 },
            { label: "3:2", val: 3 / 2 },
            { label: "2:3", val: 2 / 3 }
        ];
        for (let i = 0; i < presets.length; i++) {
            if (Math.abs(ratio - presets[i].val) < 0.04) {
                return presets[i].label;
            }
        }
        return ratio.toFixed(2) + ":1";
    }

    // dimension and ratio pill shown while resizing
    Rectangle {
        anchors.centerIn: parent
        width: baseSizeLabel.implicitWidth + 20
        height: baseSizeLabel.implicitHeight + 10
        radius: height / 2
        color: "#cc0c0c11"
        border.color: Qt.rgba(1, 1, 1, 0.16)
        border.width: 1
        visible: root.resizable && root.isResizing
        z: 12

        Text {
            id: baseSizeLabel
            anchors.centerIn: parent
            text: Math.round(root.width) + " × " + Math.round(root.height) + " (" + root.formatRatioLabel(root.width, root.height) + (root.isRatioLocked ? " • locked" : "") + (root.isSymmetricResize ? " • sym" : "") + ")"
            font.family: Config.theme.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Colors.overBackground
        }
    }

    // subtle bottom-right resize grip indicator
    Rectangle {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 8
        width: 12
        height: 12
        radius: 6
        color: Colors.primary
        opacity: (root.isHovered && !root.locked) || root.isResizing ? 0.85 : 0.0
        visible: root.resizable && !root.locked
        z: 10

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation { duration: 120 }
        }
    }

    component ResizeHandle: MouseArea {
        property bool resizeLeft: false
        property bool resizeRight: false
        property bool resizeTop: false
        property bool resizeBottom: false

        property point startMouse: Qt.point(0, 0)
        property real startX: 0
        property real startY: 0
        property real startW: 0
        property real startH: 0
        property real startRatio: 1.0

        enabled: root.resizable && !root.locked
        visible: root.resizable && !root.locked
        hoverEnabled: true
        preventStealing: true
        z: 15

        onPressed: mouse => {
            if (!root.parent) return;
            if (root.desktopManaged) WidgetService.isInteracting = true;
            startMouse = mapToItem(root.parent, mouse.x, mouse.y);
            startX = root.x;
            startY = root.y;
            startW = root.width;
            startH = root.height;
            startRatio = startH > 0 ? (startW / startH) : 1.0;
            root.isResizing = true;
            root.isRatioLocked = root.lockAspectRatio || ((mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0) || ((Qt.application.keyboardModifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0);
            root.isSymmetricResize = ((mouse.modifiers & Qt.AltModifier) !== 0) || ((Qt.application.keyboardModifiers & Qt.AltModifier) !== 0);
        }

        onPositionChanged: mouse => {
            if (!pressed || !root.parent) return;
            const cur = mapToItem(root.parent, mouse.x, mouse.y);
            const dx = cur.x - startMouse.x;
            const dy = cur.y - startMouse.y;
            const maxParentW = root.parent.width > 0 ? root.parent.width : 1920;
            const maxParentH = root.parent.height > 0 ? root.parent.height : 1080;
            const keepRatio = root.lockAspectRatio || ((mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0) || ((Qt.application.keyboardModifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0);
            const keepCenter = ((mouse.modifiers & Qt.AltModifier) !== 0) || ((Qt.application.keyboardModifiers & Qt.AltModifier) !== 0);
            root.isRatioLocked = keepRatio;
            root.isSymmetricResize = keepCenter;

            const centerX = startX + startW / 2;
            const centerY = startY + startH / 2;
            const maxCenterW = Math.min(centerX, maxParentW - centerX) * 2;
            const maxCenterH = Math.min(centerY, maxParentH - centerY) * 2;
            const mult = keepCenter ? 2 : 1;

            if (keepRatio) {
                const horiz = resizeLeft || resizeRight;
                const vert = resizeTop || resizeBottom;
                const maxWBound = keepCenter ? maxCenterW : (resizeLeft ? (startX + startW) : (maxParentW - startX));
                const maxHBound = keepCenter ? maxCenterH : (resizeTop ? (startY + startH) : (maxParentH - startY));
                let nextX = startX;
                let nextY = startY;
                let nextW = startW;
                let nextH = startH;

                if (horiz && vert) {
                    const rawW = resizeRight ? (startW + mult * dx) : (startW - mult * dx);
                    const rawH = resizeBottom ? (startH + mult * dy) : (startH - mult * dy);
                    nextW = Math.abs(rawW - startW) / startW >= Math.abs(rawH - startH) / startH
                        ? rawW
                        : rawH * startRatio;
                    const minW = Math.max(root.minWidth, root.minHeight * startRatio);
                    const maxW = Math.min(maxWBound, maxHBound * startRatio);
                    nextW = Math.max(minW, Math.min(maxW, nextW));
                    nextH = nextW / startRatio;
                } else if (horiz) {
                    const rawW = resizeRight ? (startW + mult * dx) : (startW - mult * dx);
                    const minW = Math.max(root.minWidth, root.minHeight * startRatio);
                    const maxW = Math.min(maxWBound, (keepCenter ? maxCenterH : (maxParentH - startY)) * startRatio);
                    nextW = Math.max(minW, Math.min(maxW, rawW));
                    nextH = nextW / startRatio;
                } else if (vert) {
                    const rawH = resizeBottom ? (startH + mult * dy) : (startH - mult * dy);
                    const minH = Math.max(root.minHeight, root.minWidth / startRatio);
                    const maxH = Math.min(maxHBound, (keepCenter ? maxCenterW : (maxParentW - startX)) / startRatio);
                    nextH = Math.max(minH, Math.min(maxH, rawH));
                    nextW = nextH * startRatio;
                }

                if (keepCenter) {
                    if (horiz) nextX = centerX - nextW / 2;
                    if (vert) nextY = centerY - nextH / 2;
                } else {
                    if (resizeLeft) nextX = startX + (startW - nextW);
                    if (resizeTop) nextY = startY + (startH - nextH);
                }

                const snapped = root.desktopManaged ? WidgetService.computeSnapForResize(
                    root.widgetId, nextX, nextY, nextW, nextH,
                    keepCenter || resizeLeft, keepCenter || resizeRight, keepCenter || resizeTop, keepCenter || resizeBottom, 6
                ) : null;
                if (snapped && !keepCenter) {
                    if (snapped.width !== nextW && horiz) {
                        const minW = Math.max(root.minWidth, root.minHeight * startRatio);
                        const maxW = Math.min(maxWBound, maxHBound * startRatio);
                        nextW = Math.max(minW, Math.min(maxW, snapped.width));
                        nextH = nextW / startRatio;
                    } else if (snapped.height !== nextH && vert) {
                        const minH = Math.max(root.minHeight, root.minWidth / startRatio);
                        const maxH = Math.min(maxHBound, maxWBound / startRatio);
                        nextH = Math.max(minH, Math.min(maxH, snapped.height));
                        nextW = nextH * startRatio;
                    }
                    if (resizeLeft) nextX = startX + (startW - nextW);
                    if (resizeTop) nextY = startY + (startH - nextH);
                }
                root.x = Math.round(nextX);
                root.y = Math.round(nextY);
                root.width = Math.round(nextW);
                root.height = Math.round(nextH);
                return;
            }

            let nextX = startX;
            let nextY = startY;
            let nextW = startW;
            let nextH = startH;

            if (keepCenter) {
                if (resizeRight || resizeLeft) {
                    const rawW = resizeRight ? (startW + 2 * dx) : (startW - 2 * dx);
                    nextW = Math.max(root.minWidth, Math.min(maxCenterW, rawW));
                    nextX = centerX - nextW / 2;
                }
                if (resizeBottom || resizeTop) {
                    const rawH = resizeBottom ? (startH + 2 * dy) : (startH - 2 * dy);
                    nextH = Math.max(root.minHeight, Math.min(maxCenterH, rawH));
                    nextY = centerY - nextH / 2;
                }
                root.x = Math.round(nextX);
                root.y = Math.round(nextY);
                root.width = Math.round(nextW);
                root.height = Math.round(nextH);
                return;
            }

            if (resizeRight) {
                nextW = Math.max(root.minWidth, Math.min(maxParentW - startX, startW + dx));
            } else if (resizeLeft) {
                nextW = Math.max(root.minWidth, Math.min(startX + startW, startW - dx));
                nextX = startX + (startW - nextW);
            }

            if (resizeBottom) {
                nextH = Math.max(root.minHeight, Math.min(maxParentH - startY, startH + dy));
            } else if (resizeTop) {
                nextH = Math.max(root.minHeight, Math.min(startY + startH, startH - dy));
                nextY = startY + (startH - nextH);
            }

            const snapped = root.desktopManaged ? WidgetService.computeSnapForResize(
                root.widgetId, nextX, nextY, nextW, nextH,
                resizeLeft, resizeRight, resizeTop, resizeBottom, 6
            ) : Qt.rect(nextX, nextY, nextW, nextH);
            root.x = Math.round(snapped.x);
            root.y = Math.round(snapped.y);
            root.width = Math.round(Math.max(root.minWidth, snapped.width));
            root.height = Math.round(Math.max(root.minHeight, snapped.height));
        }

        onCanceled: {
            root.isResizing = false;
            root.isRatioLocked = false;
            root.isSymmetricResize = false;
            if (root.desktopManaged) WidgetService.isInteracting = false;
        }

        onReleased: {
            if (root.desktopManaged) WidgetService.isInteracting = false;
            if (root.isResizing) {
                root.isResizing = false;
                root.isRatioLocked = false;
                root.isSymmetricResize = false;
                root.savedX = root.x;
                root.savedY = root.y;
                root.savedWidth = root.width;
                root.savedHeight = root.height;
                root.sizeChangedByUser(root.x, root.y, root.width, root.height);
                if (root.persistToWidgetService) {
                    WidgetService.setPosition(root.widgetId, root.x, root.y, root.locked, root.width, root.height);
                }
            }
        }
    }

    ResizeHandle { anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.topMargin: 12; anchors.bottomMargin: 12; width: 8; resizeLeft: true; cursorShape: Qt.SizeHorCursor }
    ResizeHandle { anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.topMargin: 12; anchors.bottomMargin: 12; width: 8; resizeRight: true; cursorShape: Qt.SizeHorCursor }
    ResizeHandle { anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.leftMargin: 12; anchors.rightMargin: 12; height: 8; resizeTop: true; cursorShape: Qt.SizeVerCursor }
    ResizeHandle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.leftMargin: 12; anchors.rightMargin: 12; height: 8; resizeBottom: true; cursorShape: Qt.SizeVerCursor }
    ResizeHandle { anchors.left: parent.left; anchors.top: parent.top; width: 14; height: 14; resizeLeft: true; resizeTop: true; cursorShape: Qt.SizeFDiagCursor }
    ResizeHandle { anchors.right: parent.right; anchors.top: parent.top; width: 14; height: 14; resizeRight: true; resizeTop: true; cursorShape: Qt.SizeBDiagCursor }
    ResizeHandle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: 14; height: 14; resizeLeft: true; resizeBottom: true; cursorShape: Qt.SizeBDiagCursor }
    ResizeHandle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 16; height: 16; resizeRight: true; resizeBottom: true; cursorShape: Qt.SizeFDiagCursor }

    function openWidgetMenu() {
        let items = [
            {
                text: root.locked ? "Unlock Position" : "Lock Position",
                icon: root.locked ? Icons.lock : Icons.lock,
                isSeparator: false,
                onTriggered: function() {
                    root.locked = !root.locked;
                    WidgetService.setPosition(root.widgetId, root.x, root.y, root.locked);
                }
            },
            {
                text: "Reset Position",
                icon: Icons.sync,
                isSeparator: false,
                onTriggered: function() {
                    root.savedX = root.defaultX;
                    root.savedY = root.defaultY;
                    if (root.resizable && root.defaultWidth > 0 && root.defaultHeight > 0) {
                        root.savedWidth = root.defaultWidth;
                        root.savedHeight = root.defaultHeight;
                    }
                    root.locked = false;
                    root.clampPositionToParent();
                    WidgetService.resetPosition(root.widgetId);
                }
            }
        ];
        Visibilities.contextMenu.openCustomMenu(items);
    }
}
