pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme

Item {
    id: root

    property real size: 16
    property real strength: 100
    property bool connected: true
    property bool enabled: true
    property color color: Colors.overBackground

    readonly property real clampedStrength: Math.max(0, Math.min(100, strength))

    implicitWidth: Math.round(size * 1.15)
    implicitHeight: Math.round(size)
    width: implicitWidth
    height: implicitHeight

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        function drawFan(ctx, apexX, apexY, r, halfAngleRad, tipRound) {
            const leftAngle = -Math.PI / 2 - halfAngleRad;
            const rightAngle = -Math.PI / 2 + halfAngleRad;
            const lx = apexX + Math.cos(leftAngle) * r;
            const ly = apexY + Math.sin(leftAngle) * r;
            const rx = apexX + Math.cos(rightAngle) * r;
            const ry = apexY + Math.sin(rightAngle) * r;

            // slightly rounded bottom tip via quadratic curve near apex
            const tipOffset = Math.min(tipRound, r * 0.25);
            const tlx = apexX + Math.cos(leftAngle) * tipOffset;
            const tly = apexY + Math.sin(leftAngle) * tipOffset;
            const trx = apexX + Math.cos(rightAngle) * tipOffset;
            const try_ = apexY + Math.sin(rightAngle) * tipOffset;

            ctx.beginPath();
            ctx.moveTo(tlx, tly);
            ctx.lineTo(lx, ly);
            ctx.arc(apexX, apexY, r, leftAngle, rightAngle, false);
            ctx.lineTo(trx, try_);
            ctx.quadraticCurveTo(apexX, apexY, tlx, tly);
            ctx.closePath();
        }

        onPaint: {
            let ctx = getContext("2d");
            ctx.reset();

            const w = width;
            const h = height;
            const halfAngle = 44 * Math.PI / 180;
            const maxR = Math.min(h * 0.92, (w * 0.48) / Math.sin(halfAngle));
            const apexX = w / 2;
            const apexY = (h + maxR) / 2 - maxR * 0.08;
            const tipRound = Math.max(2, maxR * 0.16);

            // base dimmed fan silhouette
            ctx.save();
            ctx.globalAlpha = root.enabled ? 0.24 : 0.20;
            ctx.fillStyle = root.color;
            drawFan(ctx, apexX, apexY, maxR, halfAngle, tipRound);
            ctx.fill();
            ctx.restore();

            // active filled fan proportional to signal strength
            if (root.enabled && root.connected) {
                const ratio = root.clampedStrength >= 75
                    ? 1.0
                    : Math.max(0.32, 0.32 + (root.clampedStrength / 75) * 0.68);
                const activeR = maxR * ratio;

                ctx.save();
                ctx.fillStyle = root.color;
                drawFan(ctx, apexX, apexY, activeR, halfAngle, Math.min(tipRound, activeR * 0.22));
                ctx.fill();
                ctx.restore();
            } else if (!root.enabled) {
                // subtle diagonal slash when wifi is disabled
                ctx.save();
                ctx.strokeStyle = root.color;
                ctx.lineWidth = Math.max(1.5, h * 0.12);
                ctx.lineCap = "round";
                ctx.beginPath();
                ctx.moveTo(w * 0.18, h * 0.18);
                ctx.lineTo(w * 0.82, h * 0.82);
                ctx.stroke();
                ctx.restore();
            }
        }

        property var _triggers: [root.clampedStrength, root.connected, root.enabled, root.color, root.width, root.height]
        on_TriggersChanged: canvas.requestPaint()
    }
}
