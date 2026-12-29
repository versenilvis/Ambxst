"""Run from the checkout with a release build, QuickShell, Python GI and a session bus.

The baseline directory must contain scripts/ and modules/services/ from 1c9bdd27.
Only synthetic data inside temporary directories is exposed to either backend.
"""
import json
import os
from pathlib import Path
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
BINARY = ROOT / "ambxst-daemon/target/release/ambxst-services"
REPEATS = 5


def elapsed(start):
    return (time.perf_counter() - start) * 1000


def workers(base, folder, legacy):
    env = dict(os.environ, HOME=str(folder), XDG_CONFIG_HOME=str(folder),
               XDG_DATA_HOME=str(folder), CODEX_HOME=str(folder))
    entries = {str(i): dict(id=str(i), title=f"Session {i}", at="08:30",
                            day="2027-01-03", note=False, weekly=True, body="")
               for i in range(100)}
    agenda = folder / "calendar.json"
    agenda.write_text(json.dumps(dict(entries=entries, imports={}, overrides={}, sent={}, rules={})))
    logs = folder / "sessions/2027/01/01"
    logs.mkdir(parents=True)
    for i in range(500):
        (logs / f"rollout-{i}.jsonl").touch()
    downloads = folder / "Downloads"
    downloads.mkdir()
    processes = []

    def launch(script, *args):
        command = ([sys.executable, "-B", base / "scripts" / script, *args]
                   if legacy else [BINARY, folder, folder])
        p = subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stdin=subprocess.PIPE)
        processes.append(p)
        return p

    def send(p, **request):
        p.stdin.write((json.dumps(request) + "\n").encode())
        p.stdin.flush()

    def receive(p):
        response = json.loads(p.stdout.readline())
        data = response if legacy else response["data"]
        if "error" in data:
            raise RuntimeError(data["error"])
        return data

    def request(**kw):
        send(calendar, service="calendar", **kw)
        return receive(calendar)

    try:
        start = time.perf_counter()
        calendar = launch("calendar_store.py", agenda)
        first = request(op="month", month="2027-01")
        cold = elapsed(start)
        assert len(first["days"]) == 5
        start = time.perf_counter()
        for i in range(40):
            result = request(op="save", entry=entries[str(i)])
            assert result["changed"]
        save = elapsed(start) / 40
        start = time.perf_counter()
        for _ in range(60):
            result = request(op="month", month="2027-01")
            assert result["days"]
        cached = elapsed(start) / 60

        start = time.perf_counter()
        activity = launch("watch_activities.py") if legacy else calendar
        if not legacy:
            send(activity, service="activities", op="start")
        names = {receive(activity)["agent"], receive(activity)["agent"]}
        ready = elapsed(start)
        assert names == {"codex", "antigravity"}
        time.sleep(0.18)
        log = logs / "rollout-1.jsonl"
        start = time.perf_counter()
        log.write_text('{"type":"event_msg","payload":{"type":"task_started"}}\n')
        event = receive(activity)
        agent = elapsed(start)
        assert event["active"] == 1
        temp = downloads / "file.part"
        start = time.perf_counter()
        temp.write_bytes(b"x" * 1024)
        event = receive(activity)
        progress = elapsed(start)
        assert event["size"] == 1024 and event["progress"] == -1
        start = time.perf_counter()
        temp.rename(temp.with_suffix(".png"))
        event = receive(activity)
        complete = elapsed(start)
        assert event["name"] == "file.png"
        pss = sum(int(Path(f"/proc/{p.pid}/smaps_rollup").read_text()
                      .split("Pss:")[1].split()[0]) for p in processes) / 1024
        return dict(first_month=cold, save_event=save, cached_month=cached,
                    start_tracking=ready, agent_event=agent, progress=progress,
                    completion=complete, workers_pss_MiB=pss)
    finally:
        for p in processes:
            if legacy:
                p.terminate()
            p.stdin.close()
            p.wait(timeout=3)


def persistence(base, folder, legacy, kind):
    # Exercise the checkout's actual save functions without starting its notification server.
    state = kind == "state"
    path = folder / ("states.json" if state else "notifications.json")
    path.write_text("{}" if state else "[]")
    if state:
        setup = f'property bool initialized: true; property var state: ({{}}); property string stateFile: "{path}"'
        op = "state.test = i; save()"
        old = "Process { id: writeProcess; onExited: code => { if (!code) Qt.callLater(root.step) } }"
        names = ["save"]
    else:
        setup = "property int maxStoredNotifications: 50; property var list: []; property bool historyReady: true"
        op = """
        while (list.length < 50)
            list.push({id:list.length, time:list.length, summary:"title"+list.length,
                       body:"test".repeat(1024), appName:"Test", actions:[]})
        list[49] = {id:49, time:100+i, appName:"Test", summary:"last",
                    body:"test".repeat(1024), actions:[]}
        saveNotifications(i === 1 ? null : list[49])
        """
        old = f'FileView {{id: notifFileView; path: "{path}"; onSaved: Qt.callLater(root.step)}}'
        names = ["saveNotifications", "limitNotificationsPerSummary", "trimStoredNotifications",
                 "stringifyList", "notifToJSON"]
    source = (base / "modules/services" / ("StateService.qml" if state else "Notifications.qml")).read_text()
    funcs = []
    for name in names:
        start = source.find("    function " + name + "(")
        if start >= 0:
            funcs.append(source[start:source.index("\n    }", start) + 6])
    new = r'''Process {
        id: bridge
        command: %s
        running: true
        stdinEnabled: true
        function send(data) { write(JSON.stringify(data)+"\n") }
        stdout: SplitParser {
            onRead: line => {
                if (JSON.parse(line).data.error) console.warn(line)
                else Qt.callLater(root.step)
            }
        }
    }''' % json.dumps([str(BINARY), str(folder), str(folder)])
    qml = """import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    id: root
    property int i: 0
    property double t: 0
    %s
    %s
    %s
    Timer {running: true; interval: 150; onTriggered: root.step()}
    function step() {
        if (i === 5) t = Date.now()
        if (i === 205) {console.log("TIMING", Date.now()-t); Qt.quit(); return}
        i++
        %s
    }
}""" % (setup, old if legacy else new, "\n".join(funcs).replace("ShellServices.", "bridge."), op)
    shell = folder / "shell.qml"
    shell.write_text(qml)
    result = subprocess.run(["qs", "-n", "-p", shell], capture_output=True, timeout=12)
    out = (result.stdout + result.stderr).decode()
    if "TIMING" not in out:
        raise RuntimeError(out[-800:])
    data = json.loads(path.read_text())
    assert data["test"] == 205 if state else len(data) == 50 and max(n["time"] for n in data) == 305
    return float(out.split("TIMING ")[1].split()[0]) / 200


def measure(base, legacy):
    with tempfile.TemporaryDirectory() as tmp:
        sample = workers(base, Path(tmp), legacy)
    for name in ["state", "history"]:
        with tempfile.TemporaryDirectory() as tmp:
            sample[name] = persistence(base, Path(tmp), legacy, name)
    return sample


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: timeout 120 python3 scripts/benchmark-backend.py BASELINE_DIRECTORY")
    baseline = Path(sys.argv[1]).resolve()
    results = {True: [], False: []}
    for i in range(REPEATS):
        for old in ([True, False] if i % 2 == 0 else [False, True]):
            results[old].append(measure(baseline if old else ROOT, old))
    print("Median ms unless noted             before      after")
    for key in results[True][0]:
        before, after = [statistics.median(sample[key] for sample in runs)
                         for runs in results.values()]
        print(f"{key:<30} {before:10.3f} {after:10.3f}")
