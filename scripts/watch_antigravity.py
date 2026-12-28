"""Translate local Antigravity transcript events to a fixed set of public UI labels."""
import json
from pathlib import Path
import re
import time
from typing import NamedTuple


BRAIN = Path.home() / ".gemini" / "antigravity" / "brain"
IDLE_LIMIT = 15 * 60
HOLD_SECONDS = 8
THINKING = "Thinking"
TOOLS = {
    "read_file": "Reading files",
    "edit_file": "Editing files",
    "write_file": "Creating file",
    "run_command": "Running command",
    "search_web": "Searching the web",
    "invoke_subagent": "Running subagent",
    "ask_question": "Waiting for input",
    "manage_task": "Managing tasks",
    "schedule": "Managing tasks",
}
DONE_LABELS = {
    "Reading files": "Read files",
    "Editing files": "Edited files",
    "Creating file": "Created file",
    "Running command": "Ran command",
    "Running tests": "Ran tests",
    "Searching files": "Searched files",
    "Searching the web": "Searched the web",
    "Testing shell": "Tested shell",
    "Checking git": "Checked git",
    "Committing": "Committed",
}
TEST_RE = re.compile(r"\b(pytest|qmltestrunner|cargo test|npm test|ctest|go test|vitest|jest)\b")
SEARCH_RE = re.compile(r"\b(rg|grep|find|fd)\s")
QS_RE = re.compile(r"\b(qs|quickshell)\b")


class Session(NamedTuple):
    offset: int = 0
    active: bool = False
    label: str = THINKING
    changed: float = 0
    in_tool: bool = False


def command_label(args):
    cmd = str(args.get("CommandLine", "")) if isinstance(args, dict) else ""
    if TEST_RE.search(cmd):
        return "Running tests"
    if "git commit" in cmd:
        return "Committing"
    if re.search(r"\bgit\s+(status|diff|log)\b", cmd):
        return "Checking git"
    if QS_RE.search(cmd):
        return "Testing shell"
    if SEARCH_RE.search(cmd):
        return "Searching files"
    return "Running command"


def tool_label(tool_calls):
    meaningful = [tc for tc in tool_calls if tc.get("name") != "update_focus"]
    if not meaningful:
        return None
    tc = meaningful[-1]
    name = tc.get("name", "")
    if name == "run_command":
        return command_label(tc.get("args"))
    return TOOLS.get(name, "Using tool")


def scan(previous):
    sessions = {}
    completed = 0
    now = time.time()
    for path in BRAIN.glob("*/.system_generated/logs/transcript.jsonl"):
        try:
            stat = path.stat()
            if now - stat.st_mtime > IDLE_LIMIT:
                continue
            offset, active, label, changed, in_tool = previous.get(path, Session())
            if stat.st_size < offset:
                offset, active, label, changed, in_tool = Session()
            if stat.st_size > offset:
                with path.open("rb") as log:
                    log.seek(offset)
                    for line in log:
                        if not line.endswith(b"\n"):
                            break
                        offset += len(line)
                        try:
                            entry = json.loads(line)
                        except json.JSONDecodeError:
                            continue
                        src = entry.get("source")
                        typ = entry.get("type")
                        if src == "USER_EXPLICIT" and typ == "USER_INPUT":
                            active = True
                            in_tool = False
                            label, changed = THINKING, stat.st_mtime
                        elif src == "MODEL" and typ == "PLANNER_RESPONSE":
                            tcs = entry.get("tool_calls") or []
                            if tcs:
                                active = True
                                status = tool_label(tcs)
                                if status:
                                    label, changed = status, stat.st_mtime
                                    in_tool = True
                            else:
                                if path in previous and active:
                                    completed += 1
                                active = False
                                in_tool = False
                        elif active and src == "MODEL" and typ == "GENERIC":
                            in_tool = False
                            # keep the action visible briefly instead of flashing back to Thinking
                            label = DONE_LABELS.get(label, label)
                            changed = stat.st_mtime
            sessions[path] = Session(offset, active, label, changed, in_tool)
        except OSError:
            continue
    return sessions, completed


if __name__ == "__main__":
    sessions = {}
    last = None
    while True:
        sessions, completed = scan(sessions)
        active = [s for s in sessions.values() if s.active]
        latest = max(active, key=lambda s: s.changed, default=Session())
        label = latest.label
        if not latest.in_tool and label != THINKING and time.time() - latest.changed >= HOLD_SECONDS:
            label = THINKING
        status = dict(active=len(active), label=label)
        if status != last or completed:
            print(json.dumps(status | dict(completed=completed)), flush=True)
            last = status
        time.sleep(1)
