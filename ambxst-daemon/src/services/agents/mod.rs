mod labels;
use super::publish;
use labels::{Task, THINKING};
use notify::{EventKind, RecommendedWatcher, RecursiveMode, Watcher};
use serde_json::{json, Value};
use std::os::unix::fs::MetadataExt;
use std::{
    collections::{HashMap, HashSet},
    fs::{self, File},
    io::{self, BufRead, BufReader, Read, Seek, SeekFrom},
    path::{Path, PathBuf},
    sync::mpsc,
    time::{Duration, Instant, SystemTime},
};

#[derive(Default)]
struct Session {
    offset: u64,
    inode: u64,
    task: Task,
    changed: Option<SystemTime>,
}

impl Session {
    fn read(&mut self, path: &Path, codex: bool, initial: bool) -> io::Result<usize> {
        let meta = fs::metadata(path)?;
        let modified = meta.modified()?;
        if modified.elapsed().unwrap_or_default() > Duration::from_secs(900) {
            *self = Self {
                inode: meta.ino(),
                offset: meta.len(),
                ..Self::default()
            };
            return Ok(0);
        }
        let replaced = self.inode != 0 && (self.inode != meta.ino() || meta.len() < self.offset);
        if replaced {
            *self = Self::default()
        }
        self.inode = meta.ino();
        if meta.len() <= self.offset {
            return Ok(0);
        }
        let mut log = BufReader::new(File::open(path)?);
        log.seek(SeekFrom::Start(self.offset))?;
        let mut line = Vec::new();
        let mut count = 0;
        let mut next = self.offset;
        loop {
            line.clear();
            // Large Codex attachments are skipped without allocating the entire record.
            let limit = if codex { 1024 } else { u64::MAX };
            let n = log.by_ref().take(limit).read_until(b'\n', &mut line)?;
            if n == 0 {
                break;
            }
            next += n as u64;
            if !line.ends_with(b"\n") {
                if n as u64 != limit {
                    break;
                }
                let skipped = log.skip_until(b'\n')?;
                next += skipped as u64;
                if skipped == 0 {
                    break;
                }
                log.seek_relative(-1)?;
                let mut byte = [0];
                log.read_exact(&mut byte)?;
                if byte[0] != b'\n' {
                    break;
                }
            }
            let previous = (self.task.active, self.task.label, self.task.in_tool);
            let finished = if codex {
                self.task.codex(&line)
            } else {
                self.task.antigravity(&line)
            };
            if finished && !initial && !replaced {
                count += 1
            }
            if previous != (self.task.active, self.task.label, self.task.in_tool) {
                self.changed = Some(modified);
            }
            self.offset = next;
        }
        Ok(count)
    }
}

fn title(root: &Path, path: &Path) -> String {
    let Some(name) = path.file_stem().and_then(|s| s.to_str()) else {
        return "Codex".into();
    };
    let Some(id) = name.get(name.len().saturating_sub(36)..) else {
        return "Codex".into();
    };
    let mut title = String::new();
    if let Ok(file) = File::open(root.with_file_name("session_index.jsonl")) {
        for line in BufReader::new(file).lines().map_while(Result::ok) {
            if !line.contains(id) {
                continue;
            }
            if let Ok(entry) = serde_json::from_str::<Value>(&line) {
                if entry["id"] == id {
                    title = entry["thread_name"]
                        .as_str()
                        .unwrap_or("")
                        .trim()
                        .chars()
                        .take(160)
                        .collect();
                }
            }
        }
    }
    if title.is_empty() {
        "Codex".into()
    } else {
        title
    }
}

struct Agent {
    root: PathBuf,
    codex: bool,
    sessions: HashMap<PathBuf, Session>,
    last: Option<(usize, &'static str)>,
    completed: Vec<String>,
}

impl Agent {
    fn new(root: PathBuf, codex: bool) -> Self {
        Self {
            root,
            codex,
            sessions: HashMap::new(),
            last: None,
            completed: Vec::new(),
        }
    }
    fn is_log(&self, path: &Path) -> bool {
        let Ok(relative) = path.strip_prefix(&self.root) else {
            return false;
        };
        if relative.components().count() != 4 {
            return false;
        }
        if self.codex {
            path.file_name()
                .and_then(|s| s.to_str())
                .is_some_and(|n| n.starts_with("rollout-") && n.ends_with(".jsonl"))
        } else {
            relative.ends_with(".system_generated/logs/transcript.jsonl")
        }
    }

