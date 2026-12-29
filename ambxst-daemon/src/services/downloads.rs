use super::publish;
use futures_util::StreamExt;
use inotify::{EventMask, Inotify, WatchMask};
use serde_json::{json, Value};
use std::{
    collections::HashMap,
    fs,
    path::{Path, PathBuf},
    time::{Duration, SystemTime, UNIX_EPOCH},
};
use tokio::{
    sync::mpsc,
    time::{sleep_until, Instant},
};
use zbus::{
    zvariant::{OwnedValue, Value as Variant},
    Connection, MatchRule, MessageStream,
};

struct Transfer {
    started: f64,
    total: Option<u64>,
}

#[derive(Default)]
struct Downloads {
    files: HashMap<PathBuf, Transfer>,
    progress: HashMap<String, f64>,
    moves: HashMap<u32, Instant>,
    last_read: Option<SystemTime>,
}

fn temporary(path: &Path) -> bool {
    matches!(
        path.extension().and_then(|s| s.to_str()),
        Some("crdownload" | "part")
    )
}

impl Downloads {
    fn changed(&mut self, path: PathBuf, mask: EventMask, cookie: u32) -> Option<Value> {
        if mask.contains(EventMask::ISDIR) {
            return None;
        }
        let partial = temporary(&path);
        if mask.contains(EventMask::MOVED_TO) && self.moves.remove(&cookie).is_some() && !partial {
            let meta = path.symlink_metadata().ok()?;
            if !meta.is_file() {
                return None;
            }
            let url = url::Url::from_file_path(&path).ok()?;
            return Some(json!({"name":path.file_name()?.to_string_lossy(),
                "url":url.as_str(),"folder":path.parent()?.file_name()?.to_string_lossy(),"size":meta.len()}));
        }
        if !partial {
            return None;
        }
        if mask.intersects(EventMask::DELETE | EventMask::MOVED_FROM) {
            self.files.remove(&path);
            if mask.contains(EventMask::MOVED_FROM) {
                self.moves.insert(cookie, Instant::now());
            }
        } else if let std::collections::hash_map::Entry::Vacant(slot) = self.files.entry(path) {
            let started = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .ok()?
                .as_secs_f64();
            slot.insert(Transfer {
                started,
                total: None,
            });
            self.last_read = None;
        }
        None
    }

    fn totals(&mut self, ardia: &Path) {
        if self.files.values().all(|t| t.total.is_some()) {
            return;
        }
        let Ok(modified) = ardia.metadata().and_then(|m| m.modified()) else {
            return;
        };
        if self.last_read == Some(modified) {
            return;
        }
        let Ok(bytes) = fs::read(ardia) else { return };
        let Ok(data) = serde_json::from_slice::<Value>(&bytes) else {
            return;
        };
        let Some(entries) = data["downloads"].as_array() else {
            return;
        };
        self.last_read = Some(modified);
        for entry in entries {
            let (Some(path), Some(ms), Some(size)) = (
                entry["path"].as_str(),
                entry["startTime"].as_f64(),
                entry["total"].as_u64(),
            ) else {
                continue;
            };
            if size == 0 || matches!(entry["state"].as_str(), Some("finished" | "cancelled")) {
                continue;
            }
            if let Some(file) = self.files.get_mut(Path::new(&format!("{path}.crdownload"))) {
                if file.total.is_none() && (ms / 1000. - file.started).abs() < 30. {
                    file.total = Some(size)
                }
            }
        }
    }

    fn report(&mut self, ardia: &Path) -> Value {
        self.moves
            .retain(|_, t| t.elapsed() < Duration::from_secs(1));
        let mut size = 0u64;
        self.files.retain(|p, _| {
            if let Ok(m) = p.symlink_metadata() {
                if m.is_file() {
                    size = size.saturating_add(m.len());
                    return true;
                }
            }
            false
        });
        if self.files.is_empty() {
            self.progress.clear()
        }
        self.totals(ardia);
        let total = self
            .files
            .values()
            .try_fold(0u64, |sum, t| sum.checked_add(t.total?));
        let progress = if let Some(total) = total.filter(|&v| v > 0) {
            (size as f64 / total as f64).min(1.)
        } else if self.progress.len() == 1 {
            *self.progress.values().next().unwrap()
        } else {
            -1.
        };
        json!({"count":self.files.len(),"size":size,"progress":progress})
    }
}

