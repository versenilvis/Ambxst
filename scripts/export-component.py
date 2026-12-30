"""Discover visual QML components and export isolated previews or built-in samples."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
NOTCH = HERE.parent / "modules/notch"
SAMPLES = HERE / "export"
PRESETS = {"FaceScan": ("png", "gif", "webm", "svg"),
           "FingerprintScan": ("png", "gif", "webm"),
           "Notch": ("png", "gif", "webm"), "PomodoroPanel": ("png", "gif", "webm")}


ROOT = HERE.parent
AUTO = ("png", "gif", "webm")
NON_VISUAL = {"QtObject", "Scope", "Window", "ShellRoot", "PanelWindow", "FloatingWindow",
              "WlSessionLockSurface", "PopupWindow", "Translate", "WheelHandler", "Behavior",
              "NotchAnimationBehavior", "Popup", "ToolTip", "Menu", "TestCase"}


def discover():
    for base in ("modules", "playground"):
        for path in sorted((ROOT / base).rglob("*.qml")):
            if not path.stem[0].isupper() or path.is_symlink():
                continue
            source = path.read_text()
            root = re.search(r"^([\w.]+)\s*\{", source, re.M)
            if not root or root[1].split(".")[-1] in NON_VISUAL or "pragma Singleton" in source:
                continue
            props = re.findall(r"^    required property ([\w.]+) (\w+)", source, re.M)
            yield path.relative_to(ROOT), [f"{key}:{kind}" for kind, key in props]


def resolve(name, items):
    if name in PRESETS:
        return None
    requested = Path(name).resolve()
    matches = [path for path in items if name in (path.stem, path.name) or ROOT / path == requested]
    if not matches:
        raise ValueError("Unknown visual component. Run just export --list")
    if len(matches) > 1:
        raise ValueError("Specify a path: " + ", ".join(map(str, matches)))
    return matches[0]


def render_component(work, path, args, count):
    # Do not expose the live session, personal files or system bus to component code.
    for tool in ("bwrap", "qs", "xvfb-run", "Xvfb", "xauth"):
        if not shutil.which(tool):
            raise ValueError(f"Automatic rendering requires {tool}")
    width, height = args.size or (0, 0)
    options = dict(source=path.as_posix(), width=width, height=height,
                   props=args.props, to=args.to, count=count, fps=args.fps)
    scene = (SAMPLES / "Component.qml.in").read_text().replace("TARGET_MODULE", "qs." + ".".join(path.parent.parts))
    scene = scene.replace("OPTIONS_VALUE", json.dumps(options))
    (work / "main.qml").write_text(scene)
    # Use the same theme samples as the isolated Pomodoro preview.
    for module, names in (("config", ("Config",)), ("modules/theme", ("Colors", "Styling", "Icons"))):
        directory = work / module
        directory.mkdir(parents=True, exist_ok=True)
        (directory / "qmldir").write_text("".join(f"{name} 1.0 Sample.js\n" for name in names))
        shutil.copy(SAMPLES / "Sample.js", directory)
    (work / "config/defaults").mkdir()
    cmd = ["bwrap", "--unshare-all", "--die-with-parent", "--new-session", "--clearenv",
           "--ro-bind", "/usr", "/usr", "--symlink", "usr/lib", "/lib", "--symlink", "usr/bin", "/bin",
           "--symlink", "usr/lib", "/lib64", "--ro-bind", "/etc/fonts", "/etc/fonts",
           "--ro-bind", "/var/cache/fontconfig", "/var/cache/fontconfig",
           "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
           "--setenv", "LANG", "C.UTF-8", "--setenv", "HOME", "/tmp", "--setenv", "QT_QPA_PLATFORM", "xcb",
           "--setenv", "LIBGL_ALWAYS_SOFTWARE", "1", "--setenv", "QT_FORCE_STDERR_LOGGING", "1"]
    for folder in ("playground", "assets"):
        cmd.extend(["--ro-bind", ROOT / folder, "/app/" + folder])
    cmd.extend(["--ro-bind", work / "config", "/app/config",
                "--ro-bind", ROOT / "config/defaults", "/app/config/defaults",
                "--ro-bind", ROOT / "modules", "/app/modules",
                "--ro-bind", work / "modules/theme", "/app/modules/theme",
                "--bind", work, "/render", "--chdir", "/render",
                "--ro-bind", work / "main.qml", "/app/main.qml",
                "--setenv", "PATH", "/usr/bin", "--setenv", "XDG_RUNTIME_DIR", "/tmp",
                "/usr/bin/xvfb-run", "-a", "-w", "0.4", "/usr/bin/qs", "--no-color", "-p", "/app/main.qml"])
    subprocess.run(cmd, check=True, timeout=60 + args.duration)
    if not (work / f"frame{count - 1}.png").is_file():
        raise ValueError("Component exited before the capture finished")


def render(work, name, count, fps, failure):
    if name == "PomodoroPanel":
        width, height = 440, 184
        shutil.copy(SAMPLES / "Sample.js", work)
        qml = (NOTCH / "PomodoroPanel.qml").read_text()
        imports = '\n'.join(f'import "Sample.js" as {key}' for key in
                            ("Pomodoro", "Config", "Colors", "Styling", "Icons"))
        (work / "PomodoroPanel.qml").write_text(re.sub(r'(import qs\..+\n)+', imports + '\n', qml))
        component = "PomodoroPanel { anchors.centerIn: parent }"
    else:
        width, height = (96, 96) if name != "Notch" else (220, 96)
        shutil.copy(NOTCH / "FaceScan.qml", work)
        component = """FaceScan {
            anchors.centerIn: parent
            fingerprint: FINGERPRINT_VALUE
            motion: 0
            phase: window.ms < 1120 ? FaceScan.Scanning : FaceScan.RESULT
            sweep: Math.min(1, window.ms / 1120)
            resolve: Math.max(0, Math.min(1, (window.ms - 1120) / 1200))
        }""".replace("RESULT", "Failure" if failure else "Success")
    scene = (SAMPLES / "Scene.qml.in").read_text()
    for key, value in dict(FPS=fps, COUNT=count, WIDTH=width, HEIGHT=height,
                           BACKGROUND=str(name == "Notch").lower(), COMPONENT=component,
                           FINGERPRINT=str(name == "FingerprintScan").lower()).items():
        scene = scene.replace(key + "_VALUE", str(value))
    (work / "main.qml").write_text(scene)
    subprocess.run(["/usr/lib/qt6/bin/qml", str(work / "main.qml")], cwd=work, check=True, timeout=60,
                   env=dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software"))


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        """Examples:
  just export --list --gif
  just export NotchWave --gif --props '{"accent":"#c6b4ff"}'
  just export ProgressRing --gif --size 80 80 --props '{"tint":"white","progress":0}' --to '{"progress":1}'
