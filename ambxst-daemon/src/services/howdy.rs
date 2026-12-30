// Read-only start hint. Only PAM's result can complete a scan.
use inotify::{Inotify, WatchMask};
use std::{fs, io, path::Path};

const COMPARE: &str = "/usr/lib/howdy/compare.py";

// Howdy launches a Python child of sudo. Inspect names and parent IDs only,
// never command lines. Pick the most recent child if two prompts overlap.
fn active_sudo(proc: &Path, login: &str) -> Option<(u64, u32)> {
    proc.read_dir()
        .ok()?
        .flatten()
        .filter_map(|entry| {
            entry.file_name().to_str()?.parse::<u32>().ok()?;
            let stat = fs::read_to_string(entry.path().join("stat")).ok()?;
            let (name, fields) = stat.rsplit_once(')')?;
            if !name.split_once('(')?.1.starts_with("python") {
                return None;
            }
            let mut fields = fields.split_whitespace();
            let parent = fields.nth(1)?.parse::<u32>().ok()?;
            let started = fields.nth(17)?.parse::<u64>().ok()?;
            let dir = proc.join(parent.to_string());
            if fs::read_to_string(dir.join("comm")).ok()?.trim() != "sudo"
                || fs::read_to_string(dir.join("loginuid")).ok()?.trim() != login
            {
                return None;
            }
            Some((started, parent))
        })
        .max()
}

pub fn run() -> io::Result<()> {
    if !Path::new(COMPARE).exists() {
        return Ok(());
    }
    let login = fs::read_to_string("/proc/self/loginuid")?;
    let mut watch = Inotify::init()?;
    watch.watches().add(COMPARE, WatchMask::OPEN)?;
    let mut last = None;
    let mut buffer = [0; 1024];
    loop {
        for event in watch.read_events_blocking(&mut buffer)? {
            if !event.mask.contains(inotify::EventMask::OPEN) {
                continue;
            }
            if let Some(scan) = active_sudo(Path::new("/proc"), login.trim()) {
                if last != Some(scan) {
                    last = Some(scan);
                    super::publish("sudo-face", &scan.1);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_current_login_and_sudo_parent() {
        let dir = tempfile::tempdir().unwrap();
        let proc = dir.path();
        fs::create_dir(proc.join("10")).unwrap();
        fs::create_dir(proc.join("11")).unwrap();
        fs::write(proc.join("10/loginuid"), "1000").unwrap();
        fs::write(
            proc.join("11/stat"),
            format!("11 (python) S 10 {}1200 0", "0 ".repeat(17)),
        )
        .unwrap();
        fs::write(proc.join("10/comm"), "quickshell\n").unwrap();
        assert_eq!(active_sudo(proc, "1000"), None);
        fs::write(proc.join("10/comm"), "sudo\n").unwrap();
        assert_eq!(active_sudo(proc, "1001"), None);
        assert_eq!(active_sudo(proc, "1000"), Some((1200, 10)));
    }
}
