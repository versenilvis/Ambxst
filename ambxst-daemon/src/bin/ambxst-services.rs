// One private pipe per shell. Only the owning QuickShell receives service events.
use serde_json::{json, Value};
use std::io::{self, BufRead, Write};
use std::path::{Path, PathBuf};

#[path = "../services/agents/mod.rs"]
mod agents;
#[path = "../services/downloads.rs"]
mod downloads;
#[path = "../services/history.rs"]
mod history;
#[path = "../services/howdy.rs"]
mod howdy;

#[path = "../services/calendar.rs"]
mod calendar;
#[path = "../services/ical.rs"]
mod ical;

type Result<T> = std::result::Result<T, String>;

fn load(path: &Path, default: Value) -> Result<Value> {
    match std::fs::read(path) {
        Ok(bytes) => serde_json::from_slice(&bytes).map_err(|e| e.to_string()),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(default),
        Err(e) => Err(e.to_string()),
    }
}

fn store(path: &Path, value: &Value) -> io::Result<()> {
    let dir = path.parent().unwrap_or(Path::new("."));
    std::fs::create_dir_all(dir)?;
    let mut tmp = tempfile::NamedTempFile::new_in(dir)?;
    let bytes = serde_json::to_vec(value)?;
    tmp.write_all(&bytes)?;
    tmp.persist(path)?;
    Ok(())
}

fn state(path: &Path, req: &Value) -> Result<Value> {
    match req["op"].as_str() {
        Some("load") => {
            let data = load(path, json!({}))?;
            if !data.is_object() {
                return Err("Invalid state file".into());
            }
            Ok(json!({"state":data}))
        }
        Some("save") if req["state"].is_object() => {
            store(path, &req["state"]).map_err(|e| e.to_string())?;
            Ok(json!({"saved":true}))
        }
        _ => Err("Invalid state request".into()),
    }
}

fn publish(service: &str, data: &impl serde::Serialize) {
    #[derive(serde::Serialize)]
    struct Message<'a, T> {
        service: &'a str,
        data: T,
    }
    let mut bytes = serde_json::to_vec(&Message { service, data }).expect("JSON service response");
    bytes.push(b'\n');
    let mut output = io::stdout().lock();
    if output
        .write_all(&bytes)
        .and_then(|_| output.flush())
        .is_err()
    {
        std::process::exit(0);
    }
}

fn emit(service: &str, result: Result<Value>) {
    publish(
        service,
        &result.unwrap_or_else(|error| json!({"error":error})),
    );
}

fn main() -> io::Result<()> {
    let mut args = std::env::args_os().skip(1);
    let data_dir = PathBuf::from(args.next().expect("data directory"));
    // Recurrence expansion must not hold up notifications or state writes.
    let (calendar_tx, calendar_rx) = std::sync::mpsc::sync_channel(64);
    let calendar_path = data_dir.join("calendar.json");
    let calendar_thread = std::thread::spawn(move || calendar::run(calendar_path, calendar_rx));
    let history_file = data_dir.join("notifications.json");
    let mut history = history::History::default();
    let state_file = PathBuf::from(args.next().expect("state directory")).join("states.json");
    let mut watching = false;
    for line in io::stdin().lock().lines() {
        let Ok(request) = serde_json::from_str::<Value>(&line?) else {
            eprintln!("Invalid service request");
            continue;
        };
        let service = request["service"].as_str().unwrap_or_default();
        let result = match service {
            "activities" if request["op"] == "start" => {
                if !watching {
                    watching = true;
                    std::thread::spawn(|| {
                        if let Err(e) = howdy::run() {
                            eprintln!("Howdy events unavailable: {e}");
                        }
                    });
                    std::thread::spawn(|| {
                        if let Err(e) = downloads::run() {
                            eprintln!("Downloads unavailable: {e}");
                        }
                    });
                    std::thread::spawn(|| {
                        if let Err(e) = agents::run() {
                            emit("activities", Err(e))
                        }
                    });
                }
                continue;
            }
            "calendar" => {
                if calendar_tx.send(request).is_err() {
                    emit("calendar", Err("Calendar worker unavailable".into()));
                }
                continue;
            }
            "history" => history.handle(&history_file, &request),
            "state" => state(&state_file, &request),
            _ => Err("Unknown service".into()),
        };
        emit(service, result);
    }
    drop(calendar_tx);
    let _ = calendar_thread.join();
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn state_round_trip() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("states.json");
        let read = json!({"op":"load"});
        assert_eq!(state(&path, &read).unwrap()["state"], json!({}));
        for i in 0..50 {
            let data = json!({"value":i,"name":"L'été\nViệt"});
            state(&path, &json!({"op":"save","state":data})).unwrap();
            assert_eq!(state(&path, &read).unwrap()["state"], data);
        }
        std::fs::write(&path, "broken").unwrap();
        assert!(state(&path, &read).is_err());
        assert_eq!(std::fs::read_to_string(path).unwrap(), "broken");
    }
}