Use a .qml path to disambiguate names. Automatic previews use sample theme data.
A component that depends on live desktop services may need a dedicated sample."""
    ), formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("component", nargs="?", help="Component name or project QML path")
    parser.add_argument("--props", type=json.loads, default={}, help="Initial QML properties as JSON")
    parser.add_argument("--to", type=json.loads, default={}, help="Animate numeric properties to these JSON values")
    parser.add_argument("--size", nargs=2, type=int, metavar=("WIDTH", "HEIGHT"))
    parser.add_argument("--duration", type=float, default=3, help="Animation length in seconds")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--failure", action="store_true")
    parser.add_argument("--output", "-o", type=Path)
    parser.add_argument("--force", action="store_true")
    group = parser.add_mutually_exclusive_group()
    for ext in (*AUTO, "svg"):
        group.add_argument("--" + ext, dest="fmt", action="store_const", const=ext)
    args = parser.parse_args()
    items = dict(discover())
    if args.list or not args.component:
        for name, formats in PRESETS.items():
            if not args.fmt or args.fmt in formats:
                print(name, *formats, "[sample]")
        if args.fmt != "svg":
            for path, props in items.items():
                print(path.stem if path.stem not in PRESETS else path.name, *AUTO, path, *props)
        print("Discovered items may need --props or desktop services. Notch sample uses FaceScan.")
        return
    try:
        path = resolve(args.component, items)
    except ValueError as error:
        parser.error(str(error))
    name, fmt = path.stem if path else args.component, args.fmt or "png"
    if fmt not in (AUTO if path else PRESETS[name]) or not 1 <= args.fps <= 60:
        parser.error("Unsupported format or fps outside 1–60")
    if not 0 < args.duration <= 60 or (args.size and not all(1 <= n <= 2048 for n in args.size)):
        parser.error("Use up to 60 seconds and dimensions between 1 and 2048")
    if not isinstance(args.props, dict) or not isinstance(args.to, dict):
        parser.error("--props and --to must be JSON objects")
    if args.to and (fmt == "png" or any(type(v) not in (float, int) for v in args.to.values())):
        parser.error("--to requires numeric values and an animation format")
    if not path and (args.props or args.size or args.to):
        parser.error("Use the .qml path instead of a sample for --props, --to or --size")
    if args.failure and (path or name == "PomodoroPanel" or fmt not in ("gif", "webm")):
        parser.error("--failure requires a scan animation sample")
    dest = args.output or Path("exports") / f"{name}.{fmt}"
    if dest.suffix.lower() != "." + fmt or (dest.exists() and not args.force):
        parser.error(f"Check extension or use --force to replace {dest}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        work = Path(tmp).resolve()
        result = work / ("result." + fmt)
        if fmt == "svg":
            shutil.copy(SAMPLES / "FaceScan.svg", result)
        else:
            count = 1 if fmt == "png" else max(1, round(args.duration * args.fps))
            try:
                if path:
                    render_component(work, path, args, count)
                else:
                    render(work, name, count, args.fps, args.failure)
            except (ValueError, subprocess.SubprocessError) as error:
                parser.error(str(error) if isinstance(error, ValueError) else
                             "Render failed. Check the QML errors above, dependencies and --props.")
            if fmt == "png":
                (work / "frame0.png").rename(result)
            else:
                opts = (["-filter_complex", "split[a][b];[a]palettegen[p];[b][p]paletteuse", "-loop", "0"]
                        if fmt == "gif" else ["-c:v", "libvpx-vp9", "-pix_fmt", "yuva420p", "-auto-alt-ref", "0"])
                subprocess.run(["ffmpeg", "-v", "error", "-framerate", str(args.fps), "-i",
                                "frame%d.png", *opts, result], cwd=work, check=True)
        result.replace(dest)
    print(dest)


if __name__ == "__main__":
    main()
