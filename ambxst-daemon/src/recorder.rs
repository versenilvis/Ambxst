use std::{fs, path::Path};

fn is_recorder(dir: &Path) -> bool {
    fs::read_link(dir.join("exe")).is_ok_and(|exe| exe.ends_with("gpu-screen-recorder"))
}

fn duration(stat: &str, uptime: u64, hz: u64) -> Option<String> {
    // Field 22 is the start tick. The parenthesized command may contain spaces.
    let ticks = stat
        .rsplit_once(')')?
        .1
        .split_whitespace()
        .nth(19)?
        .parse::<u64>()
        .ok()?;
    let seconds = uptime.saturating_sub(ticks.checked_div(hz)?);
    let minutes = format!("{:02}:{:02}", seconds / 60 % 60, seconds % 60);
    Some(if seconds >= 3600 {
        format!("{:02}:{minutes}", seconds / 3600)
    } else {
        minutes
    })
}

#[derive(Default)]
pub struct Recorder {
    current: Option<std::path::PathBuf>,
}

impl Recorder {
    pub fn elapsed(&mut self) -> Option<String> {
        if !self.current.as_deref().is_some_and(is_recorder) {
            self.current = fs::read_dir("/proc")
                .ok()?
                .flatten()
                .filter(|e| {
                    e.file_name()
                        .as_encoded_bytes()
                        .iter()
                        .all(u8::is_ascii_digit)
                })
                .map(|e| e.path())
                .find(|dir| is_recorder(dir));
        }
        let dir = self.current.as_ref()?;
        let stat = fs::read_to_string(dir.join("stat")).ok()?;
        let uptime = fs::read_to_string("/proc/uptime").ok()?;
        let hz = u64::try_from(unsafe { libc::sysconf(libc::_SC_CLK_TCK) }).ok()?;
        duration(&stat, uptime.split_once('.')?.0.parse().ok()?, hz)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn elapsed_time() {
        let stat = "1 (app ) name) S 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 1000";
        assert_eq!(duration(stat, 75, 100).as_deref(), Some("01:05"));
        assert_eq!(duration(stat, 3671, 100).as_deref(), Some("01:01:01"));
        assert_eq!(duration("1 (gone)", 100, 100), None);
    }
}

// Catch external launches without enumerating /proc once a second while idle.
pub fn launches() -> Option<inotify::EventStream<Vec<u8>>> {
    let path = std::env::split_paths(&std::env::var_os("PATH")?)
        .map(|dir| dir.join("gpu-screen-recorder"))
        .find(|path| path.is_file())?;
    let watcher = inotify::Inotify::init().ok()?;
    watcher.watches().add(path, inotify::WatchMask::OPEN).ok()?;
    watcher.into_event_stream(vec![0; 1024]).ok()
}