    fn update(&mut self, path: &Path) {
        let initial = self.last.is_none() || (!self.codex && !self.sessions.contains_key(path));
        let log = self.sessions.entry(path.to_owned()).or_default();
        match log.read(path, self.codex, initial) {
            Ok(count) if count > 0 => {
                let text = if self.codex {
                    title(&self.root, path)
                } else {
                    String::new()
                };
                self.completed.extend(std::iter::repeat_n(text, count));
            }
            Err(e) if e.kind() == io::ErrorKind::NotFound => {
                self.sessions.remove(path);
            }
            _ => (),
        }
    }

    fn scan(&mut self, dirs: &mut HashSet<PathBuf>) {
        if !self.root.is_dir() {
            if let Some(existing) = self.root.ancestors().find(|p| p.is_dir()) {
                dirs.insert(existing.to_owned());
            }
            self.sessions.clear();
            return;
        }
        let mut parents = vec![self.root.clone()];
        let mut found = HashSet::new();
        for level in 0..=3 {
            let mut children = Vec::new();
            for dir in parents {
                dirs.insert(dir.clone());
                let Ok(entries) = fs::read_dir(&dir) else {
                    continue;
                };
                for entry in entries.flatten() {
                    let path = entry.path();
                    if level == 3 {
                        if self.is_log(&path) && entry.file_type().is_ok_and(|t| t.is_file()) {
                            found.insert(path);
                        }
                    } else if (self.codex
                        || level == 0
                        || path.ends_with(if level == 1 {
                            ".system_generated"
                        } else {
                            "logs"
                        }))
                        && entry.file_type().is_ok_and(|t| t.is_dir())
                    {
                        children.push(path);
                    }
                }
            }
            parents = children;
        }
        self.sessions.retain(|p, _| found.contains(p));
        for path in found {
            self.update(&path)
        }
    }

