"""Translate local Antigravity transcript events to a fixed set of public UI labels."""
import json
from pathlib import Path
import time
from typing import NamedTuple


BRAIN = Path.home() / ".gemini" / "antigravity" / "brain"
IDLE_LIMIT = 15 * 60
THINKING = "Thinking"
TOOLS = {
    "read_file": "Reading files",
    "edit_file": "Editing files",
    "write_file": "Editing files",
    "run_command": "Running command",
    "search_web": "Searching the web",
    "invoke_subagent": "Running subagent",
    "ask_question": "Waiting for input",
    "manage_task": "Managing tasks",
    "schedule": "Managing tasks",
}


class Session(NamedTuple):
    offset: int = 0
    active: bool = False
    label: str = THINKING
    changed: float = 0


def tool_label(tool_calls):
    names = [tc.get("name", "") for tc in tool_calls if tc.get("name") != "update_focus"]
    if not names:
        return None
    return TOOLS.get(names[-1], "Using tool")


def scan(previous):
    sessions = {}
    completed = 0
    now = time.time()
    for path in BRAIN.glob("*/.system_generated/logs/transcript.jsonl"):
        try:
            stat = path.stat()
            if now - stat.st_mtime > IDLE_LIMIT:
                continue
            offset, active, label, changed = previous.get(path, Session())
            if stat.st_size < offset:
                offset, active, label, changed = Session()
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
                            label, changed = THINKING, stat.st_mtime
                        elif src == "MODEL" and typ == "PLANNER_RESPONSE":
                            tcs = entry.get("tool_calls") or []
                            if tcs:
                                active = True
                                status = tool_label(tcs)
                                if status:
                                    label, changed = status, stat.st_mtime
                            else:
                                if path in previous and active:
                                    completed += 1
                                active = False
                        elif active and src == "MODEL" and typ == "GENERIC":
                            label, changed = THINKING, stat.st_mtime
            sessions[path] = Session(offset, active, label, changed)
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
        if label not in TOOLS.values() and time.time() - latest.changed >= 4:
            label = THINKING
        status = dict(active=len(active), label=label)
        if status != last or completed:
            print(json.dumps(status | dict(completed=completed)), flush=True)
            last = status
        time.sleep(1)
