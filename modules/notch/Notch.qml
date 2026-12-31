import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.theme
import qs.modules.components
import qs.modules.corners
import qs.modules.services
import qs.config

Item {
    id: notchContainer

    z: 1000

    property Component defaultViewComponent
    property Component notificationViewComponent
    property var stackView: stackViewInternal
    property bool isHovered: false

    // Release the old panel immediately, but animate the silhouette from its current size.
    property bool closingPanel: false
    property bool hoverBlocked: false

    function dismissPanel() {
        if (stackViewInternal.depth <= 1) return;
        stackViewInternal.pop(null, StackView.Immediate);
        blurTransitionAnimation.stop();
        stackContainer.transitionBlur = 0;
        stackViewInternal.currentItem.opacity = 1;
        isShowingDefault = true;
        isShowingNotifications = false;
    }

    // Screen-specific visibility properties passed from parent
    property var visibilities
    readonly property bool screenNotchOpen: visibilities ? (visibilities.dashboard || visibilities.powermenu || visibilities.tools
        || visibilities.pomodoro || visibilities.shelf) : false
    readonly property bool hasActiveNotifications: Notifications.popupList.length > 0
    readonly property bool notificationExpanded: hasActiveNotifications

    readonly property int collapsedHeight: Config.notchTheme === "island" ? 36 : 44

    // Corner size calculation for dynamic width (only for default theme)
    readonly property int cornerSize: Config.roundness > 0 ? Config.roundness + 4 : 0
    readonly property int totalCornerWidth: Config.notchTheme === "default" ? cornerSize * 2 : 0

    implicitWidth: screenNotchOpen
        ? Math.max(stackContainer.targetWidth + totalCornerWidth, 290)
        : stackContainer.targetWidth + totalCornerWidth
    implicitHeight: Math.max(stackContainer.targetHeight, collapsedHeight)

    // Animate the bounds once. The compact view follows the rendered size.
    NotchResize on implicitWidth {}
    NotchResize on implicitHeight {}

    // Only the silhouette casts a shadow. Keep animated text and artwork
    // outside this layer so they cannot invalidate the blur on every frame.
    Item {
        id: backgroundLayer
        implicitWidth: notchContainer.implicitWidth
        implicitHeight: notchContainer.implicitHeight
        layer.enabled: Config.theme.shadowOpacity > 0
        layer.effect: Shadow {}
    }

    // StyledRect extendido que cubre todo (notch + corners) para usar como máscara
    StyledRect {
        variant: "bg"
        id: notchFullBackground
        parent: backgroundLayer
        visible: Config.notchTheme === "default"
        anchors.centerIn: parent
        width: parent.implicitWidth
        height: parent.implicitHeight
        enabled: false // No interactuable
        enableBorder: false // No usar border de StyledRect, el Canvas se encarga
        animateRadius: false // Custom animation below

        property int defaultRadius: Config.roundness > 0 ? (screenNotchOpen || hasActiveNotifications ? Config.roundness + 20 : Config.roundness + 4) : 0

        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: defaultRadius
        bottomRightRadius: defaultRadius

        Behavior on bottomLeftRadius {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration
                easing.type: Easing.OutQuart
            }
        }

        Behavior on bottomRightRadius {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration
                easing.type: Easing.OutQuart
            }
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: notchFullMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    // Máscara completa para el notch + corners
    Item {
        id: notchFullMask
        visible: false
        anchors.centerIn: parent
        width: parent.implicitWidth
        height: parent.implicitHeight
        layer.enabled: true
        layer.smooth: true

    // Left corner mask
    Item {
        id: leftCornerMaskPart
        anchors.top: parent.top
        anchors.left: parent.left
        width: Config.notchTheme === "default" && Config.roundness > 0 ? Config.roundness + 4 : 0
        height: width

        RoundCorner {
            anchors.fill: parent
            corner: RoundCorner.CornerEnum.TopRight
            size: Math.max(parent.width, 1)
            color: "white"
        }
    }

        // Center rect mask
        Rectangle {
            id: centerMaskPart
            anchors.top: parent.top
            anchors.left: leftCornerMaskPart.right
            anchors.right: rightCornerMaskPart.left
            height: parent.height
            color: "white"

            topLeftRadius: notchRect.topLeftRadius
            topRightRadius: notchRect.topRightRadius
            bottomLeftRadius: notchRect.bottomLeftRadius
            bottomRightRadius: notchRect.bottomRightRadius
        }

    // Right corner mask
    Item {
        id: rightCornerMaskPart
        anchors.top: parent.top
        anchors.right: parent.right
        width: Config.notchTheme === "default" && Config.roundness > 0 ? Config.roundness + 4 : 0
        height: width

        RoundCorner {
            anchors.fill: parent
            corner: RoundCorner.CornerEnum.TopLeft
            size: Math.max(parent.width, 1)
            color: "white"
        }
    }
    }

    // Contenedor del notch (solo visual, sin fondo)
    Item {
        id: notchRect
        clip: true
        anchors.centerIn: parent
        width: parent.implicitWidth - totalCornerWidth
        height: parent.implicitHeight

        property int defaultRadius: Config.roundness > 0 ? (screenNotchOpen || hasActiveNotifications ? Config.roundness + 20 : Config.roundness + 4) : 0
        property int islandRadius: Config.roundness > 0 ? (screenNotchOpen || hasActiveNotifications ? Config.roundness + 20 : Config.roundness + 4) : 0

        property int topLeftRadius: Config.notchTheme === "default" ? 0 : islandRadius
        property int topRightRadius: Config.notchTheme === "default" ? 0 : islandRadius
        property int bottomLeftRadius: Config.notchTheme === "island" ? islandRadius : defaultRadius
        property int bottomRightRadius: Config.notchTheme === "island" ? islandRadius : defaultRadius

        // Fondo del notch solo para theme "island"
        StyledRect {
            variant: "bg"
            id: notchIslandBg
            parent: backgroundLayer
            visible: Config.notchTheme === "island"
            anchors.fill: parent
            layer.enabled: false
            clip: false // Desactivar clip para que no corte el border
            enableBorder: true // En island sí usar border de StyledRect
            animateRadius: false // Custom animation below
            
            // Usar el islandRadius como radius base también
            radius: notchRect.islandRadius

            topLeftRadius: notchRect.topLeftRadius
            topRightRadius: notchRect.topRightRadius
            bottomLeftRadius: notchRect.bottomLeftRadius
            bottomRightRadius: notchRect.bottomRightRadius
            
            Behavior on topLeftRadius {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutQuart
                }
            }

            Behavior on topRightRadius {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutQuart
                }
            }

            Behavior on bottomLeftRadius {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutQuart
                }
            }

            Behavior on bottomRightRadius {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutQuart
                }
            }
        }

        Loader {
            id: backdropLoader
            anchors.fill: parent
            readonly property string artwork: stackViewInternal.currentItem?.backdropUrl ?? ""
            opacity: stackViewInternal.currentItem?.backdropProgress ?? 1
            active: visible && artwork !== ""
            sourceComponent: ClippingRectangle {
                topLeftRadius: notchRect.topLeftRadius
                topRightRadius: notchRect.topRightRadius
                bottomLeftRadius: notchRect.bottomLeftRadius
                bottomRightRadius: notchRect.bottomRightRadius
                color: "transparent"
                opacity: cover.status === Image.Ready ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: Config.animDuration / 2 }
                }

                Image {
                    id: cover
                    anchors.fill: parent
                    source: backdropLoader.artwork
                    sourceSize: Qt.size(144, 144)
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: cover
                    blurEnabled: true
                    blurMax: 64
                    blur: 1
                    saturation: 0.5
                }
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(Colors.background, 0.98) }
                        GradientStop { position: 0.58; color: Qt.alpha(Colors.background, 0.56) }
                        GradientStop { position: 1; color: Qt.alpha(Colors.background, 0.32) }
                    }
                }
            }
        }

        // HoverHandler para detectar hover sin bloquear eventos
        HoverHandler {
            id: notchHoverHandler
            enabled: true

            onHoveredChanged: {
                if (!hovered || notchContainer.closingPanel)
                    notchContainer.hoverBlocked = hovered;
                isHovered = hovered;
                if (stackViewInternal.currentItem && stackViewInternal.currentItem.hasOwnProperty("notchHovered")) {
                    stackViewInternal.currentItem.notchHovered = hovered;
                }
            }
        }

        Item {
            id: stackContainer
            anchors.centerIn: parent
            readonly property int padding: notchContainer.screenNotchOpen ? 32 : 0
            readonly property real targetWidth: (stackViewInternal.currentItem?.implicitWidth ?? 0) + padding
            readonly property real targetHeight: (stackViewInternal.currentItem?.implicitHeight ?? 0) + padding
            readonly property bool followBounds: stackViewInternal.depth === 1
                && !notchContainer.screenNotchOpen && !notchContainer.hasActiveNotifications
            width: followBounds ? notchRect.width : targetWidth
            height: followBounds ? notchRect.height : targetHeight
            clip: true

            // Propiedad para controlar el blur durante las transiciones
            property real transitionBlur: 0.0

            // Aplicar MultiEffect con blur animable
            layer.enabled: Config.performance.blurTransition && transitionBlur > 0.0
            layer.effect: MultiEffect {
                blurEnabled: Config.performance.blurTransition
                blurMax: 64
                blur: Math.min(Math.max(stackContainer.transitionBlur, 0.0), 1.0)
            }

            // Animación simple de blur → nitidez durante transiciones
            PropertyAnimation {
                id: blurTransitionAnimation
                target: stackContainer
                property: "transitionBlur"
                from: 0.24
                to: 0.0
                duration: Config.animDuration
                easing.type: Easing.OutQuart
            }

            StackView {
                id: stackViewInternal
                anchors.fill: parent
                anchors.margins: screenNotchOpen ? 16 : 0
                initialItem: defaultViewComponent

                Component.onCompleted: {
                    isShowingDefault = true;
                    isShowingNotifications = false;
                }

                onBusyChanged: {
                    if (busy) {
                        if (Config.performance.blurTransition && Config.animDuration > 0)
                            blurTransitionAnimation.restart();
                    } else {
                        for (var i = 0; i < depth; i++) {
                            var it = get(i);
                            if (it && it !== currentItem) {
                                it.visible = false;
                            }
                        }
                    }
                }

                onCurrentItemChanged: {
                    for (var i = 0; i < depth; i++) {
                        var it = get(i);
                        if (it && it !== currentItem) {
                            it.visible = false;
                        }
                    }
                    if (currentItem) {
                        currentItem.visible = true;
                        if (currentItem.hasOwnProperty("notchHovered"))
                            currentItem.notchHovered = notchHoverHandler.hovered;
                    }
                }

                // Fade the content independently of the moving window edges.
                pushEnter: EnterTransition {}
                popEnter: EnterTransition {}
                replaceEnter: EnterTransition {}
                pushExit: ExitTransition {}
                popExit: ExitTransition {}
                replaceExit: ExitTransition {}

                component EnterTransition: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Config.animDuration
                        easing.type: Easing.InOutCubic
                    }
                }
                component ExitTransition: Transition {
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: Config.animDuration / 3
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    // Propiedades para mejorar el control del estado de las vistas
    property bool isShowingNotifications: false
    property bool isShowingDefault: false

    // Unified outline canvas (single continuous stroke around silhouette)
    Canvas {
        id: outlineCanvas
        anchors.centerIn: parent
        width: parent.implicitWidth
        height: parent.implicitHeight
        z: 5000
        antialiasing: true
        
        readonly property var borderData: Config.theme.srBg.border
        readonly property int borderWidth: borderData[1]
        readonly property color borderColor: Config.resolveColor(borderData[0])
        
        visible: Config.notchTheme === "default" && borderWidth > 0
        
        onPaint: {
            if (Config.notchTheme !== "default")
                return; // Only draw for default theme
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            
            if (borderWidth <= 0)
                return; // No outline when borderWidth is 0
            
            ctx.strokeStyle = borderColor;
            ctx.lineWidth = borderWidth;
            ctx.lineJoin = "round";
            ctx.lineCap = "round";

            // Offset to move path inward by half the border width
            var offset = borderWidth / 2;
            
            var rTop = Config.roundness > 0 ? Config.roundness + 4 : 0;
            var bl = notchRect.bottomLeftRadius;
            var br = notchRect.bottomRightRadius;
            var wCenter = notchRect.width;
            var yBottom = height - offset;

            ctx.beginPath();
            if (rTop > 0) {
                // Start at top-left, adjusted inward
                ctx.moveTo(offset, offset);
                // Left top corner arc - center at (offset, rTop), radius reduced by offset
                ctx.arc(offset, rTop, rTop - offset, 3 * Math.PI / 2, 2 * Math.PI);
                // This ends at (rTop, rTop)
            } else {
                ctx.moveTo(offset, offset);
                ctx.lineTo(rTop, rTop);
            }
            // Left vertical line down
            ctx.lineTo(rTop, yBottom - bl);
            // Bottom left corner
            if (bl > 0) {
                ctx.arcTo(rTop, yBottom, rTop + bl, yBottom, bl - offset);
            }
            // Bottom horizontal line
            ctx.lineTo(rTop + wCenter - br, yBottom);
            // Bottom right corner
            if (br > 0) {
                ctx.arcTo(rTop + wCenter, yBottom, rTop + wCenter, yBottom - br, br - offset);
            }
            // Right vertical line up
            ctx.lineTo(rTop + wCenter, rTop);
            // Right top corner arc - center at (width - offset, rTop), from 180° to 270°
            if (rTop > 0) {
                ctx.arc(width - offset, rTop, rTop - offset, Math.PI, 3 * Math.PI / 2);
                // This ends at (width - offset - (rTop - offset), offset) = (width - rTop, offset)
            }
            ctx.stroke();
        }

        property var configThemeSrBgBorder: Config.theme?.srBg?.border ?? null
        onConfigThemeSrBgBorderChanged: {
            if (Config.initialLoadComplete && Config.theme) {
                outlineCanvas.requestPaint();
            }
        }

        property var _repaintTriggers: [
            Colors?.primary,
            notchRect?.bottomLeftRadius,
            notchRect?.bottomRightRadius,
            notchRect?.width,
            notchRect?.height,
            notchContainer?.implicitWidth,
            notchContainer?.implicitHeight,
            Config?.notchTheme,
            leftCornerMaskPart?.width,
            rightCornerMaskPart?.width
        ]
        on_RepaintTriggersChanged: outlineCanvas.requestPaint()
    }
}