    fn report(&mut self) -> Option<Duration> {
        let active = self.sessions.values().filter(|s| s.task.active);
        let count = active.clone().count();
        let latest = active.max_by_key(|s| s.changed);
        let mut label = THINKING;
        let mut expiry = None;
        if let Some(session) = latest {
            let age = session
                .changed
                .and_then(|t| t.elapsed().ok())
                .unwrap_or_default();
            let hold = Duration::from_secs(if self.codex { 6 } else { 8 });
            if session.task.in_tool || age < hold {
                label = session.task.label.unwrap_or(THINKING);
                if !session.task.in_tool && label != THINKING {
                    expiry = Some(hold - age)
                }
            }
        }
        if self.last != Some((count, label)) || !self.completed.is_empty() {
            let agent = if self.codex { "codex" } else { "antigravity" };
            let completed = if self.codex {
                json!(self.completed)
            } else {
                json!(self.completed.len())
            };
            publish(
                "activities",
                &json!({"agent":agent,"active":count,"label":label,"completed":completed}),
            );
            self.completed.clear();
            self.last = Some((count, label));
        }
        expiry
    }
}

fn rescan(agents: &mut [Agent], watcher: &mut RecommendedWatcher, watched: &mut HashSet<PathBuf>) {
    let mut dirs = HashSet::new();
    for agent in agents.iter_mut() {
        agent.scan(&mut dirs)
    }
    for path in watched.difference(&dirs) {
        let _ = watcher.unwatch(path);
    }
    watched.retain(|p| dirs.contains(p));
    for path in dirs {
        if !watched.contains(&path) && watcher.watch(&path, RecursiveMode::NonRecursive).is_ok() {
            watched.insert(path);
        }
    }
}

pub fn run() -> super::Result<()> {
    let home = dirs::home_dir().ok_or("Missing home directory")?;
    let codex = std::env::var_os("CODEX_HOME")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".codex"));
    let mut agents = [
        Agent::new(codex.join("sessions"), true),
        Agent::new(home.join(".gemini/antigravity/brain"), false),
    ];
    let (tx, rx) = mpsc::channel();
    let mut watcher = notify::recommended_watcher(move |result: notify::Result<notify::Event>| {
        if let Ok(e) = result {
            if !matches!(e.kind, EventKind::Access(_)) {
                let _ = tx.send(e);
            }
        }
    })
    .map_err(|e| e.to_string())?;
    let mut watched = HashSet::new();
    let mut sync = Instant::now();
    let mut changes = HashSet::<PathBuf>::new();
    let mut deadline = None;
    let mut expiry = None;
    loop {
        let now = Instant::now();
        let refresh =
            sync <= now || deadline.is_some_and(|t| t <= now) || expiry.is_some_and(|t| t <= now);
        if sync <= now {
            rescan(&mut agents, &mut watcher, &mut watched);
            sync = Instant::now() + Duration::from_secs(30);
            changes.clear();
            deadline = None;
        } else if deadline.is_some_and(|t| t <= now) {
            for path in changes.drain() {
                for agent in &mut agents {
                    if agent.is_log(&path) {
                        agent.update(&path)
                    }
                }
            }
            deadline = None;
        }
        if refresh {
            expiry = agents
                .iter_mut()
                .filter_map(Agent::report)
                .min()
                .map(|d| Instant::now() + d);
        }
        let wake = deadline
            .unwrap_or(sync)
            .min(sync)
            .min(expiry.unwrap_or(sync));
        match rx.recv_timeout(wake.saturating_duration_since(Instant::now())) {
            Ok(event) => {
                for path in event.paths {
                    if agents.iter().any(|a| a.is_log(&path)) {
                        changes.insert(path);
                        deadline.get_or_insert_with(|| Instant::now() + Duration::from_millis(45));
                    } else if agents.iter().any(|a| a.root.starts_with(&path))
                        || watched.contains(&path)
                        || (path.is_dir() && agents.iter().any(|a| path.starts_with(&a.root)))
                    {
                        sync = sync.min(Instant::now() + Duration::from_millis(45));
                    }
                }
            }
            Err(mpsc::RecvTimeoutError::Timeout) => (),
            Err(_) => return Err("Log watcher disconnected".into()),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    const START: &str = "{\"type\":\"event_msg\",\"payload\":{\"type\":\"task_started\"}}\n";
    const END: &str = "{\"type\":\"event_msg\",\"payload\":{\"type\":\"task_complete\"}}\n";
    #[test]
    fn no_replay_on_launch_or_truncation() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("rollout-test.jsonl");
        fs::write(&path, format!("{START}{END}{START}")).unwrap();
        let mut session = Session::default();
        assert_eq!(session.read(&path, true, true).unwrap(), 0);
        assert!(session.task.active);
        fs::write(&path, format!("{START}{END}")).unwrap();
        assert_eq!(session.read(&path, true, false).unwrap(), 0);
        assert!(!session.task.active);
    }
    #[test]
    fn partial_attachment_and_single_completion() {
        let mut file = tempfile::NamedTempFile::new().unwrap();
        file.write_all(START.as_bytes()).unwrap();
        file.write_all(&vec![b'x'; 200_000]).unwrap();
        let mut session = Session::default();
        session.read(file.path(), true, true).unwrap();
        assert_eq!(session.offset, START.len() as u64);
        write!(file, "\n{END}").unwrap();
        assert_eq!(session.read(file.path(), true, false).unwrap(), 1);
        assert_eq!(session.read(file.path(), true, false).unwrap(), 0);
        assert_eq!(session.offset, file.as_file().metadata().unwrap().len());
    }
    #[test]
    fn safe_labels_and_cancellation() {
        let mut task = Task::default();
        task.codex(START.as_bytes());
        task.codex(br#"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":"rg private","aggregated_output":"pytest"}}}"#);
        assert_eq!(task.label, Some("Searched files"));
        assert!(!task.codex(br#"{"type":"event_msg","payload":{"type":"turn_aborted"}}"#));
        assert!(!task.active);
        task.antigravity(br#"{"type":"PLANNER_RESPONSE","source":"MODEL","tool_calls":[{"name":"run_command","args":{"CommandLine":"cargo test"}}]}"#);
        assert_eq!(task.label, Some("Running tests"));
        task.antigravity(br#"{"type":"GENERIC","source":"MODEL"}"#);
        assert_eq!(task.label, Some("Ran tests"));
        assert!(task.antigravity(br#"{"type":"PLANNER_RESPONSE","source":"MODEL"}"#));
    }
    #[test]
    fn titles_and_incremental_updates() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("sessions");
        let folder = root.join("2027/01/01");
        fs::create_dir_all(&folder).unwrap();
        let id = "12345678-1234-1234-1234-123456789abc";
        fs::write(
            dir.path().join("session_index.jsonl"),
            json!({"id":id,"thread_name":"Wallpaper"}).to_string(),
        )
        .unwrap();
        let file = folder.join(format!("rollout-{id}.jsonl"));
        let other = folder.join("rollout-other.jsonl");
        fs::write(&file, START).unwrap();
        fs::write(&other, START).unwrap();
        let mut agent = Agent::new(root, true);
        agent.scan(&mut HashSet::new());
        agent.last = Some((2, THINKING));
        fs::OpenOptions::new()
            .append(true)
            .open(&file)
            .unwrap()
            .write_all(END.as_bytes())
            .unwrap();
        agent.update(&file);
        assert_eq!(agent.completed, ["Wallpaper"]);
        assert!(agent.sessions[&other].task.active);
        fs::remove_file(&other).unwrap();
        agent.update(&other);
        assert_eq!(agent.sessions.len(), 1);
    }
}
