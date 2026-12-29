pragma ComponentBehavior: Bound

import QtQuick

WheelHandler {
    id: wheel

    required property Flickable view
    target: null
    acceptedDevices: PointerDevice.Mouse
    enabled: view.interactive && view.contentHeight > view.height
    readonly property var hints: Qt.styleHints
    readonly property real step: hints.wheelScrollLines * 48

    onWheel: event => {
        if (event.pixelDelta.y || !event.angleDelta.y || event.modifiers !== Qt.NoModifier) {
            event.accepted = false;
            return;
        }

        // Apply mouse detents immediately, including fractional high-resolution steps.
        view.cancelFlick();
        const next = view.contentY - event.angleDelta.y / 120 * step;
        view.contentY = Math.max(view.originY, Math.min(next,
            view.originY + view.contentHeight - view.height));
    }
}
