pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme

Item {
    id: root

    property real size: 18
    property real percentage: 100
    property bool isCharging: false
    property color color: Colors.overBackground
    property color fillColor: color

    readonly property real clampedPct: Math.max(0, Math.min(100, percentage))

    implicitWidth: Math.round(size * 0.64)
    implicitHeight: Math.round(size)
    width: implicitWidth
    height: implicitHeight

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        function roundedRectPath(ctx, x, y, w, h, r) {
            const rad = Math.min(r, w / 2, h / 2);
            ctx.beginPath();
            ctx.moveTo(x + rad, y);
            ctx.lineTo(x + w - rad, y);
            ctx.arcTo(x + w, y, x + w, y + rad, rad);
            ctx.lineTo(x + w, y + h - rad);
            ctx.arcTo(x + w, y + h, x + w - rad, y + h, rad);
            ctx.lineTo(x + rad, y + h);
            ctx.arcTo(x, y + h, x, y + h - rad, rad);
            ctx.lineTo(x, y + rad);
            ctx.arcTo(x, y, x + rad, y, rad);
            ctx.closePath();
        }

        onPaint: {
            let ctx = getContext("2d");
            ctx.reset();

            const w = width;
            const h = height;
            const sw = Math.max(1.5, w * 0.14);
            const nubH = Math.max(2, h * 0.1);
            const nubGap = Math.max(0.8, sw * 0.35);

            const bx = sw / 2;
            const by = nubH + nubGap + sw / 2;
            const bw = w - sw;
            const bh = h - nubH - nubGap - sw;
            const br = Math.max(2, bw * 0.26);

            // top terminal nub
            const nubW = bw * 0.44;
            const nubX = (w - nubW) / 2;
            ctx.fillStyle = root.color;
            roundedRectPath(ctx, nubX, 0, nubW, nubH, nubH / 2);
            ctx.fill();

            // outer battery shell
            ctx.strokeStyle = root.color;
            ctx.lineWidth = sw;
            roundedRectPath(ctx, bx, by, bw, bh, br);
            ctx.stroke();

            if (root.isCharging) {
                // crisp white lightning bolt inside intact shell while charging
                const cx = w / 2;
                const cy = by + bh / 2;
                const boltW = bw * 0.48;
                const boltH = bh * 0.58;

                ctx.fillStyle = root.fillColor;
                ctx.beginPath();
                ctx.moveTo(cx + boltW * 0.14, cy - boltH * 0.5);
                ctx.lineTo(cx - boltW * 0.44, cy + boltH * 0.04);
                ctx.lineTo(cx + boltW * 0.04, cy + boltH * 0.04);
                ctx.lineTo(cx - boltW * 0.14, cy + boltH * 0.5);
                ctx.lineTo(cx + boltW * 0.44, cy - boltH * 0.04);
                ctx.lineTo(cx - boltW * 0.04, cy - boltH * 0.04);
                ctx.closePath();
                ctx.fill();
            } else if (root.clampedPct > 0) {
                // bottom-to-top fill proportional to percentage when unplugged
                const pad = sw * 1.15;
                const ix = bx + pad;
                const iy = by + pad;
                const iw = Math.max(0, bw - pad * 2);
                const maxIh = Math.max(0, bh - pad * 2);
                const fh = maxIh * (root.clampedPct / 100);

                if (iw > 0.5 && fh > 0.5) {
                    ctx.save();
                    roundedRectPath(ctx, ix, iy, iw, maxIh, Math.max(1, br - pad * 0.7));
                    ctx.clip();
                    ctx.fillStyle = root.fillColor;
                    ctx.fillRect(ix, iy + (maxIh - fh), iw, fh);
                    ctx.restore();
                }
            }
        }

        property var _triggers: [root.clampedPct, root.isCharging, root.color, root.fillColor, root.width, root.height]
        on_TriggersChanged: canvas.requestPaint()
    }
}
