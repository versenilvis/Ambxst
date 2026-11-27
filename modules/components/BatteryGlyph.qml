pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme

Item {
    id: root

    property real size: 16
    property real percentage: 100
    property bool isCharging: false
    property bool showPercentage: true
    property color color: Colors.overBackground
    property color fillColor: color
    property color chargingColor: Colors.green

    readonly property real clampedPct: Math.max(0, Math.min(100, percentage))
    readonly property string pctText: Math.round(clampedPct).toString()

    implicitWidth: Math.round(size * 1.62)
    implicitHeight: Math.round(size * 1.0)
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

        function traceBolt(ctx, cx, cy, bw, bh) {
            ctx.beginPath();
            ctx.moveTo(cx + bw * 0.18, cy - bh * 0.52);
            ctx.lineTo(cx - bw * 0.50, cy + bh * 0.08);
            ctx.lineTo(cx + bw * 0.02, cy + bh * 0.08);
            ctx.lineTo(cx - bw * 0.18, cy + bh * 0.52);
            ctx.lineTo(cx + bw * 0.50, cy - bh * 0.08);
            ctx.lineTo(cx - bw * 0.02, cy - bh * 0.08);
            ctx.closePath();
        }

        onPaint: {
            let ctx = getContext("2d");
            ctx.reset();

            const w = width;
            const h = height;
            const sw = Math.max(1.5, h * 0.13);

            const bx = root.isCharging ? sw * 1.15 : sw / 2;
            const by = root.isCharging ? sw * 1.05 : sw / 2;
            const bw = w - bx - sw / 2;
            const bh = h - by - sw / 2;
            const br = Math.max(2.5, bh * 0.34);

            const rightX = bx + bw;
            const bottomY = by + bh;
            const midY = by + bh / 2;
            const rightGap = Math.max(sw * 1.1, bh * 0.24);

            ctx.strokeStyle = root.color;
            ctx.lineWidth = sw;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            // top-right arc segment down to right-side gap
            const topStartX = root.isCharging ? (bx + bw * 0.44) : (bx + br);
            ctx.beginPath();
            ctx.moveTo(topStartX, by);
            ctx.lineTo(rightX - br, by);
            ctx.arcTo(rightX, by, rightX, by + br, br);
            ctx.lineTo(rightX, midY - rightGap / 2);
            ctx.stroke();

            // bottom-right arc segment around bottom to left side
            ctx.beginPath();
            ctx.moveTo(rightX, midY + rightGap / 2);
            ctx.lineTo(rightX, bottomY - br);
            ctx.arcTo(rightX, bottomY, rightX - br, bottomY, br);
            ctx.lineTo(bx + br, bottomY);
            if (root.isCharging) {
                ctx.arcTo(bx, bottomY, bx, bottomY - br, br);
                ctx.lineTo(bx, Math.min(bottomY - br, by + bh * 0.68));
            } else {
                ctx.arcTo(bx, bottomY, bx, bottomY - br, br);
                ctx.lineTo(bx, by + br);
                ctx.arcTo(bx, by, bx + br, by, br);
            }
            ctx.stroke();

            // inner pill fill
            const pad = sw * 0.75;
            const ix = bx + pad;
            const iy = by + pad;
            const maxIw = Math.max(0, bw - pad * 2);
            const ih = Math.max(0, bh - pad * 2);
            const pct = root.isCharging ? Math.max(28, root.clampedPct) : root.clampedPct;
            const fw = maxIw * (pct / 100);

            if (!root.isCharging && maxIw > 0.5 && ih > 0.5) {
                ctx.save();
                ctx.globalAlpha = 0.20;
                ctx.fillStyle = root.fillColor;
                roundedRectPath(ctx, ix, iy, maxIw, ih, Math.max(1, ih * 0.34));
                ctx.fill();
                ctx.restore();
            }

            if (fw > 0.5 && ih > 0.5) {
                ctx.save();
                if (root.isCharging) {
                    ctx.beginPath();
                    ctx.moveTo(ix + ih * 0.42, iy);
                    ctx.lineTo(ix + maxIw, iy);
                    ctx.lineTo(ix + maxIw, iy + ih);
                    ctx.lineTo(ix, iy + ih);
                    ctx.closePath();
                    ctx.clip();
                } else {
                    roundedRectPath(ctx, ix, iy, maxIw, ih, Math.max(1, ih * 0.34));
                    ctx.clip();
                }
                ctx.fillStyle = root.isCharging ? root.chargingColor : root.fillColor;
                ctx.fillRect(ix, iy, fw, ih);
                ctx.restore();
            }

            // centered % number inside the inner pill when unplugged and showPercentage is enabled
            if (!root.isCharging && root.showPercentage && maxIw > 0.5 && ih > 0.5) {
                const fontSize = Math.max(9, Math.round(ih * (root.clampedPct >= 100 ? 0.78 : 0.88)));
                ctx.font = "900 " + fontSize + "px \"" + Styling.defaultFont + "\"";
                ctx.textAlign = "center";
                ctx.textBaseline = "middle";

                const textX = ix + maxIw / 2 - Math.max(0.5, maxIw * 0.045);
                const textY = iy + ih / 2 + Math.max(0.5, ih * 0.05);

                if (fw < maxIw) {
                    ctx.save();
                    ctx.beginPath();
                    ctx.rect(ix + fw, iy, maxIw - fw, ih);
                    ctx.clip();
                    ctx.fillStyle = root.color;
                    ctx.fillText(root.pctText, textX, textY);
                    ctx.restore();
                }

                if (fw > 0.5) {
                    ctx.save();
                    ctx.beginPath();
                    ctx.rect(ix, iy, fw, ih);
                    ctx.clip();
                    ctx.globalCompositeOperation = "destination-out";
                    ctx.fillStyle = "#000000";
                    ctx.fillText(root.pctText, textX, textY);
                    ctx.restore();
                }
            }

            // top-left lightning bolt + accent dot when charging
            if (root.isCharging) {
                ctx.fillStyle = root.color;
                ctx.beginPath();
                ctx.arc(bx + bw * 0.29, by, sw * 0.52, 0, Math.PI * 2);
                ctx.fill();

                traceBolt(ctx, bx + sw * 0.15, by + bh * 0.24, bh * 0.50, bh * 0.72);
                ctx.fill();
            }
        }

        property var _triggers: [root.clampedPct, root.isCharging, root.showPercentage, root.color, root.fillColor, root.chargingColor, root.width, root.height]
        on_TriggersChanged: canvas.requestPaint()
    }
}
