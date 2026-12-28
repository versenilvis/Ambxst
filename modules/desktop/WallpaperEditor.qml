pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.modules.components
import qs.modules.notch
import qs.modules.theme
import qs.config

PanelWindow {
    id: root

    required property Item desktopContent
    signal dismissed()
    property bool cleanPreview: false
    property string mode: WallpaperSettings.mode
    readonly property int zoom: Math.round(25 + sizeSlider.value * 275)
    readonly property bool selected: preview.source.toString().length > 0
    readonly property bool ready: selected && preview.status === Image.Ready
    readonly property bool bottomDock: Config.dock.enabled && Config.dock.theme !== "integrated"
        && Config.dock.position === "bottom" && Config.bar.position !== "bottom"
    readonly property int bottomInset: bottomDock
        ? Config.dock.height + (Config.dock.theme === "floating" ? Config.dock.margin : 0)
        : Config.bar.position === "bottom" ? Config.bar.height ?? 44 : 0

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ambxst-wallpaper-editor"
    WlrLayershell.keyboardFocus: picker.running || !selected ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    mask: Region { item: picker.running || !root.selected ? null : root.contentItem }
    color: "transparent"

    Connections {
        target: WallpaperSettings
        function onApplied() { root.dismissed(); }
    }

    Process {
        id: picker
        running: true
        command: ["python3", "-B", Quickshell.shellDir + "/scripts/choose_wallpaper.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                const uri = text.trim();
                if (uri) preview.source = uri;
                else if (!root.selected) root.dismissed();
            }
        }
    }

    // Move the same image above the shell for an unobstructed preview.
    WallpaperImage {
        id: preview
        parent: root.cleanPreview ? root.contentItem : root.desktopContent
        anchors.fill: parent
        z: -1
        visible: root.ready
        source: ""
        mode: root.mode
        zoom: root.zoom
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.selected && !picker.running && !WallpaperSettings.pending
        autoRepeat: false
        onActivated: {
            if (root.cleanPreview) root.cleanPreview = false;
            else root.dismissed();
        }
    }

    MouseArea {
        anchors.fill: parent
        focus: true
        acceptedButtons: Qt.AllButtons
        cursorShape: root.cleanPreview ? Qt.BlankCursor : Qt.ArrowCursor
        onClicked: root.cleanPreview = false
        Keys.onSpacePressed: event => {
            if (!event.isAutoRepeat && root.ready) root.cleanPreview = !root.cleanPreview;
        }
    }

    Rectangle {
        id: toolbar

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bottomInset + 16
        visible: root.selected && !root.cleanPreview && !picker.running
        enabled: !WallpaperSettings.pending
        width: Math.min(parent.width - 24, 820)
        height: controls.implicitHeight + 16
        radius: height / 2
        color: Colors.background
        border.color: Qt.alpha(Colors.overBackground, 0.14)

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            padding: 8
            text: WallpaperSettings.error || (preview.status === Image.Error ? "Cannot load image" : "")
            visible: text.length > 0
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            color: Colors.overBackground
            Rectangle {
                z: -1
                anchors.fill: parent
                color: Colors.background
                radius: Styling.radius(2)
            }
        }

        RowLayout {
            id: controls
            anchors.centerIn: parent
            width: parent.width - 16
            spacing: 4
            NotchAction {
                glyph: Icons.folder
                hint: "Choose another image"
                onClicked: picker.running = true
            }
            Repeater {
                model: WallpaperSettings.modes
                NotchAction {
                    required property string modelData
                    glyph: ""
                    text: modelData
                    active: root.mode === modelData
                    onClicked: root.mode = modelData
                }
            }

            StyledSlider {
                id: sizeSlider
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 6
                Layout.preferredHeight: 28
                value: (WallpaperSettings.zoom - 25) / 275
                progressColor: Colors.primary
                tooltipText: root.zoom + "%"
                smoothDrag: false
            }
            NotchAction {
                glyph: Icons.sync
                text: root.zoom + "%"
                hint: "Reset size to 100%"
                Layout.preferredWidth: 76
                onClicked: sizeSlider.value = 75 / 275
            }
            NotchAction {
                glyph: Icons.fullScreenshot
                text: toolbar.width > 720 ? "Preview" : ""
                hint: "Preview wallpaper only · Click or Esc to return"
                enabled: root.ready
                onClicked: root.cleanPreview = true
            }
            NotchAction {
                text: "Cancel"
                glyph: ""
                onClicked: root.dismissed()
            }
            NotchAction {
                text: "Apply"
                glyph: ""
                fill: Colors.primary
                ink: Colors.overPrimary
                enabled: root.ready && WallpaperSettings.ready
                onClicked: WallpaperSettings.apply(preview.source, root.mode, root.zoom)
            }
        }
    }
}
