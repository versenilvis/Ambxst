import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.modules.design as UI
import qs.modules.theme
import qs.modules.services
import qs.modules.globals
import qs.modules.components
import qs.config

Item {
    id: root

    implicitWidth: hovered && currentNotification?.completionAgent === "Codex" ? 420 : 320
    implicitHeight: mainColumn.implicitHeight

    Behavior on implicitWidth {
        enabled: Config.animDuration > 0
        NumberAnimation {
            duration: Config.animDuration
            easing.type: Easing.OutBack
            easing.overshoot: 1.2
        }
    }

    property var currentNotification: {
        return (Notifications.popupList.length > currentIndex && currentIndex >= 0) ? Notifications.popupList[currentIndex] : (Notifications.popupList.length > 0 ? Notifications.popupList[0] : null);
    }
    function componentFor(message) {
        return message?.completionAgent === "Codex" ? agentComponent : notificationComponent;
    }

    property bool notchHovered: false
    property bool isNavigating: false
    property bool hovered: notchHovered || isNavigating

    // Índice actual para navegación
    property int currentIndex: 0
    // Contador para detectar cuando se añaden nuevas notificaciones
    property int lastNotificationCount: 0
    // Contador para forzar actualización del timestamp (incrementa cada minuto)
    property int timestampUpdateCounter: 0

    // Timer para forzar actualización del timestamp cada minuto
    // Solo corre cuando el componente es visible y hay notificaciones
    Timer {
        id: timestampUpdateTimer
        interval: 60000 // 1 minuto
        repeat: true
        running: root.visible && currentNotification !== null
        triggeredOnStart: false
        onTriggered: {
            // Incrementar contador para forzar re-evaluación del binding del timestamp
            root.timestampUpdateCounter++;
        }
    }

    UI.BannerGesture {
        id: gesture
        anchors.fill: parent
        anchors.leftMargin: -16
        anchors.rightMargin: -16
        anchors.topMargin: -12
        anchors.bottomMargin: -12
        z: 45
        readonly property var message: notificationStack.currentItem?.notification
        visible: !!message && message.completionAgent !== "Codex"
        messageId: message?.id ?? -1
        label: qsTr("Open %1").arg(message?.summary ?? "")
        onOpened: {
            if (!Notifications.openBanner(message))
                GlobalStates.toggleNotifications();
        }
        onDismissed: Notifications.hideBanner(message)
    }

    // Observe navigation without overriding the cursor of the clickable banner.
    WheelHandler {
        target: null
        enabled: Notifications.popupList.length > 1
        onWheel: event => {
            if (event.angleDelta.y > 0)
                root.navigateToPrevious();
            else if (event.angleDelta.y < 0)
                root.navigateToNext();
        }
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: {
            if (!root.currentNotification)
                return;
            if (Notifications.popupList.length > 1) {
                root.isNavigating = true;
                navigationHoverTimer.restart();
            }
            Notifications.discardNotification(root.currentNotification.id);
        }
    }

    // Timer para mantener hover durante navegación
    Timer {
        id: navigationHoverTimer
        interval: Config.animDuration + 50
        repeat: false
        onTriggered: {
            root.isNavigating = false;
        }
    }

    // Funciones de navegación
    function navigateToNext() {
        if (Notifications.popupList.length > 1) {
            root.isNavigating = true;
            navigationHoverTimer.restart();
            const nextIndex = (currentIndex + 1) % Notifications.popupList.length;
            notificationStack.navigateToNotification(nextIndex);
        }
    }

    function navigateToPrevious() {
        if (Notifications.popupList.length > 1) {
            root.isNavigating = true;
            navigationHoverTimer.restart();
            const prevIndex = currentIndex > 0 ? currentIndex - 1 : Notifications.popupList.length - 1;
            notificationStack.navigateToNotification(prevIndex);
        }
    }

    function updateNotificationStack() {
        if (Notifications.popupList.length > 0 && notificationStack) {
            notificationStack.navigateToNotification(currentIndex);
        }
    }

    // Manejo del hover - pausa/reanuda timers de timeout de todas las notificaciones
    onHoveredChanged: {
        if (hovered) {
            // Pausar todos los timers de notificaciones activas
            Notifications.pauseAllTimers();
        } else {
            // Reanudar todos los timers de notificaciones activas
            Notifications.resumeAllTimers();
        }
    }

    // Sincronizar estado cuando el componente cambia de visibilidad
    onVisibleChanged: {
        if (visible && Notifications.popupList.length > 0) {
            // Ajustar índice si está fuera de rango
            if (currentIndex >= Notifications.popupList.length) {
                currentIndex = Math.max(0, Notifications.popupList.length - 1);
            }
            lastNotificationCount = Notifications.popupList.length;
            // Actualizar el stack si es necesario
            if (notificationStack.depth === 0) {
                notificationStack.push(root.componentFor(Notifications.popupList[currentIndex]), {
                    "notification": Notifications.popupList[currentIndex]
                });
            }
        } else if (!visible) {
            // Limpiar el stack cuando se oculta para evitar acumulación
            // Usar clear(StackView.Immediate) para evitar animaciones pendientes
            if (notificationStack.depth > 0) {
                notificationStack.clear(StackView.Immediate);
            }
            // Resetear contadores
            timestampUpdateCounter = 0;
        }
    }

    Column {
        id: mainColumn
        transform: Translate { y: -gesture.lift }
        anchors.fill: parent
        spacing: 0

        // ÁREA DE CONTENIDO CON SCROLL: Combina contenido y botones de acción
        RowLayout {
            id: contentWithScrollArea
            width: parent.width
            implicitHeight: notificationStack.implicitHeight
            height: implicitHeight
            spacing: 8

            // Área principal de notificaciones (StackView)
            Item {
                id: notificationArea
                Layout.fillWidth: true
                Layout.preferredHeight: notificationStack.implicitHeight

                StackView {
                    id: notificationStack
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    implicitHeight: currentItem ? currentItem.implicitHeight : 0
                    height: implicitHeight
                    clip: true

                    // Crear componente inicial
                    Component.onCompleted: {
                        if (Notifications.popupList.length > 0) {
                            push(root.componentFor(Notifications.popupList[0]), {
                                "notification": Notifications.popupList[0]
                            });
                        }
                    }

                    // Función para navegar a una notificación específica
                    function navigateToNotification(index, forceDirection = null) {
                        if (index >= 0 && index < Notifications.popupList.length) {
                            const newNotification = Notifications.popupList[index];
                            const currentItem = notificationStack.currentItem;

                            if (newNotification.replacesPopupId && currentItem?.notification?.id === newNotification.replacesPopupId) {
                                currentItem.notification = newNotification;
                                return;
                            }
                            if (!currentItem || !currentItem.notification || currentItem.notification.id !== newNotification.id) {

                                // Determinar dirección de la transición
                                let direction;
                                if (forceDirection !== null) {
                                    direction = forceDirection;
                                } else {
                                    direction = index > root.currentIndex ? StackView.PushTransition : StackView.PopTransition;
                                }

                                // Usar replace para evitar acumulación en el stack
                                replace(root.componentFor(newNotification), {
                                    "notification": newNotification
                                }, direction);

                                root.currentIndex = index;
                            }
                        }
                    }

                    // update when notifications list changes
                    // only active when component is visible to avoid duplicate work
                    property var notifPopupList: root.visible ? Notifications.popupList : []
                    onNotifPopupListChanged: {
                        if (Notifications.popupList.length === 0) {
                            notificationStack.clear();
                            root.currentIndex = 0;
                            root.lastNotificationCount = 0;
                            return;
                        }

                        // Si no hay items en el stack, añadir la primera notificación
                        if (notificationStack.depth === 0) {
                            notificationStack.push(root.componentFor(Notifications.popupList[0]), {
                                "notification": Notifications.popupList[0]
                            });
                            root.currentIndex = 0;
                            root.lastNotificationCount = Notifications.popupList.length;
                            return;
                        }

                        // Detectar nueva notificación: si la lista creció, ir a la más reciente (última)
                        // Solo si no hay hover para no interrumpir la interacción del usuario
                        if (Notifications.popupList.length > root.lastNotificationCount && !root.hovered) {
                            const newIndex = Notifications.popupList.length - 1;
                            root.currentIndex = newIndex;
                            notificationStack.navigateToNotification(newIndex, StackView.PushTransition);
                            root.lastNotificationCount = Notifications.popupList.length;
                            return;
                        }

                        // Actualizar el contador
                        root.lastNotificationCount = Notifications.popupList.length;

                        // Manejar eliminación de notificaciones
                        // Obtener la notificación actual antes del ajuste
                        const currentNotificationId = notificationStack.currentItem?.notification?.id;
                        const oldIndex = root.currentIndex;

                        // Ajustar el índice si es necesario
                        if (root.currentIndex >= Notifications.popupList.length) {
                            root.currentIndex = Math.max(0, Notifications.popupList.length - 1);
                        }

                        // Determinar si una notificación fue eliminada y calcular la dirección apropiada
                        const newNotification = Notifications.popupList[root.currentIndex];
                        let forceDirection = null;

                        // Si la notificación actual cambió, significa que se eliminó una
                        if (currentNotificationId && newNotification && currentNotificationId !== newNotification.id) {
                            // Si estábamos viendo una notificación posterior y now vemos una anterior,
                            // significa que se eliminó una notificación antes de la actual -> transición hacia abajo
                            if (oldIndex > 0 && root.currentIndex < oldIndex) {
                                forceDirection = StackView.PopTransition; // Aparece desde arriba (hacia abajo)
                            } else
                            // Si se eliminó la notificación actual y vamos a la siguiente
                            if (root.currentIndex === oldIndex) {
                                forceDirection = StackView.PushTransition; // Aparece desde abajo (hacia arriba)
                            }
                        }

                        // Navegar a la notificación actual con la dirección calculada
                        notificationStack.navigateToNotification(root.currentIndex, forceDirection);
                    }

                    // Transiciones verticales - igual que el launcher
                    pushEnter: Transition {
                        PropertyAnimation {
                            property: "y"
                            from: notificationStack.height
                            to: 0
                            duration: Config.animDuration
                            easing.type: Easing.OutCubic
                        }
                        PropertyAnimation {
                            property: "opacity"
                            from: 0
                            to: 1
                            duration: Config.animDuration
                            easing.type: Easing.OutQuart
                        }
                    }

                    pushExit: Transition {
                        PropertyAnimation {
                            property: "y"
                            from: 0
                            to: -notificationStack.height
                            duration: Config.animDuration
                            easing.type: Easing.OutCubic
                        }
                        PropertyAnimation {
                            property: "opacity"
                            from: 1
                            to: 0
                            duration: Config.animDuration
                            easing.type: Easing.OutQuart
                        }
                    }

                    popEnter: Transition {
                        PropertyAnimation {
                            property: "y"
                            from: -notificationStack.height
                            to: 0
                            duration: Config.animDuration
                            easing.type: Easing.OutCubic
                        }
                        PropertyAnimation {
                            property: "opacity"
                            from: 0
                            to: 1
                            duration: Config.animDuration
                            easing.type: Easing.OutQuart
                        }
                    }

                    popExit: Transition {
                        PropertyAnimation {
                            property: "y"
                            from: 0
                            to: notificationStack.height
                            duration: Config.animDuration
                            easing.type: Easing.OutCubic
                        }
                        PropertyAnimation {
                            property: "opacity"
                            from: 1
                            to: 0
                            duration: Config.animDuration
                            easing.type: Easing.OutQuart
                        }
                    }
                }

                Component {
                    id: agentComponent

                    AgentNotification {
                        width: notificationStack.width
                        height: implicitHeight
                    }
                }

                Component {
                    id: notificationComponent

                    NotchMessage {
                        width: notificationStack.width
                        height: implicitHeight
                        expanded: root.hovered
                        timeRevision: root.timestampUpdateCounter
                    }
                }
            }

            // Indicadores de navegación (solo visible con múltiples notificaciones)
            Item {
                id: pageIndicators
                Layout.preferredWidth: (Notifications.popupList.length > 1) ? 8 : 0
                Layout.preferredHeight: 32
                Layout.alignment: Qt.AlignVCenter
                visible: Notifications.popupList.length > 1
                clip: true

                Behavior on Layout.preferredWidth {
                    enabled: Config.animDuration > 0
                    NumberAnimation {
                        duration: Config.animDuration
                        easing.type: Easing.OutQuart
                    }
                }

                Column {
                    id: dotsColumn
                    width: parent.width
                    spacing: 4

                    // Posición Y animada para el efecto de scroll
                    y: {
                        if (Notifications.popupList.length <= 3)
                            return 0;

                        const totalNotifications = Notifications.popupList.length;
                        const dotHeight = 8 + 4; // altura del punto + spacing
                        const maxY = -(totalNotifications - 3) * dotHeight;
                        const currentIndex = root.currentIndex;

                        // Calcular posición basada en el índice actual
                        let targetY = 0;
                        if (currentIndex >= 1 && currentIndex < totalNotifications - 1) {
                            // Centrar en el punto actual (mantener en posición media)
                            targetY = -(currentIndex - 1) * dotHeight;
                        } else if (currentIndex >= totalNotifications - 1) {
                            // Al final, mostrar los últimos 3
                            targetY = maxY;
                        }

                        return Math.max(maxY, Math.min(0, targetY));
                    }

                    Behavior on y {
                        enabled: Config.animDuration > 0
                        NumberAnimation {
                            duration: Config.animDuration
                            easing.type: Easing.OutCubic
                        }
                    }

                    Repeater {
                        model: Notifications.popupList.length

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            property bool isCritical: Notifications.popupList[index] && Notifications.popupList[index].urgency == NotificationUrgency.Critical
                            color: isCritical ? Colors.criticalRed : (index === root.currentIndex ? Styling.srItem("overprimary") : Colors.surfaceBright)

                            Behavior on color {
                                enabled: Config.animDuration > 0
                                ColorAnimation {
                                    duration: Config.animDuration
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // Animación de escala para el punto activo
                            scale: index === root.currentIndex ? 1.0 : 0.5

                            Behavior on scale {
                                enabled: Config.animDuration > 0
                                NumberAnimation {
                                    duration: Config.animDuration
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    function processNotificationBody(body, appName) {
        if (!body)
            return "";

        let processedBody = body;

        // clean up leading html links and domains
        const lines = body.split(/\n+/);
        if (lines.length > 1 && (lines[0].trim().startsWith('<a') || lines[0].trim().startsWith('http://') || lines[0].trim().startsWith('https://'))) {
            processedBody = lines.slice(1).join('\n');
        } else if (appName) {
            const lowerApp = appName.toLowerCase();
            const browsers = ["brave", "chrome", "chromium", "vivaldi", "opera", "edge", "helium", "zen", "firefox"];

            if (browsers.some(name => lowerApp.includes(name))) {
                if (lines.length > 1 && lines[0].trim().startsWith('<a')) {
                    processedBody = lines.slice(1).join('\n');
                }
            }
        }

        return processedBody;
    }
}
