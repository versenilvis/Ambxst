pragma ComponentBehavior: Bound

import QtQuick

// A visual indicator only. The owner supplies the result and controls dismissal.
Canvas {
    id: root

    enum Phase { Scanning, Success, Failure }
    property bool fingerprint: false
    required property int phase
    required property int motion
    // Supersample thin strokes before the scene graph scales them to the notch.
    readonly property int samples: 2
    implicitWidth: 68 * samples
    implicitHeight: implicitWidth
    scale: 1 / samples
    antialiasing: true
    smooth: true
    readonly property bool scanning: phase === FaceScan.Scanning
    readonly property bool failed: phase === FaceScan.Failure
    Accessible.role: Accessible.Indicator
    Accessible.name: fingerprint
        ? (scanning ? "Scanning fingerprint" : failed ? "Fingerprint not recognized" : "Fingerprint recognized")
        : scanning ? "Scanning face" : failed ? "Face not recognized" : "Face recognized"

    property real sweep: 0
    property real resolve: scanning ? 0 : 1
    onSweepChanged: requestPaint()
    onResolveChanged: requestPaint()
    onFingerprintChanged: requestPaint()
    onPhaseChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    NumberAnimation on sweep {
        running: root.visible && root.scanning && root.motion > 0
        loops: Animation.Infinite
        from: 0
        to: 1
        duration: 1120
    }
    Behavior on resolve {
        enabled: root.visible && root.motion > 0
        NumberAnimation { duration: Math.min(1260, root.motion * 4) }
    }

    // Projected scan rings. Each key holds two radii, rotation, opacity and stroke width.
    readonly property var rings: [
        [[25,25,0,1,3.2], [27,16,0,.45,3], [25,8,-12,.86,3],
         [25,1.4,-102,.46,3], [25,25,-84,.24,3], [25,25,0,1,3.2]],
        [[25,25,0,0,3], [23,22,-8,.15,3], [5,25,26,.86,3],
         [25,25,63,.8,3], [25,19,96,.2,3], [25,25,90,0,3]],
        [[25,25,0,0,2], [27,12,0,.58,2], [26,11,104,1,1.5],
         [26,7,79,1,1.5], [26,22,79,.9,1.7], [25,25,79,0,2]],
        [[25,25,0,0,1], [27,12,0,.24,1.3], [27,15,100,.9,1.6],
         [27,18,79,.9,1.3], [26,22,79,.55,1], [25,25,79,0,1]],
        [[25,25,105,0,1], [27,12,194,.95,1], [27,26,239,.9,1.5],
         [26,16,255,.35,2], [25,24,255,.1,2], [25,25,255,0,2]]
    ]

    function drawRings(ctx, progress, ink) {
        const pos = progress * 5;
        const i = Math.min(4, Math.floor(pos));
        const f = pos - i;
        const mix = (a, b) => a + (b - a) * f;
        ctx.strokeStyle = ink;
        for (const keys of rings) {
            const a = keys[i];
            const b = keys[i + 1];
            const alpha = mix(a[3], b[3]);
            if (alpha <= 0) continue;
            const rx = mix(a[0], b[0]);
            const ry = mix(a[1], b[1]);
            ctx.save();
            ctx.rotate(mix(a[2], b[2]) * Math.PI / 180);
            ctx.globalAlpha = alpha;
            ctx.lineWidth = mix(a[4], b[4]);
            ctx.beginPath();
            ctx.ellipse(-rx, -ry, 2 * rx, 2 * ry);
            ctx.stroke();
            ctx.restore();
        }
    }

    function drawFingerprint(ctx, join, light, ink) {
        // Close the outer ridge into the first ring while the inner ridges recede.
        const gap = 1.01 * (1 - join);
        ctx.save();
        ctx.scale(0.92 + 0.08 * join, 1);
        ctx.lineWidth = 2.5 + 0.7 * join;
        ctx.beginPath();
        ctx.arc(0, 0, 25, Math.PI / 2 + gap, 5 * Math.PI / 2 - gap);
        ctx.strokeStyle = light;
        ctx.stroke();
        ctx.globalAlpha = join;
        ctx.strokeStyle = ink;
        ctx.stroke();
        ctx.restore();

        ctx.save();
        ctx.globalAlpha = 1 - join;
        ctx.lineWidth = 2.55;
        ctx.strokeStyle = light;
        ctx.beginPath();
        ctx.moveTo(-17, 17);
        ctx.bezierCurveTo(-14, 9, -19, 4, -17, -5);
        ctx.moveTo(-15, -10);
        ctx.bezierCurveTo(-6, -27, 17, -20, 17, -2);
        ctx.bezierCurveTo(17, 5, 18, 9, 20, 12);
        ctx.moveTo(-12, 21);
        ctx.bezierCurveTo(-7, 12, -12, 5, -12, -2);
        ctx.bezierCurveTo(-12, -18, 11, -19, 11.5, -3);
        ctx.moveTo(12, 2);
        ctx.quadraticCurveTo(12, 11, 16, 17);
        ctx.moveTo(-6, 24);
        ctx.quadraticCurveTo(-3, 19, -4, 13);
        ctx.moveTo(-5, 8);
        ctx.bezierCurveTo(-13, -11, 6, -14, 6, -2);
        ctx.quadraticCurveTo(6, 12, 11, 21);
        ctx.moveTo(0, -2);
        ctx.bezierCurveTo(0, 6, 5, 17, 0, 25);
        ctx.moveTo(6, 20);
        ctx.lineTo(7, 24);
        ctx.stroke();
        ctx.restore();
    }

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.scale(width / 68, height / 68);
        ctx.translate(34, 34);
        ctx.lineWidth = 3.2;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        const t = resolve;
        const turn = 2 * Math.PI * sweep;
        const pulse = motion > 0 ? Math.sin(turn) : 0;
        const join = 1 - Math.pow(1 - Math.min(1, t / 0.18), 3);
        const ink = failed ? "#ff796f" : "#a6f897";
        const shake = failed ? Math.sin(t * 5 * Math.PI) * (1 - t) * 6 : 0;
        ctx.translate(shake, 0);

        if (join === 1) {
            drawRings(ctx, Math.min(1, (t - 0.18) / 0.52), ink);
        } else {
            const light = ctx.createLinearGradient(0, -25, 0, 25);
            const band = 0.5 - 0.46 * Math.cos(turn);
            light.addColorStop(0, "#73caff");
            light.addColorStop(Math.max(0, band - 0.32), "#75ddf5");
            light.addColorStop(band, "#f2ffff");
            light.addColorStop(Math.min(1, band + 0.32), "#69f2cc");
            light.addColorStop(1, "#60daa2");
            if (fingerprint) {
                drawFingerprint(ctx, join, light, ink);
                return;
            }

            // Each rounded corner becomes a quarter of the same circle.
            const side = 24 + join + pulse * (1 - join);
            const radius = 10 + (side - 10) * join;
            const gap = 12 * (1 - join);
            const edge = side - radius;
            ctx.save();
            ctx.rotate(join * Math.PI / 2);
            ctx.beginPath();
            for (let i = 0; i < 4; ++i) {
                ctx.moveTo(-gap, -side);
                ctx.lineTo(-edge, -side);
                ctx.arc(-edge, -edge, radius, -Math.PI / 2, -Math.PI, true);
                ctx.lineTo(-side, -gap);
                ctx.rotate(Math.PI / 2);
            }
            ctx.strokeStyle = light;
            ctx.stroke();
            ctx.globalAlpha = join;
            ctx.strokeStyle = ink;
            ctx.stroke();
            ctx.restore();

            const face = 1 - join;
            if (face > 0) {
                ctx.save();
                ctx.globalAlpha = face;
                ctx.translate(2 * pulse * face, (band - 0.5) * 3 * face);
                ctx.strokeStyle = light;
                ctx.beginPath();
                for (const x of [-12, 12]) {
                    ctx.moveTo(x, -9);
                    ctx.lineTo(x, -5);
                }
                ctx.moveTo(1, -8);
                ctx.lineTo(1, 0);
                ctx.quadraticCurveTo(1, 3, -2, 3);
                ctx.moveTo(-9, 10);
                ctx.bezierCurveTo(-5, 15, 5, 15, 9, 10);
                ctx.stroke();
                ctx.restore();
            }
        }

        // Trace the short stroke before the longer one, with rounded endpoints.
        const draw = Math.max(0, (t - 0.7) / 0.3);
        if (draw <= 0) return;
        ctx.strokeStyle = ink;
        ctx.lineWidth = 3.5;
        const a = Math.min(1, draw / 0.38);
        const b = Math.max(0, (draw - 0.38) / 0.62);
        ctx.beginPath();
        if (failed) {
            ctx.moveTo(-9, -9);
            ctx.lineTo(-9 + 18 * a, -9 + 18 * a);
            if (b > 0) {
                ctx.moveTo(9, -9);
                ctx.lineTo(9 - 18 * b, -9 + 18 * b);
            }
        } else {
            ctx.moveTo(-12, 0);
            ctx.lineTo(-12 + 8 * a, 8 * a);
            if (b > 0) ctx.lineTo(-4 + 17 * b, 8 - 17 * b);
        }
        ctx.stroke();
    }
}
