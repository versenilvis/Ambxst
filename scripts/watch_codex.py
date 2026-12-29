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
HOLD_SECONDS = 6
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
FINISHED = {
    "Running command": "Ran command",
    "Waiting for command": "Ran command",
    "Editing files": "Edited files",
    "Searching the web": "Searched the web",
    "Viewing image": "Viewed image",
    "Using tool": "Used tool",
}
ITEMS = {
    b"AgentMessage": "Displayed Codex status update",
    b"CommandExecution": "Ran command",
    b"ImageView": "Viewed image",
    b"FileChange": "Edited files",
    b"WebSearch": "Searched the web",
}


class Session(NamedTuple):
    offset: int = 0
    active: bool = False
    label: str = THINKING
    changed: float = 0


def command_label(header):
    if re.search(rb'\b(pytest|qmltestrunner|ctest|cargo test|npm test|test[-_]\w+\.(?:py|cjs))\b', header):
        return "Ran tests"
    if re.search(rb'\b(?:apply_patch|write_text|write_bytes)\b|\bsed -i\b', header):
        return "Edited files"
    if re.search(rb'\bgit (?:status|log|diff|show)\b', header):
        return "Checked Git"
    if re.search(rb'\b(?:rg|grep|find|fd)\s', header):
        return "Searched files"
    if re.search(rb'\b(?:cat|head|tail|sed -n|ls)\s', header):
        return "Read files"
    return "Ran command"


def phase(event, header):
    if event == b"item_completed":
        item = ITEM.search(header)
        if item:
            if item[1] == b"Extension" and b'"web.search"' in header:
                return "Searched the web"
            if item[1] == b"CommandExecution":
                return command_label(header.split(b'"aggregated_output":', 1)[0])
            return ITEMS.get(item[1])
    if event in (b"function_call", b"custom_tool_call"):
        tool = TOOL.search(header)
        return TOOLS.get(tool[1], "Using tool") if tool else "Using tool"
    return None


def thread_title(path):
    # Only use the public thread name, never the first message or final reply.
    thread_id = path.stem[-36:]
    title = ""
    try:
        with (SESSIONS.parent / "session_index.jsonl").open() as index:
            for line in index:
                if thread_id not in line:
                    continue
                try:
                    entry = json.loads(line)
                except ValueError:
                    continue
                if entry.get("id") == thread_id:
                    title = entry.get("thread_name") or ""
    except OSError:
        pass
    return title.strip()[:160] or "Codex"


LOG_PATTERN = "*/*/*/rollout-*.jsonl"


def scan(previous, paths=None):
    sessions = {} if paths is None else previous.copy()
    completed = []
    now = time.time()
    initial = previous is None
    previous = previous or {}
    if paths is None:
        paths = SESSIONS.glob(LOG_PATTERN)
    for path in paths:
        sessions.pop(path, None)
        try:
            stat = path.stat()
            if now - stat.st_mtime > IDLE_LIMIT:
                # Resuming a dormant thread must not replay all earlier completions.
                sessions[path] = Session(stat.st_size)
                continue
            offset, active, label, changed = previous.get(path, Session())
            replay = initial or stat.st_size < offset
            if stat.st_size < offset:
                offset, active, label, changed = Session()
            if stat.st_size > offset:
                with path.open("rb") as log:
                    log.seek(offset)
                    while True:
                        # Attachments may span megabytes. Only the header carries status.
                        line = log.readline(1024)
                        tail = line
                        while tail and not tail.endswith(b"\n"):
                            tail = log.readline(65536)
                        if not tail:
                            break
                        offset = log.tell()
                        match = EVENT.match(line[:256])
                        if not match:
                            continue
                        event = match[1]
                        if event in (b"task_complete", b"turn_aborted"):
                            if not replay and active and event == b"task_complete":
                                completed.append(thread_title(path))
                            active = False
                        elif event == b"task_started":
                            active = True
                            label, changed = THINKING, stat.st_mtime
                        elif active:
                            # Output and reasoning often arrive in the same batch as the action.
                            status = phase(event, line[:1024])
                            if event in (b"function_call_output", b"custom_tool_call_output"):
                                status = FINISHED.get(label)
                            if status:
                                label, changed = status, stat.st_mtime
            sessions[path] = Session(offset, active, label, changed)
        except OSError:
            continue
    return sessions, completed


def status(sessions):
    active = [s for s in sessions.values() if s.active]
    latest = max(active, key=lambda s: s.changed, default=Session())
    # Completed actions are brief notices, not a permanent running state.
    label = latest.label
    if label not in TOOLS.values() and time.time() - latest.changed >= HOLD_SECONDS:
        label = THINKING
    return dict(active=len(active), label=label)
