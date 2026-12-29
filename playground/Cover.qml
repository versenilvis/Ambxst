pragma ComponentBehavior: Bound
import QtQuick

Canvas {
    id: art
    required property int track
    required property bool round
    required property bool mono
    onMonoChanged: requestPaint()
    onTrackChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onRoundChanged: requestPaint()
    onPaint: {
        const c = getContext("2d");
        c.reset();
        c.scale(width / 100, height / 100);
        c.beginPath();
        if (round) c.arc(50, 50, 50, 0, 2 * Math.PI);
        else c.roundedRect(0, 0, 100, 100, 17, 17);
        c.clip();
        const palette = mono ? ["#353535", "#b0b0b0", "#fafafa", "#777777", "#3d3d3d", "#171717"] : [
            ["#42275d", "#ff9572", "#ffe4a5", "#bd5263", "#572653", "#231734"],
            ["#20194e", "#9ebafe", "#e6faff", "#6966c3", "#434189", "#181942"],
            ["#0e434e", "#9ce4cc", "#faf8ba", "#509482", "#154b4c", "#112d32"]
        ][track];
        const sky = c.createLinearGradient(0, 0, 0, 78);
        sky.addColorStop(0, palette[0]);
        sky.addColorStop(0.75, palette[1]);
        sky.addColorStop(1, palette[2]);
        c.fillStyle = sky;
        c.fillRect(0, 0, 100, 100);
        c.fillStyle = palette[2];
        c.beginPath();
        c.arc(62, 41, 16, 0, 2 * Math.PI);
        c.fill();
        for (let i = 0; i < 3; ++i) {
            c.fillStyle = palette[3+i];
            c.beginPath();
            c.moveTo(0, 100);
            for (let x = 0; x <= 100; ++x) {
                const t = x + i * 35 + track * 10;
                c.lineTo(x, 51 + 15*i + 8*Math.sin(t/13) + 2*Math.cos(t/4) + Math.sin(t));
            }
            c.lineTo(100, 100);
            c.fill();
        }
    }
}
