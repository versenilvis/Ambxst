pragma ComponentBehavior: Bound

import QtQuick

Canvas {
    required property real progress
    required property color accent
    onAccentChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        const r = width / 2;
        ctx.reset();
        ctx.lineWidth = 2;
        ctx.lineCap = "round";
        ctx.strokeStyle = Qt.alpha(accent, 0.22);
        ctx.beginPath();
        ctx.arc(r, r, r - 1, 0, 2 * Math.PI);
        ctx.stroke();
        ctx.strokeStyle = accent;
        ctx.beginPath();
        ctx.arc(r, r, r - 1, -Math.PI / 2, (progress * 2 - 0.5) * Math.PI);
        ctx.stroke();
    }
    onProgressChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
}