async fn launcher(tx: mpsc::Sender<(String, Option<f64>)>) -> zbus::Result<()> {
    let conn = Connection::session().await?;
    let rule = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface("com.canonical.Unity.LauncherEntry")?
        .member("Update")?
        .build();
    let mut stream = MessageStream::for_match_rule(rule, &conn, Some(32)).await?;
    while let Some(Ok(msg)) = stream.next().await {
        let Ok((app, props)) = msg.body::<(String, HashMap<String, OwnedValue>)>() else {
            continue;
        };
        let app = app.to_lowercase();
        if ![
            "ardia", "helium", "chrome", "chromium", "brave", "firefox", "vivaldi", "edge", "opera",
        ]
        .iter()
        .any(|name| app.contains(name))
        {
            continue;
        }
        let progress = if matches!(
            props.get("progress-visible").map(|v| &**v),
            Some(Variant::Bool(false))
        ) {
            None
        } else if let Some(Variant::F64(v)) = props.get("progress").map(|v| &**v) {
            if !v.is_finite() {
                continue;
            }
            Some(v.clamp(0., 1.))
        } else {
            continue;
        };
        let header = msg.header()?;
        let Some(sender) = header.sender()? else {
            continue;
        };
        if tx.send((sender.to_string(), progress)).await.is_err() {
            break;
        }
    }
    Ok(())
}

async fn watch() -> std::io::Result<()> {
    let home = dirs::home_dir().ok_or_else(|| std::io::Error::other("Missing home directory"))?;
    let directory = dirs::download_dir().unwrap_or_else(|| home.join("Downloads"));
    let ardia = dirs::data_dir()
        .unwrap_or_else(|| home.join(".local/share"))
        .join("ardia-gpui/downloads.json");
    let watcher = Inotify::init()?;
    watcher.watches().add(
        &directory,
        WatchMask::CREATE
            | WatchMask::MODIFY
            | WatchMask::DELETE
            | WatchMask::MOVED_FROM
            | WatchMask::MOVED_TO
            | WatchMask::CLOSE_WRITE,
    )?;
    let mut events = watcher.into_event_stream(vec![0; 16384])?;
    let (tx, mut rx) = mpsc::channel(32);
    tokio::spawn(async move {
        if let Err(e) = launcher(tx).await {
            eprintln!("Launcher progress unavailable: {e}")
        }
    });
    let mut downloads = Downloads::default();
    let mut deadline = None;
    let mut last = Value::Null;
    loop {
        tokio::select! {
            Some(result)=events.next()=>{
                let e=result?;
                let Some(name)=e.name else {continue};
                let path=directory.join(name);
                if !temporary(&path)&&!downloads.moves.contains_key(&e.cookie){continue}
                if let Some(done)=downloads.changed(path,e.mask,e.cookie){publish("activities",&done)}
            }
            Some((sender,ratio))=rx.recv()=>{
                match ratio{
                    Some(value)=>{downloads.progress.insert(sender,value);}
                    None=>{downloads.progress.remove(&sender);}
                }
            }
            _=sleep_until(deadline.unwrap_or_else(Instant::now)),if deadline.is_some()=>{
                deadline=None;
                let next=downloads.report(&ardia);
                if last!=next{
                    publish("activities",&next);
                    last=next;
                }
                continue
            }
            else=>break,
        }
        deadline.get_or_insert_with(|| Instant::now() + Duration::from_millis(100));
    }
    Ok(())
}

pub fn run() -> std::io::Result<()> {
    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?
        .block_on(watch())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn aggregate_progress_and_rename() {
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path();
        let input = dir.join("a b.png.crdownload");
        let partial = dir.join("other.part");
        let output = dir.join("a b.png");
        let totals = dir.join("downloads.json");
        let mut d = Downloads::default();
        fs::write(&input, b"123").unwrap();
        d.changed(input.clone(), EventMask::CREATE, 0);
        assert_eq!(d.report(&totals)["progress"], -1.0);
        d.progress.insert("test".into(), 0.45);
        assert_eq!(d.report(&totals)["progress"], 0.45);
        let started = d.files[&input].started;
        fs::write(&totals,json!({"downloads":[{"path":output,"total":12,"startTime":started*1000.,"state":"downloading"}]}).to_string()).unwrap();
        assert_eq!(d.report(&totals)["progress"], 0.25);
        fs::write(&partial, b"ab").unwrap();
        d.changed(partial.clone(), EventMask::CREATE, 0);
        d.progress.clear();
        assert_eq!(
            d.report(&totals),
            json!({"count":2,"size":5,"progress":-1.0})
        );
        fs::remove_file(&partial).unwrap();
        assert_eq!(d.report(&totals)["count"], 1);
        fs::rename(&input, &output).unwrap();
        d.changed(input, EventMask::MOVED_FROM, 12);
        let done = d.changed(output, EventMask::MOVED_TO, 12).unwrap();
        assert!(done["url"].as_str().unwrap().ends_with("/a%20b.png"));
        assert_eq!(d.report(&totals)["count"], 0);
    }
    #[test]
    fn no_completion_for_cancel_or_symlink() {
        let tmp = tempfile::tempdir().unwrap();
        let mut d = Downloads::default();
        let file = tmp.path().join("example.part");
        assert!(d.changed(file.clone(), EventMask::DELETE, 0).is_none());
        std::os::unix::fs::symlink("/dev/null", &file).unwrap();
        let dest = tmp.path().join("example");
        fs::rename(&file, &dest).unwrap();
        d.changed(file, EventMask::MOVED_FROM, 42);
        assert!(d.changed(dest, EventMask::MOVED_TO, 42).is_none());
    }
}
