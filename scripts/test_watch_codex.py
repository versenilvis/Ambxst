import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import watch_codex as watcher


class CodexWatcherTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        sessions = home / "sessions"
        self.enterContext(patch.object(watcher, "SESSIONS", sessions))
        thread_id = "12345678-1234-1234-1234-123456789abc"
        self.log = sessions / "2026/01/01" / f"rollout-test-{thread_id}.jsonl"
        self.log.parent.mkdir(parents=True)
        (home / "session_index.jsonl").write_text(json.dumps({
            "id": thread_id, "thread_name": "Wallpaper preview"
        }))

    def emit(self, *events):
        with self.log.open("a") as log:
            for event in events:
                payload = {"type": event} if isinstance(event, str) else event
                print(json.dumps({"type": "event_msg", "payload": payload}), file=log)

    def test_incremental_update_keeps_other_sessions(self):
        self.emit("task_started")
        other = self.log.with_name("rollout-second.jsonl")
        other.write_bytes(self.log.read_bytes())
        sessions, _ = watcher.scan(None)
        self.emit("task_complete")
        sessions, completed = watcher.scan(sessions, {self.log})
        self.assertEqual(completed, ["Wallpaper preview"])
        self.assertTrue(sessions[other].active)
        other.unlink()
        sessions, completed = watcher.scan(sessions, {other})
        self.assertNotIn(other, sessions)
        self.assertEqual(completed, [])

    def test_batched_output_preserves_action(self):
        self.emit("task_started", {"type": "custom_tool_call", "name": "exec"},
                  {"type": "item_completed", "item": {"type": "FileChange"}},
                  "custom_tool_call_output", "reasoning")
        sessions, _ = watcher.scan(None)
        self.assertEqual(sessions[self.log].label, "Edited files")
        self.emit({"type": "item_completed", "item": {
            "type": "CommandExecution", "command": "rg example", "aggregated_output": "pytest"
        }}, "function_call_output")
        sessions, _ = watcher.scan(sessions)
        self.assertEqual(sessions[self.log].label, "Searched files")
        self.emit("task_complete")
        self.assertEqual(watcher.scan(sessions)[1], ["Wallpaper preview"])

    def test_only_new_completions_emit_titles(self):
        self.emit("task_started", "task_complete", "task_started")
        sessions, completed = watcher.scan(None)
        self.assertEqual(completed, [])
        self.emit("turn_aborted", "task_started", "task_complete")
        sessions, completed = watcher.scan(sessions)
        self.assertEqual(completed, ["Wallpaper preview"])
        self.assertEqual(watcher.scan(sessions)[1], [])

    def test_partial_large_record_preserves_offset(self):
        self.emit("task_started")
        sessions, _ = watcher.scan(None)
        offset = sessions[self.log].offset
        with self.log.open("a") as log:
            log.write("x" * 200000)
        sessions, _ = watcher.scan(sessions)
        self.assertEqual(sessions[self.log].offset, offset)
        with self.log.open("a") as log:
            log.write("\n")
        self.emit("task_complete")
        sessions, completed = watcher.scan(sessions)
        self.assertEqual(completed, ["Wallpaper preview"])
        self.assertEqual(sessions[self.log].offset, self.log.stat().st_size)

    def test_resuming_idle_thread_skips_history(self):
        self.emit("task_started", "task_complete")
        os.utime(self.log, (1, 1))
        sessions, _ = watcher.scan(None)
        self.emit("task_started")
        self.assertEqual(watcher.scan(sessions)[1], [])


if __name__ == "__main__":
    unittest.main()
