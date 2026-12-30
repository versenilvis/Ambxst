pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import qs.modules.components
import qs.modules.corners
import qs.modules.design as UI
import qs.modules.notch
import qs.modules.theme
import qs.modules.widgets.dashboard.widgets
import qs.config

// Lock surface UI - shown on each screen when locked
WlSessionLockSurface {
    id: root

    required property LockAuth auth
    required property bool lockActive
    signal authenticated()

    readonly property int scanMotion: Math.max(0, Math.min(130, Config.animDuration))
    readonly property bool canScan: lockActive && startAnim && !auth.blocked && !failLockSecondsLeft

    function switchMethod(retry: bool) {
        if (!canScan || !auth.available)
            return;
        passwordInput.clear();
        passwordInput.forceActiveFocus();
        errorMessage = "";
        if (retry && auth.biometric)
            auth.scan(auth.method);
        else
            auth.cycle();
    }

    Connections {
        target: root.auth
        function onMethodChanged() {
            if (root.auth.biometric)
                passwordInput.clear();
        }
        function onMatched() {
            if (!root.lockActive || root.authenticating || !root.startAnim || root.failLockSecondsLeft > 0)
                return;
            passwordInput.clear();
            if (!root.auth.succeeded) {
                root.auth.succeeded = true;
                root.auth.remember(root.auth.method);
            }
            confirmation.restart();
        }
    }

    Timer {
        id: confirmation
        interval: root.scanMotion * 5
        onTriggered: {
            if (!root.lockActive || !root.auth.succeeded)
                return;
            root.startAnim = false;
            unlockTimer.start();
        }
    }

    property bool startAnim: false
    property bool authenticating: false
    property string errorMessage: ""
    property int failLockSecondsLeft: 0
    property string currentUsername: "user"

    readonly property string defaultWallpaper: decodeURIComponent(Qt.resolvedUrl("../../assets/wallpapers_example/05-ambxst-blobs-purple.png").toString().replace("file://", ""))

    FileView {
        id: wallpaperConfig
        path: Quickshell.dataPath("wallpapers.json")

        JsonAdapter {
            property string currentWall: ""
            property string wallPath: ""
        }
    }

    readonly property string wallpaperSource: {
        const customWall = wallpaperConfig.adapter?.currentWall;
        if (customWall && customWall.length > 0) {
            return customWall;
        }
        return defaultWallpaper;
    }

    color: Colors.background

    // click anywhere to focus password field
    MouseArea {
        anchors.fill: parent
        z: 0
        focus: true
        Keys.forwardTo: [passwordInput]
        Keys.onPressed: event => {
            if (!passwordInput.activeFocus) {
                passwordInput.forceActiveFocus();
            }
        }
        onPressed: passwordInput.forceActiveFocus()
    }

    Image {
        id: lockWallpaper
        anchors.fill: parent
        visible: false
        source: root.wallpaperSource ? ("file://" + root.wallpaperSource) : ""
        sourceSize.width: 480
        sourceSize.height: 300
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        smooth: true
        cache: true
    }

    MultiEffect {
        id: lockWallpaperBlur
        anchors.fill: parent
        z: 0
        visible: root.lockActive
        source: lockWallpaper
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: 1.0

        property real zoomScale: root.startAnim ? 1.08 : 1.0

        transform: Scale {
            origin.x: lockWallpaperBlur.width / 2
            origin.y: lockWallpaperBlur.height / 2
            xScale: lockWallpaperBlur.zoomScale
            yScale: lockWallpaperBlur.zoomScale
        }

        Behavior on zoomScale {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutExpo
            }
        }
    }

    // Overlay for dimming
    Rectangle {
        id: dimOverlay
        anchors.fill: parent
        color: "black"
        opacity: startAnim ? 0.25 : 0
        z: 3

        property real zoomScale: startAnim ? 1.1 : 1.0

        transform: Scale {
            origin.x: dimOverlay.width / 2
            origin.y: dimOverlay.height / 2
            xScale: dimOverlay.zoomScale
            yScale: dimOverlay.zoomScale
        }

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutQuint
            }
        }

        Behavior on zoomScale {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutExpo
            }
        }
    }

    // Clock (center)
    Item {
        id: clockContainer
        anchors.centerIn: parent
        width: clockRow.width
        height: hoursText.height + (hoursText.height * 0.5)
        z: 10

        Row {
            id: clockRow
            spacing: 0
            anchors.top: parent.top

            Text {
                id: hoursText
                text: Qt.formatTime(new Date(), "hh")
                font.family: "League Gothic"
                font.pixelSize: 240
                color: Colors.primaryFixed
                antialiasing: true
                opacity: startAnim ? 1 : 0

                property real slideOffset: startAnim ? 0 : -150

                transform: Translate {
                    y: hoursText.slideOffset
                }

                layer.enabled: true
                layer.effect: BgShadow {}

                Behavior on opacity {
                    enabled: Config.animDuration > 0
                    NumberAnimation {
                        duration: Config.animDuration * 2
                        easing.type: Easing.OutExpo
                    }
                }

                Behavior on slideOffset {
                    enabled: Config.animDuration > 0
                    NumberAnimation {
                        duration: Config.animDuration * 2
                        easing.type: Easing.OutExpo
                    }
                }
            }

            Text {
                id: minutesText
                text: Qt.formatTime(new Date(), "mm")
                font.family: "League Gothic"
                font.pixelSize: 240
                color: Colors.primaryFixedDim
                antialiasing: true
                anchors.verticalCenter: undefined
                anchors.top: hoursText.top
                anchors.topMargin: hoursText.height * 0.5
                opacity: startAnim ? 1 : 0

                property real slideOffset: startAnim ? 0 : 150

                transform: Translate {
                    y: minutesText.slideOffset
                }

                layer.enabled: true
                layer.effect: BgShadow {}

                Behavior on opacity {
                    enabled: Config.animDuration > 0
                    NumberAnimation {
                        duration: Config.animDuration * 2
                        easing.type: Easing.OutExpo
                    }
                }

                Behavior on slideOffset {
                    enabled: Config.animDuration > 0
                    NumberAnimation {
                        duration: Config.animDuration * 2
                        easing.type: Easing.OutExpo
                    }
                }
            }
        }

        Timer {
            interval: 15000
            running: root.lockActive
            repeat: true
            onTriggered: {
                hoursText.text = Qt.formatTime(new Date(), "hh");
                minutesText.text = Qt.formatTime(new Date(), "mm");
            }
        }
    }

    // Music player (slides from left)
    Item {
        id: playerContainer
        z: 10

        property bool isTopPosition: Config.lockscreen.position === "top"

        anchors {
            left: parent.left
            leftMargin: startAnim ? 48 : -(playerContainer.width + 64)
            top: isTopPosition ? parent.top : undefined
            topMargin: isTopPosition ? 48 : 0
            bottom: !isTopPosition ? parent.bottom : undefined
            bottomMargin: !isTopPosition ? 48 : 0
        }
        width: 350
        height: playerContent.height

        opacity: startAnim ? 1 : 0

        Behavior on anchors.leftMargin {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutExpo
            }
        }

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutQuad
            }
        }

        LockPlayer {
            id: playerContent
            lockActive: root.lockActive
            width: parent.width
        }
    }

    // Password input container (slides from top or bottom)
    Item {
        id: passwordContainer
        z: 10

        property bool isTopPosition: Config.lockscreen.position === "top"

        anchors {
            horizontalCenter: parent.horizontalCenter
            top: isTopPosition ? parent.top : undefined
            topMargin: isTopPosition ? (startAnim ? 48 : -80) : 0
            bottom: !isTopPosition ? parent.bottom : undefined
            bottomMargin: !isTopPosition ? (startAnim ? 48 : -80) : 0
        }
        width: 350
        height: 96

        opacity: startAnim ? 1 : 0
        scale: startAnim ? 1 : 0.92

        Behavior on anchors.topMargin {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutExpo
            }
        }

        Behavior on anchors.bottomMargin {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutExpo
            }
        }

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutQuad
            }
        }

        Behavior on scale {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration * 2
                easing.type: Easing.OutBack
                easing.overshoot: 1.2
            }
        }

        // Password input with avatar
        StyledRect {
            id: passwordInputBox
            variant: "bg"
            anchors.centerIn: parent
            property real collapse: root.auth.succeeded ? 1 : 0
            Behavior on collapse {
                enabled: root.lockActive && root.scanMotion > 0
                NumberAnimation { duration: root.scanMotion * 3; easing.type: Easing.OutCubic }
            }
            width: parent.width - (parent.width - height) * collapse
            height: parent.height
            animateRadius: false
            radius: Math.min(height / 2, Config.roundness * 3) * (1 - collapse * 0.5)

            property real shakeOffset: 0
            property bool showError: false

            transform: Translate {
                x: passwordInputBox.shakeOffset
            }

            RowLayout {
                // Clip the field at its natural width while the avatar slides to center.
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 24 - 8 * passwordInputBox.collapse
                width: passwordContainer.width - 48
                height: passwordContainer.height
                spacing: 16

                // Avatar (64x64)
                Rectangle {
                    id: avatarContainer
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    Layout.alignment: Qt.AlignVCenter
                    radius: Config.roundness > 0 ? (height / 2) * (Config.roundness / 16) : 0
                    color: "transparent"

                    Image {
                        id: userAvatar
                        anchors.fill: parent
                        sourceSize.width: 64
                        sourceSize.height: 64
                        source: `file://${Quickshell.env("HOME")}/.face.icon`
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        asynchronous: true
                        visible: !root.auth.biometric && status === Image.Ready

                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                            maskSource: ShaderEffectSource {
                                sourceItem: Rectangle {
                                    width: 64
                                    height: 64
                                    radius: Config.roundness > 0 ? (height / 2) * (Config.roundness / 16) : 0
                                    color: "white"
                                }
                            }
                        }
                    }

                    // Fallback icon if image not found
                    Text {
                        anchors.centerIn: parent
                        text: "👤"
                        font.pixelSize: 32
                        visible: !root.auth.biometric && userAvatar.status !== Image.Ready
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: passwordInputBox.color
                        visible: root.auth.biometric
                        FaceScan {
                            anchors.centerIn: parent
                            fingerprint: root.auth.method === "fingerprint"
                            phase: root.auth.succeeded ? FaceScan.Success
                                : root.auth.failed ? FaceScan.Failure : FaceScan.Scanning
                            motion: root.scanMotion
                        }
                    }

                    AbstractButton {
                        anchors.fill: parent
                        visible: root.auth.available
                        enabled: root.canScan
                        focusPolicy: Qt.NoFocus
                        hoverEnabled: true
                        Accessible.name: root.auth.failed ? "Retry scan" : "Switch unlock method"
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        background: Rectangle {
                            color: "transparent"
                            radius: avatarContainer.radius
                            border.width: parent.hovered ? 2 : 0
                            border.color: Colors.overBackground
                        }
                        onClicked: root.switchMethod(root.auth.failed)
                    }
                }

                // Password field
                StyledRect {
                    id: passwordFieldBg
                    opacity: Math.max(0, 1 - passwordInputBox.collapse * 2)
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    Layout.alignment: Qt.AlignVCenter
                    variant: passwordInputBox.showError ? "error" : "common"
                    radius: Config.roundness > 0 ? (height / 2) * (Config.roundness / 16) : 0

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 12
                        spacing: 8

                        // User icon / Spinner
                        Text {
                            id: userIcon
                            text: root.authenticating ? Icons.spinnerGap : Icons.user
                            font.family: Icons.font
                            font.pixelSize: 24
                            color: passwordFieldBg.item
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignVCenter
                            z: 10
                            rotation: 0

                            Behavior on color {
                                enabled: Config.animDuration > 0
                                ColorAnimation {
                                    duration: Config.animDuration
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Timer {
                                id: spinnerTimer
                                interval: 100
                                repeat: true
                                running: root.authenticating
                                onTriggered: {
                                    userIcon.rotation = (userIcon.rotation + 45) % 360;
                                }
                            }

                            onTextChanged: {
                                if (userIcon.text === Icons.user) {
                                    userIcon.rotation = 0;
                                }
                            }
                        }

                        // Text field
                        TextField {
                            id: passwordInput
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            placeholderText: root.auth.failed ? "Tap to retry"
                                : root.auth.method === "fingerprint" ? "Touch sensor"
                                : root.auth.method === "face" ? "Look at camera" : root.currentUsername
                            placeholderTextColor: Qt.rgba(passwordFieldBg.item.r, passwordFieldBg.item.g, passwordFieldBg.item.b, 0.5)
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(0)
                            color: passwordFieldBg.item
                            background: null
                            echoMode: TextInput.Password
                            verticalAlignment: TextInput.AlignVCenter
                            enabled: !root.authenticating && !root.auth.succeeded
                            Keys.priority: Keys.BeforeItem
                            Keys.onTabPressed: event => {
                                event.accepted = true;
                                root.switchMethod(false);
                            }
                            Keys.onBacktabPressed: event => {
                                event.accepted = true;
                                root.switchMethod(false);
                            }
                            onPreeditTextChanged: if (root.lockActive && preeditText.length) root.auth.typePassword()

                            Behavior on color {
                                enabled: Config.animDuration > 0
                                ColorAnimation {
                                    duration: Config.animDuration
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on placeholderTextColor {
                                enabled: Config.animDuration > 0
                                ColorAnimation {
                                    duration: Config.animDuration
                                    easing.type: Easing.OutQuad
                                }
                            }

                            onTextEdited: if (root.lockActive) root.auth.typePassword()
                            onAccepted: {
                                if (!passwordInput.text.length || root.auth.blocked || !root.startAnim)
                                    return;
                                root.auth.typePassword();
                                root.auth.submitting = true;
                                authPasswordHolder.password = passwordInput.text;
                                passwordInput.text = "";

                                authenticating = true;
                                errorMessage = "";
                                pamAuth.start();
                            }
                        }

                        UI.Pill {
                            visible: root.auth.available
                            enabled: root.canScan
                            focusPolicy: Qt.NoFocus
                            text: "Tab"
                            hint: "Switch unlock method"
                            pixels: UI.Design.bodySize - 2
                            implicitHeight: 28
                            implicitWidth: 42
                            onClicked: root.switchMethod(false)
                        }
                    }
                }
            }

            SequentialAnimation {
                id: wrongPasswordAnim
                ScriptAction {
                    script: {
                        passwordInputBox.showError = true;
                    }
                }
                NumberAnimation {
                    target: passwordInputBox
                    property: "shakeOffset"
                    to: 10
                    duration: 50
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: passwordInputBox
                    property: "shakeOffset"
                    to: -10
                    duration: 100
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: passwordInputBox
                    property: "shakeOffset"
                    to: 10
                    duration: 100
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: passwordInputBox
                    property: "shakeOffset"
                    to: 0
                    duration: 50
                    easing.type: Easing.InOutQuad
                }
                ScriptAction {
                    script: {
                        passwordInput.text = "";
                        authenticating = false;
                        passwordInputBox.showError = false;
                        passwordInput.forceActiveFocus();
                    }
                }
            }
        }
    }

    // Timer to unlock after exit animation
    Timer {
        id: unlockTimer
        interval: Config.animDuration * 2  // Wait for zoom out (1x) + fade out (1x)
        onTriggered: if (root.lockActive && root.auth.locked) root.authenticated()
    }

    // Holder temporal para la contraseña durante autenticación
    QtObject {
        id: authPasswordHolder
        property string password: ""
    }

    // Proceso para verificar tiempo de faillock
    Process {
        id: failLockCheck
        command: ["bash", "-c", `faillock --user '${root.currentUsername}' 2>/dev/null | grep -oP 'left \\K[0-9]+' | head -1`]
        running: false

        stdout: StdioCollector {
            id: failLockCollector

            onStreamFinished: {
                const output = text.trim();
                const seconds = parseInt(output);

                if (!isNaN(seconds) && seconds > 0) {
                    failLockSecondsLeft = seconds;
                    failLockCountdown.start();
                } else {
                    failLockSecondsLeft = 0;
                }
            }
        }
    }

    // Timer para actualizar el countdown de faillock
    Timer {
        id: failLockCountdown
        interval: 1000
        repeat: true
        running: false

        onTriggered: {
            if (failLockSecondsLeft > 0) {
                failLockSecondsLeft--;
            } else {
                stop();
                errorMessage = "";
            }
        }
    }

    // PAM authentication process
    PamContext {
        id: pamAuth
        // Use custom PAM config for lockscreen authentication
        configDirectory: Qt.resolvedUrl("../../config/pam").toString().replace("file://", "")
        config: "password.conf"

        onPamMessage: {
            console.log("PAM Message:", this.message, "Type:", this.messageType, "Required:", this.responseRequired);
            if (this.responseRequired) {
                // pam_unix asks for password, respond with stored password
                this.respond(authPasswordHolder.password);
            }
        }

        onCompleted: result => {
            // Limpiar contraseña
            authPasswordHolder.password = "";

            if (!root.lockActive || !root.authenticating || !root.auth.submitting)
                return;
            if (result === PamResult.Success) {
                root.auth.remember("password");
                // Autenticación exitosa - trigger exit animation
                startAnim = false;

                // Wait for exit animation, then unlock
                unlockTimer.start();

                errorMessage = "";
                authenticating = false;
            } else {
                // error de autenticacion
                root.auth.submitting = false;
                errorMessage = "Authentication failed";
                console.warn("PAM auth failed with result:", result);
                if (Config.animDuration > 0) {
                    wrongPasswordAnim.start();
                } else {
                    passwordInput.text = "";
                    authenticating = false;
                    passwordInput.forceActiveFocus();
                }
            }
        }
    }

    // Screen corners
    RoundCorner {
        id: topLeft
        size: Styling.radius(4)
        anchors.left: parent.left
        anchors.top: parent.top
        corner: RoundCorner.CornerEnum.TopLeft
        z: 100
    }

    RoundCorner {
        id: topRight
        size: Styling.radius(4)
        anchors.right: parent.right
        anchors.top: parent.top
        corner: RoundCorner.CornerEnum.TopRight
        z: 100
    }

    RoundCorner {
        id: bottomLeft
        size: Styling.radius(4)
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        corner: RoundCorner.CornerEnum.BottomLeft
        z: 100
    }

    RoundCorner {
        id: bottomRight
        size: Styling.radius(4)
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        corner: RoundCorner.CornerEnum.BottomRight
        z: 100
    }

    Component.onCompleted: {
        root.currentUsername = Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user";
        startAnim = true;
        passwordInput.forceActiveFocus();
        focusKeepTimer.restart();
    }

    // auto-focus recovery after sleep or monitor wake
    onLockActiveChanged: {
        if (lockActive) {
            hoursText.text = Qt.formatTime(new Date(), "hh");
            minutesText.text = Qt.formatTime(new Date(), "mm");
            startAnim = true;
            passwordInput.forceActiveFocus();
            focusKeepTimer.restart();
        } else {
            confirmation.stop();
            unlockTimer.stop();
            focusKeepTimer.stop();
        }
    }

    Timer {
        id: focusKeepTimer
        interval: 150
        repeat: false
        onTriggered: passwordInput.forceActiveFocus()
    }

    Timer {
        interval: 1000
        running: root.lockActive && !authenticating && !passwordInput.activeFocus
        repeat: true
        onTriggered: passwordInput.forceActiveFocus()
    }

    // pam timeout watchdog
    Timer {
        id: pamTimeoutWatchdog
        interval: 8000
        running: authenticating
        repeat: false
        onTriggered: {
            if (authenticating) {
                console.warn("pam authentication timed out, resetting lock input");
                authenticating = false;
                root.auth.submitting = false;
                if (pamAuth.active)
                    pamAuth.abort();
                errorMessage = "Authentication timed out";
                authPasswordHolder.password = "";
                passwordInput.text = "";
                passwordInput.forceActiveFocus();
            }
        }
    }
}
