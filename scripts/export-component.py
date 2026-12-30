"""Render isolated Ambxst samples without reading live shell or desktop data."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
NOTCH = HERE.parent / "modules/notch"
SAMPLES = HERE / "export"
FORMATS = {"FaceScan": ("png", "gif", "webm", "svg"),
           "FingerprintScan": ("png", "gif", "webm"),
           "Notch": ("png", "gif", "webm"), "PomodoroPanel": ("png",)}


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
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("component", nargs="?", choices=FORMATS)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--failure", action="store_true")
    parser.add_argument("--output", "-o", type=Path)
    parser.add_argument("--force", action="store_true")
    group = parser.add_mutually_exclusive_group()
    for ext in FORMATS["FaceScan"]:
        group.add_argument("--" + ext, dest="fmt", action="store_const", const=ext)
    args = parser.parse_args()
    if args.list or not args.component:
        for name, formats in FORMATS.items():
            print(name, *formats)
        print("Notch uses a sample FaceScan surface. SVG is a static vector.")
        return
    name, fmt = args.component, args.fmt or "png"
    if fmt not in FORMATS[name] or not 1 <= args.fps <= 60:
        parser.error("Unsupported format or fps outside 1–60")
    if args.failure and fmt not in ("gif", "webm"):
        parser.error("--failure requires an animation")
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
            render(work, name, 1 if fmt == "png" else 3 * args.fps, args.fps, args.failure)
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
