pragma Singleton

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import qs.modules.globals
import qs.modules.bar.workspaces
import qs.config
import "screenshot_geometry.js" as Geometry

QtObject {
    id: root

    signal screenshotCaptured(string path) // Generic signal (maybe unused now for per-monitor)
    signal monitorScreenshotReady(string monitorName, string path) // NEW: Signal for per-monitor readiness
    signal errorOccurred(string message)
    signal windowListReady(var windows)
    signal lensImageReady(string path)
    signal imageSaved(string path) // New signal for Overlay

    readonly property string tempPathBase: Quickshell.env("XDG_RUNTIME_DIR") + "/ambxst_freeze"
    readonly property string cropPath: Quickshell.env("XDG_RUNTIME_DIR") + "/ambxst_scan.png"
    property string lensPath: "/tmp/image.png"
    
    property string captureMode: "normal"
    
    property string picturesDir: Quickshell.env("HOME") + "/Pictures"
    readonly property string screenshotsDir: picturesDir + "/Screenshots"
    readonly property string screenshotsAreaDir: picturesDir + "/Screenshots_Area"
    property string finalPath: ""
    
    readonly property string captureHelper: {
        const executable = StandardPaths.findExecutable("ambxst-capture", [
            Quickshell.shellDir + "/bin",
            Quickshell.shellDir + "/ambxst-daemon/target/release"
        ]);
        return decodeURIComponent(executable.toString().replace(/^file:\/\//, ""));
    }
    readonly property string cursorMode: GlobalStates.isLuaParser ? "lua" : "legacy"
    property bool awaitingWindows: false
    property var monitors: [] // List of monitor objects from hyprctl
    
    // Selection state to synchronize UI across monitors
    property int selectionX: 0
    property int selectionY: 0
    property int selectionW: 0
    property int selectionH: 0
    
    // Store monitor scale factor for coordinate scaling
    property real monitorScale: 1.0

    // Process to resolve XDG_PICTURES_DIR
    property Process xdgProcess: Process {
        id: xdgProcess
        command: ["xdg-user-dir", "PICTURES"]
        stdout: StdioCollector {}
        running: true
        onExited: exitCode => {
            const dir = xdgProcess.stdout.text.trim();
            if (exitCode === 0 && dir && dir !== Quickshell.env("HOME"))
                root.picturesDir = dir;
            ensureDirProcess.running = true
        }
    }

    property Process ensureDirProcess: Process {
        id: ensureDirProcess
        command: ["mkdir", "-p", root.screenshotsDir, root.screenshotsAreaDir]
    }

    property Process freezeProcess: Process {
        id: freezeProcess
        // Command built dynamically
        command: [] 
        onExited: exitCode => {
            root._freezing = false; // Reset lock flag
            if (exitCode === 0) {
                // Notify all monitors that their screenshot is ready
                // We assume if the batch command finished, all are done.
                for (var i = 0; i < root.monitors.length; i++) {
                    var m = root.monitors[i];
                    var path = root.tempPathBase + "_" + m.name + ".png";
                    root.monitorScreenshotReady(m.name, path);
                }
                // Also emit generic for compatibility?
                root.screenshotCaptured(root.tempPathBase + "_ALL.png") // Dummy path?
            } else {
                root.errorOccurred("Failed to capture screen (grim)")
                root._freezing = false;
            }
        }
    }
    
    property Connections snapshotConnection: Connections {
        target: HyprlandData
        function onSnapshotReady() {
            if (!root.awaitingWindows) return;
            root.awaitingWindows = false;
            const ids = HyprlandData.monitors.map(m => m.activeWorkspace?.id);
            root.windowListReady(HyprlandData.windowList.filter(c =>
                c.pinned || ids.includes(c.workspace?.id)));
        }
    }

    // Process for cropping/saving
    property Process cropProcess: Process {
        id: cropProcess
        property string mode: "normal"
        onExited: exitCode => {
            if (exitCode === 0) {
                if (mode === "lens") {
                    root.runLensScript()
                } else if (mode === "ocr" || mode === "qr") {
                    root.scanImage(mode)
                } else {
                    copyProcess.running = true
                    root.imageSaved(root.finalPath)
                }
            } else {
                root.errorOccurred("Failed to save image")
            }
        }
    }

    property Process copyProcess: Process {
        id: copyProcess
        command: [root.captureHelper, "copy", root.finalPath]
        onExited: exitCode => {
            if (exitCode !== 0) {
                console.warn("Failed to copy to clipboard")
            }
        }
    }

    property Process lensProcess: Process {
        id: lensProcess
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: exitCode => {
            if (exitCode === 0) {
                console.log("Screenshot: Google Lens script executed successfully")
            } else {
                root.errorOccurred("Failed to open Google Lens: " + lensProcess.stderr.text)
            }
        }
    }

    function runLensScript() {
        var scriptPath = Quickshell.shellDir + "/scripts/google_lens.sh"
        lensProcess.command = ["bash", scriptPath, root.finalPath]
        lensProcess.running = true
    }

    property Process scanProcess: Process {
        onExited: code => {
            if (code !== 0) root.errorOccurred("Failed to scan selection")
        }
    }

    function scanImage(mode) {
        const ocr = Config.system.ocr;
        const languages = ["eng", "vie", "spa", "lat", "jpn", "chi_sim", "chi_tra", "kor"]
            .filter(lang => ocr?.[lang] ?? (lang === "eng" || lang === "vie"));
        scanProcess.command = ["bash", Quickshell.shellDir + "/scripts/ocr.sh",
            root.finalPath, languages.join("+") || "eng", mode];
        scanProcess.running = true;
    }

    property Process picker: Process {
        command: ["hyprpicker", "--autocopy", "--notify", "--render-inactive"]
    }

    function pickColor() {
        // The overlay is destroyed on close; keep the loupe process on the singleton.
        Qt.callLater(() => picker.running = true);
    }

    // Prevent double execution
    property bool _freezing: false

    function freezeScreen() {
        if (_freezing || !checkHelper()) return;
        _freezing = true;

        // FAST PATH: Use Quickshell.screens to start freeze immediately
        // Map Quickshell screens to the format expected (physical dimensions)
        var qsScreens = Quickshell.screens;
        var mappedMonitors = [];
        for (var i = 0; i < qsScreens.length; i++) {
             var s = qsScreens[i];
             mappedMonitors.push({
                 id: i, // Dummy ID
                 name: s.name,
                 x: s.x,
                 y: s.y,
                 width: s.width * s.scale, // approx physical width
                 height: s.height * s.scale, // approx physical height
                 scale: s.scale
             });
        }
        root.monitors = mappedMonitors;
        
        // Trigger freeze immediately
        root.executeFreezeBatch();

        // Start fetching full metadata (workspaces) for Window Mode
        root.fetchWindows()
    }
    
    function fetchWindows() {
        root.awaitingWindows = true;
        HyprlandData.updateWindowList();
    }

    function executeFreezeBatch() {
        if (root.monitors.length === 0) {
            console.warn("Screenshot: No monitors found to freeze");
            _freezing = false;
            return;
        }

        const args = [root.captureHelper, "capture", root.cursorMode];
        for (const monitor of root.monitors)
            args.push(monitor.name, root.tempPathBase + "_" + monitor.name + ".png");
        freezeProcess.command = args;
        freezeProcess.running = true;
    }

    function getTimestamp() {
        var d = new Date()
        var pad = (n) => n < 10 ? '0' + n : n;
        return d.getFullYear() + '-' + 
               pad(d.getMonth() + 1) + '-' + 
               pad(d.getDate()) + '-' + 
               pad(d.getHours()) + '-' + 
               pad(d.getMinutes()) + '-' + 
               pad(d.getSeconds());
    }

    function checkHelper() {
        if (!captureHelper) {
            errorOccurred("Missing ambxst-capture. Rebuild Ambxst to enable screenshots.");
            return false;
        }
        return true;
    }

    function prepareOutput(folder) {
        if (cropProcess.running || scanProcess.running || !checkHelper()) return false;
        cropProcess.mode = root.captureMode;
        if (cropProcess.mode === "lens")
            root.finalPath = root.lensPath;
        else if (cropProcess.mode === "ocr" || cropProcess.mode === "qr")
            root.finalPath = root.cropPath;
        else
            root.finalPath = folder
                + "/Screenshot_" + getTimestamp() + ".png";
        return true;
    }

    function processRegion(screen, frame, x, y, w, h) {
        const geom = Geometry.crop(screen, frame, x, y, w, h);
        if (!geom) {
            root.errorOccurred("Selection outside the captured screen");
            return;
        }
        if (!prepareOutput(root.screenshotsAreaDir)) return;
        const src = root.tempPathBase + "_" + screen.name + ".png";
        cropProcess.command = [root.captureHelper, "crop", src, geom, root.finalPath];
        cropProcess.running = true;
    }

    function processFullscreen() {
        if (!prepareOutput(root.screenshotsDir)) return;

        cropProcess.command = [root.captureHelper, "capture", root.cursorMode, root.finalPath];
        cropProcess.running = true;
    }
    
    // Overloaded processFullscreen to take a screen name (for "Screen" mode on specific monitor)
    function processMonitorScreen(monitorName) {
        if (!prepareOutput(root.screenshotsDir)) return;
        var srcPath = root.tempPathBase + "_" + monitorName + ".png";
        cropProcess.command = ["cp", srcPath, root.finalPath];
        cropProcess.running = true;
    }

    property Process openScreenshotsProcess: Process {
        id: openScreenshotsProcess
        command: ["xdg-open", root.screenshotsDir]
    }

    function openScreenshotsFolder() {
        openScreenshotsProcess.running = true;
    }

}
