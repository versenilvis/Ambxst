// Keep the UI vocabulary closed. Never pass a log line or a tool argument to QML.
use regex::Regex;
use serde_json::Value;

macro_rules! pattern {
    ($re:literal) => {{
        static RE: std::sync::LazyLock<Regex> =
            std::sync::LazyLock::new(|| Regex::new($re).unwrap());
        &*RE
    }};
}

pub const THINKING: &str = "Thinking";

#[derive(Default)]
pub struct Task {
    pub active: bool,
    pub label: Option<&'static str>,
    pub in_tool: bool,
}

fn done(label: &str) -> Option<&'static str> {
    Some(match label {
        "Reading files" => "Read files",
        "Editing files" => "Edited files",
        "Creating file" => "Created file",
        "Running command" | "Waiting for command" => "Ran command",
        "Running tests" => "Ran tests",
        "Searching files" => "Searched files",
        "Searching the web" => "Searched the web",
        "Testing shell" => "Tested shell",
        "Checking git" => "Checked git",
        "Committing" => "Committed",
        "Viewing image" => "Viewed image",
        "Using tool" => "Used tool",
        _ => return None,
    })
}

fn codex_command(header: &str) -> &'static str {
    let h = header.split("\"aggregated_output\":").next().unwrap_or("");
    if pattern!(r"\b(pytest|qmltestrunner|ctest|cargo test|npm test|test[-_]\w+\.(py|cjs))\b")
        .is_match(h)
    {
        "Ran tests"
    } else if pattern!(r"\b(apply_patch|write_text|write_bytes|sed -i)\b").is_match(h) {
        "Edited files"
    } else if pattern!(r"\bgit (status|log|diff|show)\b").is_match(h) {
        "Checked Git"
    } else if pattern!(r"\b(rg|grep|find|fd)\s").is_match(h) {
        "Searched files"
    } else if pattern!(r"\b(cat|head|tail|sed -n|ls)\s").is_match(h) {
        "Read files"
    } else {
        "Ran command"
    }
}

fn antigravity_tool(call: &Value) -> &'static str {
    match call["name"].as_str().unwrap_or_default() {
        "read_file" => "Reading files",
        "edit_file" => "Editing files",
        "write_file" => "Creating file",
        "search_web" => "Searching the web",
        "invoke_subagent" => "Running subagent",
        "ask_question" => "Waiting for input",
        "manage_task" | "schedule" => "Managing tasks",
        "run_command" => {
            let cmd = call["args"]["CommandLine"].as_str().unwrap_or_default();
            if pattern!(r"\b(pytest|qmltestrunner|cargo test|npm test|ctest|go test|vitest|jest)\b")
                .is_match(cmd)
            {
                "Running tests"
            } else if cmd.contains("git commit") {
                "Committing"
            } else if pattern!(r"\bgit\s+(status|diff|log)\b").is_match(cmd) {
                "Checking git"
            } else if pattern!(r"\b(qs|quickshell)\b").is_match(cmd) {
                "Testing shell"
            } else if pattern!(r"\b(rg|grep|find|fd)\s").is_match(cmd) {
                "Searching files"
            } else {
                "Running command"
            }
        }
        _ => "Using tool",
    }
}
impl Task {
    fn begin(&mut self) {
        *self = Self {
            active: true,
            ..Self::default()
        }
    }
    fn finish(&mut self) -> bool {
        let completed = self.active;
        *self = Self::default();
        completed
    }

    pub fn codex(&mut self, line: &[u8]) -> bool {
        let h = String::from_utf8_lossy(line);
        let Some(event)=pattern!(r#"^\{[^{}]*"type":\s*"(?:event_msg|response_item)",\s*"payload":\s*\{\s*"type":\s*"([^"]+)""#).captures(&h) else{return false};
        match &event[1] {
            "task_started" => self.begin(),
            "turn_aborted" => {
                self.finish();
            }
            "task_complete" => return self.finish(),
            _ if !self.active => (),
            "item_completed" => {
                let Some(item) = pattern!(r#""item":\s*\{\s*"type":\s*"([^"]+)""#).captures(&h)
                else {
                    return false;
                };
                self.label = Some(match &item[1] {
                    "AgentMessage" => "Displayed Codex status update",
                    "CommandExecution" => codex_command(&h),
                    "ImageView" => "Viewed image",
                    "FileChange" => "Edited files",
                    "WebSearch" => "Searched the web",
                    "Extension" if h.contains("\"web.search\"") => "Searched the web",
                    _ => return false,
                });
                self.in_tool = false;
            }
            "function_call" | "custom_tool_call" => {
                let tool = pattern!(r#""name":\s*"([\w.]+)""#).captures(&h);
                self.label = Some(match tool.as_ref().map(|c| &c[1]) {
                    Some("apply_patch") => "Editing files",
                    Some("web_search") => "Searching the web",
                    Some("view_image") => "Viewing image",
                    Some("exec" | "exec_command" | "shell_command") => "Running command",
                    Some("wait") => "Waiting for command",
                    _ => "Using tool",
                });
                self.in_tool = self.label != Some("Using tool");
            }
            "function_call_output" | "custom_tool_call_output" => {
                if let Some(label) = self.label.and_then(done) {
                    self.label = Some(label);
                    self.in_tool = false
                }
            }
            _ => (),
        }
        false
    }

    pub fn antigravity(&mut self, line: &[u8]) -> bool {
        let Ok(entry) = serde_json::from_slice::<Value>(line) else {
            return false;
        };
        match (entry["source"].as_str(), entry["type"].as_str()) {
            (Some("USER_EXPLICIT"), Some("USER_INPUT")) => self.begin(),
            (Some("MODEL"), Some("PLANNER_RESPONSE")) => {
                let Some(calls) = entry["tool_calls"].as_array().filter(|v| !v.is_empty()) else {
                    return self.finish();
                };
                self.active = true;
                if let Some(call) = calls.iter().rev().find(|c| c["name"] != "update_focus") {
                    self.label = Some(antigravity_tool(call));
                    self.in_tool = true;
                }
            }
            (Some("MODEL"), Some("GENERIC")) if self.active => {
                self.label = self.label.and_then(done).or(self.label);
                self.in_tool = false;
            }
            _ => (),
        }
        false
    }
}
