pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../modules/polkit"

TestCase {
    id: test
    name: "PolkitDialog"
    visible: true
    when: windowShown

    QtObject {
        id: request
        property string message: "Authentication is needed to run '/usr/bin/howdy -U verse -y remove 0' as the super user"
        property string actionId: "org.freedesktop.policykit.exec"
        property var identities: [{string: "verse"}, {string: "admin"}]
        property var selectedIdentity: identities[0]
        property bool isResponseRequired: true
        property bool isCompleted: false
        property bool failed: false
        property bool responseVisible: false
        property string inputPrompt: "Password:"
        property string supplementaryMessage: ""
        property bool supplementaryIsError: false
        property int submissions: 0
        property bool cancelled: false
        function submit(value) {
            submissions++;
            isResponseRequired = false;
        }
        function cancelAuthenticationRequest() { cancelled = true; }
    }

    AuthDialog { id: dialog; flow: request }

    function init() {
        request.selectedIdentity = request.identities[0];
        request.isResponseRequired = true;
        request.cancelled = false;
        request.submissions = 0;
        request.failed = false;
        request.supplementaryMessage = "";
        dialog.reset();
    }

    function test_exact_action_only() {
        const original = request.message;
        compare(dialog.removal[1], "verse");
        compare(dialog.removal[2], "0");
        request.message = original.replace("remove 0", "remove 0 --extra");
        verify(!dialog.removal);
        request.message = original;
        request.actionId = "other.action";
        verify(!dialog.removal);
        request.actionId = "org.freedesktop.policykit.exec";
    }

    function test_fingerprint_fallback() {
        request.isResponseRequired = false;
        request.supplementaryMessage = "Place your right index finger on the reader";
        verify(dialog.scanning);
        dialog.submit();
        compare(request.submissions, 0);
        request.isResponseRequired = true;
        verify(!dialog.scanning);
        verify(findChild(dialog, "responseField").enabled);
    }

    function test_retry() {
        const field = findChild(dialog, "responseField");
        compare(field.echoMode, TextInput.Password);
        field.text = "sample";
        dialog.submit();
        dialog.submit();
        compare(request.submissions, 1);
        compare(field.text, "");
        request.failed = true;
        request.isResponseRequired = true;
        verify(field.enabled);
        compare(field.text, "");
    }

    function test_change_and_cancel() {
        const field = findChild(dialog, "responseField");
        field.text = "sample";
        request.selectedIdentity = request.identities[1];
        compare(field.text, "");
        field.text = "sample";
        field.forceActiveFocus();
        keyClick(Qt.Key_Escape);
        verify(request.cancelled);
        compare(field.text, "");
        compare(request.submissions, 0);
    }
}
