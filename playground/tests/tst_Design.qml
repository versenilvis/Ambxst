pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../design"
import "../design/Symbols.js" as Symbols

TestCase {
    id: test
    name: "Design"
    width: 440
    height: 260
    visible: true
    when: windowShown

    Column {
        Glyph { id: icon; text: Symbols.mouse }
        Segments {
            id: tabs
            labels: ["All", "Links", "Images"]
            current: 0
            cell: 100
            onChosen: index => current = index
        }
        SearchField { id: query; placeholder: "Search" }
        ResultRow { id: row; text: "Result"; current: true; detail: "Subtitle" }
        ProgressRing { id: ring; width: 36; tint: "white"; progress: 0 }
    }

    function cleanup() {
        Design.motion = 300;
        Design.bodySize = 14;
    }
    Component {
        id: directEntry
        Segments {
            labels: ["Media", "Pomodoro", "Hydration"]
            current: 2
        }
    }

    function test_segments_direct_entry() {
        const selector = createTemporaryObject(directEntry, test);
        verify(selector !== null);
        tryVerify(() => selector.active instanceof Pill);
        compare((selector.active as Pill).text, "Hydration");
        verify(selector.active.width > 0);
    }

    function test_segments_first_frame() {
        const selector = createTemporaryObject(directEntry, test, {
            labels: ["All", "Links", "Color", "Image"], current: 0, cell: 0
        });
        verify(selector !== null);
        selector.cell = 71; // The sidebar receives its width after creation.
        const highlight = selector.children[0];
        compare(highlight.x, 3);
        compare(highlight.width, 71);
        selector.cell = 64;
        compare(highlight.width, 64);
    }

    function test_segments_filled_icons() {
        const selector = createTemporaryObject(directEntry, test, {
            current: 0, icons: [Symbols.play, Symbols.clock, Symbols.bell]
        });
        tryVerify(() => selector.active instanceof Pill);
        const media = selector.active as Pill;
        compare(media.glyph, Symbols.play);
        verify(!media.filled);
        selector.filledIcons = true;
        verify(media.filled);
        selector.current = 1;
        verify((selector.active as Pill).filled);
        verify(media.filled);
    }

    function test_segments_preserve_search_focus() {
        tabs.buttonFocus = Qt.NoFocus;
        query.forceActiveFocus();
        verify(tabs.active !== null);
        compare((tabs.active as Pill).text, "All");
        mouseClick(tabs, 145, 18);
        compare((tabs.active as Pill).text, "Links");
        verify(query.activeFocus);
        tabs.current = 0;
        tabs.buttonFocus = Qt.StrongFocus;
    }

    function test_theme() {
        Design.bodySize = 18;
        compare(tabs.pixels, 17);
        Design.motion = 0;
        compare(Design.slideMs, 0);
        compare(Design.feedbackMs, 0);
        mouseClick(tabs, 244, 18);
        compare(tabs.current, 2);
        mouseClick(tabs, 56, 18);
        compare(tabs.current, 0);
        tabs.current = -1;
        compare(tabs.active, null);
        tabs.current = 0;
    }
    function test_artwork() {
        compare(icon.custom, "mouse");
        tryVerify(() => icon.hasArtwork);
        icon.text = Symbols.play;
        compare(icon.custom, "");
        verify(!icon.hasArtwork);
        icon.text = Symbols.mouse;
    }
    function test_plain_text() {
        row.text = "<b>Clipboard</b>";
        compare(row.Accessible.name, row.text);
        query.text = "sample";
        mouseClick(query, query.width - 18, 18);
        compare(query.text, "");
        verify(query.activeFocus);
    }
    function test_progress() {
        ring.progress = -1;
        compare(ring.fraction, 0);
        ring.progress = 1.5;
        compare(ring.fraction, 1);
        ring.progress = 0.42;
        compare(ring.fraction, 0.42);
    }
}
