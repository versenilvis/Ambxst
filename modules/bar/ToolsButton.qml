import QtQuick
import qs.modules.components
import qs.modules.theme
import qs.modules.globals
import qs.modules.services

ToggleButton {
    id: toolsButton
    buttonIcon: Qt.resolvedUrl("../../assets/icons/streamline/camera.svg").toString().replace("file://", "")
    iconFullTint: true
    iconSize: 16
    tooltipText: "Screenshot"
    onToggle: function () {
        if (!GlobalStates.screenshotToolVisible) {
            GlobalStates.screenshotCaptureMode = "region";
        }
        GlobalStates.screenshotToolVisible = !GlobalStates.screenshotToolVisible;
    }
}
