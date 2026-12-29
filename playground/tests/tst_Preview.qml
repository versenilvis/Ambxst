pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."

TestCase {
    id: test
    name: "Preview"
    when: windowShown
    width: 440
    height: 482
    visible: true

    Column {
        id: column
        spacing: 14
        DayCard { id: day; styleId: 0; tint: "#eacf73" }
        PlayerCard { id: media; styleId: day.styleId; tint: day.tint }
    }
    function test_interaction_data() {
        return [{tag: "FocusMono", key: 0, tint: "#ffffff"},
                {tag: "JournalMono", key: 1, tint: "#ffffff"},
                {tag: "OrbitMono", key: 2, tint: "#ffffff"},
                {tag: "Focus", key: 0, tint: "#eacf73"},
                {tag: "Journal", key: 1, tint: "#c6baff"},
                {tag: "Orbit", key: 2, tint: "#96d9b4"}];
    }
    function test_interaction(data) {
        day.styleId = data.key;
        day.tint = data.tint;
        day.event = true;
        day.lead = 0;
        day.saved = "";
        media.track = 0;
        media.playing = false;
        media.seconds = 83;
        waitForRendering(column);
        mouseClick(day, 386, 30);
        verify(!day.event);
        mouseClick(day, 366, 207);
        compare(day.payload, day.saved);
        mouseClick(day, 327, 30);
        verify(day.event);
        waitForRendering(day);
        mouseClick(day, 143, 208);
        compare(day.lead, 5);
        const playX = data.key === 2 ? 317 : 220;
        const playY = data.key === 2 ? 165 : 176;
        mouseClick(media, playX, playY);
        verify(media.playing);
        mouseClick(media, playX, playY);
        verify(!media.playing);
        mouseClick(media, playX + (data.key === 2 ? 62 : 78), playY);
        compare(media.track, 1);
        compare(media.seconds, 0);
        mouseClick(media, data.key === 2 ? 312 : 215, [118, 129, 113][data.key]);
        verify(Math.abs(media.ratio - 0.5) < 0.03);
    }
}
