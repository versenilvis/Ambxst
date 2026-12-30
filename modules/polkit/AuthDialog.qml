pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../design" as UI
import "../notch" as Notch
import "../design/Symbols.js" as Symbols

UI.Surface {
    id: root

    required property QtObject flow
    readonly property bool waiting: !!flow && flow.isResponseRequired && !flow.isCompleted
    // The prompt changes presentation only. Polkit owns the authentication result.
    readonly property bool fingerPrompt: /^(Place|Swipe|Remove) your .*?(finger|thumb)/i.test(flow?.supplementaryMessage ?? "")
    readonly property bool scanning: fingerPrompt && !waiting && !flow?.isCompleted
    readonly property var identity: flow?.selectedIdentity
    readonly property int margin: UI.Design.inset + UI.Design.gap
    property bool expanded: false
    // Only summarize the exact Howdy action. Preserve every other request verbatim.
    readonly property var removal: flow?.actionId === "org.freedesktop.policykit.exec"
        ? /^Authentication is needed to run '\/usr\/bin\/howdy -U ([\w.-]+) -y remove (\d+)' as the super user$/.exec(flow.message)
        : null
    implicitWidth: 372
    implicitHeight: body.implicitHeight + 2 * margin
    border.color: Qt.alpha(UI.Design.ink, 0.11)

    function reset() {
        field.clear();
        expanded = false;
        messageView.contentY = 0;
        if (waiting)
            field.forceActiveFocus();
    }

    function cancel() {
        field.clear();
        if (flow && !flow.isCompleted)
            flow.cancelAuthenticationRequest();
    }

    function submit() {
        if (!waiting)
            return;
        flow.submit(field.text);
        field.clear();
    }

    onFlowChanged: reset()
    onIdentityChanged: field.clear()
    onWaitingChanged: {
        field.clear();
        if (waiting)
            field.forceActiveFocus();
    }
    Component.onCompleted: reset()
    Keys.onEscapePressed: cancel()

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.margin
        spacing: UI.Design.inset

        RowLayout {
            Layout.fillWidth: true
            spacing: UI.Design.gap
            UI.UiLabel {
                Layout.fillWidth: true
                text: root.identity?.string || root.identity?.displayName || "Polkit"
                color: UI.Design.secondary
            }
            UI.Pill {
                visible: (root.flow?.identities?.length ?? 0) > 1
                text: "Switch"
                hint: "Switch authentication account"
                onClicked: {
                    const choices = root.flow.identities;
                    const index = choices.indexOf(root.identity);
                    field.clear();
                    root.flow.selectedIdentity = choices[(index + 1) % choices.length];
                }
            }
            UI.Pill {
                text: root.expanded ? "Hide details" : "Details"
                flat: true
                foreground: UI.Design.secondary
                pixels: UI.Design.bodySize - 1
                implicitHeight: 28
                Layout.rightMargin: -UI.Design.gap
                onClicked: root.expanded = !root.expanded
            }
        }

        Loader {
            active: root.scanning
            visible: active
            Layout.preferredWidth: 60
            Layout.preferredHeight: 60
            Layout.alignment: Qt.AlignHCenter
            sourceComponent: Item {
                Notch.FaceScan {
                    anchors.centerIn: parent
                    fingerprint: true
                    motion: UI.Design.motion
                    phase: Notch.FaceScan.Scanning
                }
            }
        }
        UI.Glyph {
            visible: !root.scanning
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: -UI.Design.gap
            size: 44
            filled: true
            text: Symbols.lock
            color: UI.Design.accent
        }

        UI.UiLabel {
            Layout.fillWidth: true
            Layout.topMargin: -UI.Design.gap
            horizontalAlignment: Text.AlignHCenter
            text: root.removal ? "Remove saved face" : "Authentication required"
            font.pixelSize: UI.Design.bodySize + 7
            font.weight: Font.Bold
            wrapMode: Text.Wrap
        }

        Flickable {
            id: messageView
            Layout.fillWidth: true
            Layout.topMargin: -UI.Design.gap
            Layout.preferredHeight: Math.min(contentHeight, 155)
            contentHeight: details.implicitHeight
            contentWidth: width
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            onContentHeightChanged: contentY = 0

            Column {
                id: details
                width: messageView.width - (messageView.contentHeight > messageView.height ? 12 : 0)
                spacing: UI.Design.gap

                UI.UiLabel {
                    width: parent.width
                    text: root.removal
                        ? "Howdy needs administrator access to remove face #"
                            + root.removal[2] + " for " + root.removal[1] + "."
                        : root.flow?.message ?? ""
                    horizontalAlignment: Text.AlignHCenter
                    color: UI.Design.secondary
                    font.weight: Font.Normal
                    font.family: UI.Design.bodyFont
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                UI.UiLabel {
                    width: parent.width
                    visible: root.expanded
                    text: (root.removal ? root.flow.message + "\n" : "") + (root.flow?.actionId ?? "")
                    color: UI.Design.secondary
                    font.pixelSize: UI.Design.bodySize - 1
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
            }
        }

        UI.UiLabel {
            Layout.fillWidth: true
            visible: text.length > 0 && !(root.fingerPrompt && root.waiting)
            text: root.scanning ? "Touch the sensor with a saved finger." : root.flow?.supplementaryMessage || (root.flow?.failed ? "Authentication failed. Try again." : "")
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            color: root.flow?.supplementaryIsError || root.flow?.failed ? "#ffaea8" : UI.Design.secondary
        }

        TextField {
            id: field
            objectName: "responseField"
            Layout.fillWidth: true
            implicitHeight: 44
            leftPadding: 14
            rightPadding: 14
            visible: !root.scanning
            enabled: root.waiting
            focus: true
            placeholderText: root.waiting ? root.flow.inputPrompt.trim() || "Password" : "Authenticating…"
            Accessible.name: placeholderText
            font.family: UI.Design.bodyFont
            font.pixelSize: UI.Design.bodySize
            color: UI.Design.ink
            placeholderTextColor: UI.Design.secondary
            selectionColor: UI.Design.accent
            selectedTextColor: UI.Design.surface
            echoMode: root.flow?.responseVisible ? TextInput.Normal : TextInput.Password
            passwordMaskDelay: 0
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            background: Rectangle {
                radius: UI.Design.rowRadius
                color: UI.Design.raised
                border.color: field.activeFocus ? UI.Design.accent : UI.Design.selected
            }
            onAccepted: root.submit()
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: UI.Design.gap
            UI.Pill {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                focus: root.scanning
                text: "Cancel"
                onClicked: root.cancel()
            }
            UI.Pill {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: "Authenticate"
                selected: true
                enabled: root.waiting
                onClicked: root.submit()
            }
        }
    }
}
