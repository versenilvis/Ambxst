"""Translate local Codex lifecycle events to a fixed set of public UI labels."""
import json
import os
from pathlib import Path
import re
import time
from typing import NamedTuple


SESSIONS = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex") / "sessions"
EVENT = re.compile(rb'^\{[^{}]*"type":\s*"(?:event_msg|response_item)",\s*"payload":\s*'
                   rb'\{\s*"type":\s*"([^"]+)"')
ITEM = re.compile(rb'"item":\s*\{\s*"type":\s*"([^"]+)"')
TOOL = re.compile(rb'"name":\s*"([\w.]+)"')
IDLE_LIMIT = 15 * 60
THINKING = "Thinking"
TOOLS = {
    b"apply_patch": "Editing files",
    b"web_search": "Searching the web",
    b"view_image": "Viewing image",
    b"exec": "Running command",
    b"exec_command": "Running command",
    b"shell_command": "Running command",
    b"wait": "Waiting for command",
}
ITEMS = {
    b"AgentMessage": "Displayed Codex status update",
    b"CommandExecution": "Ran command",
    b"ImageView": "Viewed image",
    b"FileChange": "Edited files",
    b"WebSearch": "Searched the web",
    b"Reasoning": THINKING,
}


class Session(NamedTuple):
    offset: int = 0
    active: bool = False
    label: str = THINKING
    changed: float = 0


def phase(event, header):
    if event == b"item_completed":
        item = ITEM.search(header)
        if item:
            if item[1] == b"Extension" and b'"web.search"' in header:
                return "Searched the web"
            if item[1] == b"CommandExecution":
                if re.search(rb'\b(pytest|qmltestrunner|cargo test|npm test|ctest)\b', header):
                    return "Ran tests"
                if re.search(rb'\b(cat|head|tail|sed -n|rg)\s', header):
                    return "Read files"
            return ITEMS.get(item[1])
    if event in (b"function_call", b"custom_tool_call"):
        tool = TOOL.search(header)
        return TOOLS.get(tool[1], "Using tool") if tool else "Using tool"
    if event in (b"reasoning", b"function_call_output", b"custom_tool_call_output"):
        return THINKING
    return None


def scan(previous):
    sessions = {}
    completed = 0
    now = time.time()
    for path in SESSIONS.glob("*/*/*/rollout-*.jsonl"):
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
                        match = EVENT.match(line[:256])
                        if not match:
                            continue
                        event = match[1]
                        if event in (b"task_complete", b"turn_aborted"):
                            if path in previous and active and event == b"task_complete":
                                completed += 1
                            active = False
                        elif event == b"task_started":
                            active = True
                            label, changed = THINKING, stat.st_mtime
                        elif active:
                            status = phase(event, line[:1024])
                            if status:
                                label, changed = status, stat.st_mtime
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
        # Completed actions are brief notices, not a permanent running state.
        label = latest.label
        if label not in TOOLS.values() and time.time() - latest.changed >= 4:
            label = THINKING
        status = dict(active=len(active), label=label)
        if status != last or completed:
            print(json.dumps(status | dict(completed=completed)), flush=True)
            last = status
        time.sleep(1)
