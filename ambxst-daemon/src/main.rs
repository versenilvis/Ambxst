mod sys_resources;
mod recorder;
mod hypr;
mod backlight;
mod desktop;
mod usage;
mod watchdog;
mod clipboard;
mod app_search;
mod link_preview;
mod tools;
mod network;
mod file_search;
mod power_profile;
mod emoji;
mod bluetooth;

use std::sync::{Arc, Mutex};
use std::path::Path;
use tokio::net::{UnixListener, UnixStream};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::sync::mpsc;
use serde::{Deserialize, Serialize};

#[derive(Deserialize, Debug)]
#[serde(tag = "type")]
enum ClientCommand {
    #[serde(rename = "fetch_link_preview")]
    FetchLinkPreview { url: String },
    #[serde(rename = "record_usage")]
    RecordUsage { app_id: String },
    #[serde(rename = "get_top_apps")]
    GetTopApps { limit: usize },
    #[serde(rename = "execute_desktop")]
    ExecuteDesktop { path: String },
    #[serde(rename = "trash_file")]
    TrashFile { path: String },
    #[serde(rename = "get_desktop")]
    GetDesktop,
    #[serde(rename = "hypr_snapshot")]
    HyprSnapshot,
    #[serde(rename = "get_resources")]
    GetResources,
    #[serde(rename = "set_resources_active")]
    SetResourcesActive { active: bool },
    #[serde(rename = "init_clipboard")]
    InitClipboard {
        #[serde(default)]
        _db_path: Option<String>,
        #[serde(default)]
        _data_dir: Option<String>,
    },
    #[serde(rename = "list_clipboard")]
    ListClipboard { limit: i64, offset: i64 },
    #[serde(rename = "delete_clipboard")]
    DeleteClipboard { id: i64 },
    #[serde(rename = "clear_clipboard")]
    ClearClipboard,
    #[serde(rename = "toggle_pin_clipboard")]
    TogglePinClipboard { id: i64 },
    #[serde(rename = "set_alias_clipboard")]
    SetAliasClipboard { id: i64, alias: String },
    #[serde(rename = "swap_clipboard")]
    SwapClipboard { id1: i64, id2: i64 },
    #[serde(rename = "copy_to_clipboard")]
    CopyToClipboard { id: i64 },
    #[serde(rename = "get_content_clipboard")]
    GetContentClipboard { id: i64 },
    #[serde(rename = "search_clipboard")]
    SearchClipboard { query: String },
    #[serde(rename = "search_apps")]
    SearchApps { query: String },
    #[serde(rename = "search_files")]
    SearchFiles { query: String },
    #[serde(rename = "search_emojis")]
    SearchEmojis {
        query: String,
        #[serde(default)]
        limit: Option<usize>,
    },
    #[serde(rename = "get_all_emojis")]
    GetAllEmojis,
    #[serde(rename = "get_power_profile")]
    GetPowerProfile,
    #[serde(rename = "set_power_profile")]
    SetPowerProfile { profile: String },
    #[serde(rename = "get_bluetooth")]
    GetBluetooth,
    #[serde(rename = "get_network")]
    GetNetwork,
    #[serde(rename = "rescan_wifi")]
    RescanWifi,
    #[serde(rename = "bluetooth_action")]
    BluetoothAction {
        action: String,
        #[serde(default)]
        address: Option<String>,
        #[serde(default)]
        enabled: Option<bool>,
    },
    #[serde(rename = "colorpicker")]
    Colorpicker,
    #[serde(rename = "ocr")]
    Ocr { langs: Vec<String> },
    #[serde(rename = "qr_scan")]
    QrScan,
}

#[derive(Serialize, Clone, Debug)]
struct ServerEvent<T> {
    r#type: String,
    data: T,
}

struct AppState {
    sys_monitor: sys_resources::SysMonitor,
    usage_tracker: usage::UsageTracker,
    desktop_items: Vec<desktop::DesktopItem>,
    clients: Vec<mpsc::UnboundedSender<String>>,
    clipboard_mgr: Option<Arc<clipboard::ClipboardManager>>,
    app_searcher: app_search::AppSearcher,
    file_searcher: Arc<tokio::sync::Mutex<file_search::FileSearcher>>,
    emoji_mgr: Arc<emoji::EmojiManager>,
    power_mgr: Arc<power_profile::PowerProfileManager>,
    resources_active: bool,
    recording: Option<String>,
}

type SharedState = Arc<Mutex<AppState>>;

fn init_clipboard_if_needed(state: &SharedState, _db_path: Option<&str>, _data_dir: Option<&str>) {
    let mut s = state.lock().unwrap();
    if s.clipboard_mgr.is_none() {
        let home = std::env::var("HOME").unwrap_or_else(|_| "/home/verse".to_string());
        let default_db = format!("{}/.local/share/Ambxst/clipboard.db", home);
        let default_bin = format!("{}/.local/share/Ambxst/clipboard-data", home);
        let db_p = Path::new(&default_db).to_path_buf();
        let bin_p = Path::new(&default_bin).to_path_buf();
        match clipboard::ClipboardManager::new(&db_p, &bin_p) {
            Ok(mgr) => {
                let mgr_arc = Arc::new(mgr);
                s.clipboard_mgr = Some(mgr_arc.clone());

                let state_clone = state.clone();
                let (tx, mut rx) = mpsc::unbounded_channel::<()>();
                clipboard::spawn_watcher(mgr_arc, tx);

                tokio::spawn(async move {
                    while let Some(()) = rx.recv().await {
                        let items = {
                            let s_guard = state_clone.lock().unwrap();
                            if let Some(ref m) = s_guard.clipboard_mgr {
                                m.list(50, 0).ok()
                            } else {
                                None
                            }
                        };
                        if let Some(items_list) = items {
                            let event = ServerEvent {
                                r#type: "clipboard".to_string(),
                                data: items_list,
                            };
                            if let Ok(msg) = serde_json::to_string(&event) {
                                let mut s_guard = state_clone.lock().unwrap();
                                broadcast_message(&mut s_guard.clients, msg);
                            }
                        }
                    }
                });
            }
            Err(e) => {
                eprintln!("failed to init clipboard manager: {}", e);
            }
        }
    }
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    #[cfg(target_os = "linux")]
    if std::env::var("AMBXST_PARENT_DEATH").is_ok() || std::env::args().any(|a| a == "--die-with-parent") {
        unsafe {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
        }
    }

    // determine socket path
    let runtime_dir = std::env::var("XDG_RUNTIME_DIR")
        .unwrap_or_else(|_| format!("/tmp"));
    let lock_path = Path::new(&runtime_dir).join("ambxst-daemon.lock");
    let my_pid = std::process::id();

    if let Ok(content) = std::fs::read_to_string(&lock_path) {
        if let Ok(old_pid) = content.trim().parse::<i32>() {
            if old_pid > 0 && old_pid as u32 != my_pid {
                println!("Killing old ambxst-daemon instance (PID {})", old_pid);
                unsafe { libc::kill(old_pid, libc::SIGTERM); }
                std::thread::sleep(std::time::Duration::from_millis(200));
                unsafe { libc::kill(old_pid, libc::SIGKILL); }
            }
        }
    }

    use std::os::unix::io::AsRawFd;
    let lock_file = std::fs::OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .open(&lock_path)?;
    let _ = unsafe { libc::flock(lock_file.as_raw_fd(), libc::LOCK_EX) };
    let _ = std::fs::write(&lock_path, format!("{}", my_pid));

    let socket_path = Path::new(&runtime_dir).join("ambxst-daemon.sock");

    // clean up old socket
    if socket_path.exists() {
        let _ = std::fs::remove_file(&socket_path);
    }

    let listener = UnixListener::bind(&socket_path)?;
    println!("ambxst-daemon listening on {}", socket_path.display());

    // setup shared state
    let emoji_mgr = Arc::new(emoji::EmojiManager::new());
    let power_mgr = Arc::new(power_profile::PowerProfileManager::new());

    let state = Arc::new(Mutex::new(AppState {
        sys_monitor: sys_resources::SysMonitor::new(),
        usage_tracker: usage::UsageTracker::new(),
        desktop_items: Vec::new(),
        clients: Vec::new(),
        clipboard_mgr: None,
        app_searcher: app_search::AppSearcher::new(),
        file_searcher: Default::default(),
        emoji_mgr: emoji_mgr.clone(),
        power_mgr: power_mgr.clone(),
        resources_active: false,
        recording: None,
    }));

    init_clipboard_if_needed(&state, None, None);

    // start dbus watchdog
    watchdog::spawn_dbus_watchdog();

    // start desktop watcher
    let state_clone = state.clone();
    let mut desktop_watcher = desktop::DesktopWatcher::new(move |items| {
        let mut s = state_clone.lock().unwrap();
        s.desktop_items = items.clone();
        
        // broadcast desktop update
        let event = ServerEvent {
            r#type: "desktop".to_string(),
            data: items,
        };
        if let Ok(msg) = serde_json::to_string(&event) {
            broadcast_message(&mut s.clients, msg);
        }
    });
    let thumbnail_state = state.clone();
    if let Err(e) = desktop_watcher.start(move |path| {
        let msg = serde_json::json!({"type": "thumbnail_ready", "data": path.to_string_lossy()});
        broadcast_message(&mut thumbnail_state.lock().unwrap().clients, msg.to_string());
    }) {
        eprintln!("failed to start desktop watcher: {}", e);
    }
    let desktop_watcher = Arc::new(desktop_watcher);

    if let Ok(mut devices) = std::fs::read_dir("/sys/class/backlight") {
        // With multiple controllers let brightnessctl select the correct device.
        if let (Some(Ok(device)), None) = (devices.next(), devices.next()) {
            let screen_state = state.clone();
            std::thread::spawn(move || {
                let result = backlight::watch(&device.path(), |value, max| {
                    let msg = serde_json::json!({
                        "type": "backlight", "data": {"value": value, "max": max}
                    });
                    broadcast_message(&mut screen_state.lock().unwrap().clients, msg.to_string());
                });
                if let Err(err) = result {
                    eprintln!("Backlight events unavailable: {err}");
                }
            });
        }
    }

    let recorder_state = state.clone();
    tokio::spawn(async move {
        let mut monitor = recorder::Recorder::default();
        use futures_util::StreamExt;
        use tokio::time::{sleep, timeout, Duration};
        let mut launches = recorder::launches();
        let mut first = true;
        loop {
            let active = recorder_state.lock().unwrap().recording.is_some();
            if first || active || launches.is_none() {
                first = false;
                sleep(Duration::from_secs(1)).await;
            } else if let Some(events) = launches.as_mut() {
                // A periodic fallback covers wrappers, replacement binaries and missed opens.
                match timeout(Duration::from_secs(10), events.next()).await {
                    Ok(Some(Ok(event))) if event.mask.contains(inotify::EventMask::OPEN) => {
                        sleep(Duration::from_millis(80)).await;
                    }
                    Ok(_) => launches = recorder::launches(),
                    Err(_) => {}
                }
            }
            if recorder_state.lock().unwrap().clients.is_empty() {
                continue;
            }
            let elapsed = monitor.elapsed();
            let mut s = recorder_state.lock().unwrap();
            if s.recording != elapsed {
                s.recording = elapsed;
                let msg = serde_json::json!({"type": "recording", "data": s.recording});
                broadcast_message(&mut s.clients, msg.to_string());
            }
        }
    });

    // spawn resource monitor loop (on-demand when a UI consumer is visible)
    let state_clone = state.clone();
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(tokio::time::Duration::from_secs(2));
        loop {
            interval.tick().await;
            let mut s = state_clone.lock().unwrap();
            if !s.resources_active || s.clients.is_empty() {
                continue;
            }

            // default monitor root partition /
            let stats = s.sys_monitor.get_stats(&["/".to_string()]);
            let event = ServerEvent {
                r#type: "system_resources".to_string(),
                data: stats,
            };
            if let Ok(msg) = serde_json::to_string(&event) {
                broadcast_message(&mut s.clients, msg);
            }
        }
    });

    let (net_tx, mut net_rx) = tokio::sync::mpsc::channel(32);
    let state_clone = state.clone();
    tokio::spawn(async move {
        while let Some(msg) = net_rx.recv().await {
            let mut s = state_clone.lock().unwrap();
            broadcast_message(&mut s.clients, msg);
        }
    });
    
    tokio::spawn(async move {
        if let Err(e) = network::monitor_network(net_tx).await {
            eprintln!("Network monitor error: {}", e);
        }
    });

    let (power_tx, mut power_rx) = tokio::sync::mpsc::channel(32);
    let state_clone = state.clone();
    tokio::spawn(async move {
        while let Some(msg) = power_rx.recv().await {
            let mut s = state_clone.lock().unwrap();
            broadcast_message(&mut s.clients, msg);
        }
    });

    tokio::spawn(async move {
        if let Err(e) = power_profile::monitor_power_profiles(power_tx).await {
            eprintln!("Power profile monitor error: {}", e);
        }
    });

    let (bt_tx, mut bt_rx) = tokio::sync::mpsc::channel(32);
    let state_clone = state.clone();
    tokio::spawn(async move {
        while let Some(msg) = bt_rx.recv().await {
            let mut s = state_clone.lock().unwrap();
            broadcast_message(&mut s.clients, msg);
        }
    });

    tokio::spawn(async move {
        if let Err(e) = bluetooth::monitor_bluetooth(bt_tx).await {
            eprintln!("Bluetooth monitor error: {}", e);
        }
    });

    // accept client connections
    loop {
        if let Ok((stream, _)) = listener.accept().await {
            let state = state.clone();
            let desktop_watcher = desktop_watcher.clone();
            tokio::spawn(async move {
                handle_client(stream, state, desktop_watcher).await;
            });
        }
    }
}

fn broadcast_message(clients: &mut Vec<mpsc::UnboundedSender<String>>, msg: String) {
    let msg_with_newline = format!("{}\n", msg);
    clients.retain(|tx| {
        tx.send(msg_with_newline.clone()).is_ok()
    });
}

async fn handle_client(
    stream: UnixStream,
    state: SharedState,
    desktop_watcher: Arc<desktop::DesktopWatcher>,
) {
    let (rx, mut tx) = stream.into_split();
    let reader = BufReader::new(rx);
    let mut lines = reader.lines();

    // setup channel for sending events to this specific client
    let (client_tx, mut client_rx) = mpsc::unbounded_channel::<String>();
    
    // add to client list and send initial state
    {
        let mut s = state.lock().unwrap();
        s.clients.push(client_tx.clone());
        let recording = serde_json::json!({"type": "recording", "data": s.recording});
        let _ = client_tx.send(format!("{recording}\n"));

        // send initial desktop items
        let event = ServerEvent {
            r#type: "desktop".to_string(),
            data: s.desktop_items.clone(),
        };
        if let Ok(msg) = serde_json::to_string(&event) {
            let _ = client_tx.send(format!("{}\n", msg));
        }

        // send initial top apps
        let top_apps = s.usage_tracker.get_top_apps(15);
        let event = ServerEvent {
            r#type: "top_apps".to_string(),
            data: top_apps,
        };
        if let Ok(msg) = serde_json::to_string(&event) {
            let _ = client_tx.send(format!("{}\n", msg));
        }

        // send initial power profile
        let power_mgr = s.power_mgr.clone();
        let client_tx_power = client_tx.clone();
        tokio::spawn(async move {
            let info = power_mgr.get_info().await;
            let event = ServerEvent {
                r#type: "power_profile".to_string(),
                data: info,
            };
            if let Ok(msg) = serde_json::to_string(&event) {
                let _ = client_tx_power.send(format!("{}\n", msg));
            }
        });

        // send initial bluetooth state
        let client_tx_bt = client_tx.clone();
        tokio::spawn(async move {
            if let Ok(conn) = zbus::Connection::system().await {
                let bt_state = bluetooth::get_bluetooth_state(&conn).await;
                let event = ServerEvent {
                    r#type: "bluetooth_state".to_string(),
                    data: bt_state,
                };
                if let Ok(msg) = serde_json::to_string(&event) {
                    let _ = client_tx_bt.send(format!("{}\n", msg));
                }
            }
        });

        // send initial network state
        let client_tx_net = client_tx.clone();
        tokio::spawn(async move {
            if let Ok(conn) = zbus::Connection::system().await {
                let net_state = network::get_network_state(&conn).await;
                let event = ServerEvent {
                    r#type: "network_state".to_string(),
                    data: net_state,
                };
                if let Ok(msg) = serde_json::to_string(&event) {
                    let _ = client_tx_net.send(format!("{}\n", msg));
                }
            }
        });
    }

    // task for writing outgoing events to the socket
    tokio::spawn(async move {
        while let Some(msg) = client_rx.recv().await {
            if tx.write_all(msg.as_bytes()).await.is_err() {
                break;
            }
        }
    });

    let mut file_query: Option<tokio::task::JoinHandle<()>> = None;
    // read incoming commands from client
    while let Ok(Some(line)) = lines.next_line().await {
        if let Ok(cmd) = serde_json::from_str::<ClientCommand>(&line) {
            match cmd {
                ClientCommand::FetchLinkPreview { url } => {
                    let client_tx = client_tx.clone();
                    tokio::spawn(async move {
                        let data = link_preview::fetch_preview(&url).await;
                        let event = ServerEvent {
                            r#type: "link_preview".to_string(),
                            data: serde_json::to_value(&data).unwrap_or(serde_json::Value::Null),
                        };
                        if let Ok(msg) = serde_json::to_string(&event) {
                            let _ = client_tx.send(format!("{}\n", msg));
                        }
                    });
                }
                ClientCommand::RecordUsage { app_id } => {
                    let mut s = state.lock().unwrap();
                    s.usage_tracker.record_usage(app_id);
                    
                    // broadcast new top apps
                    let top_apps = s.usage_tracker.get_top_apps(15);
                    let event = ServerEvent {
                        r#type: "top_apps".to_string(),
                        data: top_apps,
                    };
                    if let Ok(msg) = serde_json::to_string(&event) {
                        // send to all clients
                        broadcast_message(&mut s.clients, msg);
                    }
                }
                ClientCommand::GetTopApps { limit } => {
                    let s = state.lock().unwrap();
                    let top_apps = s.usage_tracker.get_top_apps(limit);
                    let event = ServerEvent {
                        r#type: "top_apps".to_string(),
                        data: top_apps,
                    };
                    if let Ok(msg) = serde_json::to_string(&event) {
                        let _ = client_tx.send(format!("{}\n", msg));
                    }
                }
                ClientCommand::SearchApps { query } => {
                    let results = {
                        let s = state.lock().unwrap();
                        s.app_searcher.search(&query)
                    };
                    let event = ServerEvent {
                        r#type: "app_search_results".to_string(),
                        data: results,
                    };
                    if let Ok(msg) = serde_json::to_string(&event) {
                        let _ = client_tx.send(format!("{}\n", msg));
                    }
                }
                ClientCommand::SearchFiles { query } => {
                    if let Some(pending) = file_query.take() {
                        pending.abort();
                    }
                    let searcher = state.lock().unwrap().file_searcher.clone();
                    let tx = client_tx.clone();
                    file_query = Some(tokio::spawn(async move {
                        // Superseded queries can be cancelled while the first scan runs.
                        let mut picker = searcher.lock_owned().await;
                        let result = tokio::task::spawn_blocking(move || picker.search(&query, 50)).await;
                        if let Ok(data) = result {
                            let event = ServerEvent {
                                r#type: "file_search_results".to_string(),
                                data,
                            };
                            if let Ok(msg) = serde_json::to_string(&event) {
                                let _ = tx.send(format!("{msg}\n"));
                            }
                        }
                    }));
                }
                ClientCommand::SearchEmojis { query, limit } => {
                    let emoji_mgr = {
                        let s = state.lock().unwrap();
                        s.emoji_mgr.clone()
                    };
                    let client_tx = client_tx.clone();
                    tokio::spawn(async move {
                        let results = emoji_mgr.search(&query, limit.unwrap_or(80));
                        let event = ServerEvent {
                            r#type: "emoji_search_results".to_string(),
                            data: results,
                        };
                        if let Ok(msg) = serde_json::to_string(&event) {
                            let _ = client_tx.send(format!("{}\n", msg));
                        }
                    });
                }
                ClientCommand::GetAllEmojis => {
                    let emoji_mgr = {
                        let s = state.lock().unwrap();
                        s.emoji_mgr.clone()
                    };
                    let client_tx = client_tx.clone();
                    tokio::spawn(async move {
                        let grouped = emoji_mgr.get_all_grouped();
                        let event = ServerEvent {
                            r#type: "emoji_groups".to_string(),
                            data: grouped,
                        };
                        if let Ok(msg) = serde_json::to_string(&event) {
                            let _ = client_tx.send(format!("{}\n", msg));
                        }
                    });
                }
                ClientCommand::GetPowerProfile => {
                    let power_mgr = {
                        let s = state.lock().unwrap();
                        s.power_mgr.clone()
                    };
                    let client_tx = client_tx.clone();
                    tokio::spawn(async move {
                        let info = power_mgr.get_info().await;
                        let event = ServerEvent {
                            r#type: "power_profile".to_string(),
                            data: info,
                        };
                        if let Ok(msg) = serde_json::to_string(&event) {
                            let _ = client_tx.send(format!("{}\n", msg));
                        }
                    });
                }
                ClientCommand::SetPowerProfile { profile } => {
                    let power_mgr = {
                        let s = state.lock().unwrap();
                        s.power_mgr.clone()
                    };
                    let state_clone = state.clone();
                    tokio::spawn(async move {
                        if power_mgr.set_profile(&profile).await.is_ok() {
                            let info = power_mgr.get_info().await;
                            let event = ServerEvent {
                                r#type: "power_profile".to_string(),
                                data: info,
                            };
                            if let Ok(msg) = serde_json::to_string(&event) {
                                let mut s = state_clone.lock().unwrap();
                                broadcast_message(&mut s.clients, msg);
                            }
                        }
                    });
                }
                ClientCommand::GetBluetooth => {
                    let client_tx_bt = client_tx.clone();
                    tokio::spawn(async move {
                        if let Ok(conn) = zbus::Connection::system().await {
                            let bt_state = bluetooth::get_bluetooth_state(&conn).await;
                            let event = ServerEvent {
                                r#type: "bluetooth_state".to_string(),
                                data: bt_state,
                            };
                            if let Ok(msg) = serde_json::to_string(&event) {
                                let _ = client_tx_bt.send(format!("{}\n", msg));
                            }
                        }
                    });
                }
                ClientCommand::GetNetwork => {
                    let client_tx_net = client_tx.clone();
                    tokio::spawn(async move {
                        if let Ok(conn) = zbus::Connection::system().await {
                            let net_state = network::get_network_state(&conn).await;
                            let event = ServerEvent {
                                r#type: "network_state".to_string(),
                                data: net_state,
                            };
                            if let Ok(msg) = serde_json::to_string(&event) {
                                let _ = client_tx_net.send(format!("{}\n", msg));
                            }
                        }
                    });
                }
                ClientCommand::RescanWifi => {
                    tokio::spawn(async move {
                        network::request_scan().await;
                    });
                }
                ClientCommand::BluetoothAction { action, address, enabled } => {
                    tokio::spawn(async move {
                        bluetooth::handle_action(&action, address.as_deref(), enabled).await;
                    });
                }
                ClientCommand::Colorpicker => {
                    tools::colorpicker();
                }
                ClientCommand::Ocr { langs } => {
                    tools::ocr(langs);
                }
                ClientCommand::QrScan => {
                    tools::qr_scan();
                }
                ClientCommand::ExecuteDesktop { path } => {
                    desktop_watcher.execute_file(&path);
                }
                ClientCommand::TrashFile { path } => {
                    desktop_watcher.trash_file(&path);
                }
                ClientCommand::GetDesktop => {
                    let s = state.lock().unwrap();
                    let event = ServerEvent {
                        r#type: "desktop".to_string(),
                        data: s.desktop_items.clone(),
                    };
                    if let Ok(msg) = serde_json::to_string(&event) {
                        let _ = client_tx.send(format!("{}\n", msg));
                    }
                }
                ClientCommand::HyprSnapshot => {
                    let tx = client_tx.clone();
                    tokio::task::spawn_blocking(move || {
                        let read = |cmd| -> Option<serde_json::Value> {
                            serde_json::from_slice(&hypr::request(cmd).ok()?).ok()
                        };
                        let msg = serde_json::json!({
                            "type": "hypr_snapshot",
                            "data": {"clients": read("j/clients"), "monitors": read("j/monitors")}
                        });
                        let _ = tx.send(format!("{msg}\n"));
                    });
                }
                ClientCommand::GetResources => {
                    let mut s = state.lock().unwrap();
                    let stats = s.sys_monitor.get_stats(&["/".to_string()]);
                    let event = ServerEvent {
                        r#type: "system_resources".to_string(),
                        data: stats,
                    };
                    if let Ok(msg) = serde_json::to_string(&event) {
                        let _ = client_tx.send(format!("{}\n", msg));
                    }
                }
                ClientCommand::SetResourcesActive { active } => {
                    let mut s = state.lock().unwrap();
                    let was_active = s.resources_active;
                    s.resources_active = active;
                    if active && !was_active {
                        let stats = s.sys_monitor.get_stats(&["/".to_string()]);
                        let event = ServerEvent {
                            r#type: "system_resources".to_string(),
                            data: stats,
                        };
                        if let Ok(msg) = serde_json::to_string(&event) {
                            let _ = client_tx.send(format!("{}\n", msg));
                        }
                    }
                }
                ClientCommand::InitClipboard { .. } => {
                    init_clipboard_if_needed(&state, None, None);
                }
                ClientCommand::ListClipboard { limit, offset } => {
                    init_clipboard_if_needed(&state, None, None);
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let client_tx = client_tx.clone();
                        tokio::spawn(async move {
                            if let Ok(items) = mgr.list(limit, offset) {
                                let event = ServerEvent {
                                    r#type: "clipboard".to_string(),
                                    data: items,
                                };
                                if let Ok(msg) = serde_json::to_string(&event) {
                                    let _ = client_tx.send(format!("{}\n", msg));
                                }
                            }
                        });
                    }
                }
                ClientCommand::SearchClipboard { query } => {
                    init_clipboard_if_needed(&state, None, None);
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let client_tx = client_tx.clone();
                        tokio::spawn(async move {
                            if let Ok(items) = mgr.search_fuzzy(&query) {
                                let event = ServerEvent {
                                    r#type: "clipboard".to_string(),
                                    data: items,
                                };
                                if let Ok(msg) = serde_json::to_string(&event) {
                                    let _ = client_tx.send(format!("{}\n", msg));
                                }
                            }
                        });
                    }
                }
                ClientCommand::DeleteClipboard { id } => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let state_clone = state.clone();
                        tokio::spawn(async move {
                            if let Ok(Some(hash)) = mgr.delete(id) {
                                clipboard::clear_system_clipboard_if_matches(&hash);
                                if let Ok(items) = mgr.list(50, 0) {
                                    let event = ServerEvent {
                                        r#type: "clipboard".to_string(),
                                        data: items,
                                    };
                                    if let Ok(msg) = serde_json::to_string(&event) {
                                        let mut s = state_clone.lock().unwrap();
                                        broadcast_message(&mut s.clients, msg);
                                    }
                                }
                            }
                        });
                    }
                }
                ClientCommand::ClearClipboard => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let state_clone = state.clone();
                        tokio::spawn(async move {
                            if mgr.clear().is_ok() {
                                if let Ok(items) = mgr.list(50, 0) {
                                    let event = ServerEvent {
                                        r#type: "clipboard".to_string(),
                                        data: items,
                                    };
                                    if let Ok(msg) = serde_json::to_string(&event) {
                                        let mut s = state_clone.lock().unwrap();
                                        broadcast_message(&mut s.clients, msg);
                                    }
                                }
                            }
                        });
                    }
                }
                ClientCommand::TogglePinClipboard { id } => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let state_clone = state.clone();
                        tokio::spawn(async move {
                            if mgr.toggle_pin(id).is_ok() {
                                if let Ok(items) = mgr.list(50, 0) {
                                    let event = ServerEvent {
                                        r#type: "clipboard".to_string(),
                                        data: items,
                                    };
                                    if let Ok(msg) = serde_json::to_string(&event) {
                                        let mut s = state_clone.lock().unwrap();
                                        broadcast_message(&mut s.clients, msg);
                                    }
                                }
                            }
                        });
                    }
                }
                ClientCommand::SetAliasClipboard { id, alias } => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let state_clone = state.clone();
                        tokio::spawn(async move {
                            if mgr.set_alias(id, Some(alias)).is_ok() {
                                if let Ok(items) = mgr.list(50, 0) {
                                    let event = ServerEvent {
                                        r#type: "clipboard".to_string(),
                                        data: items,
                                    };
                                    if let Ok(msg) = serde_json::to_string(&event) {
                                        let mut s = state_clone.lock().unwrap();
                                        broadcast_message(&mut s.clients, msg);
                                    }
                                }
                            }
                        });
                    }
                }
                ClientCommand::SwapClipboard { id1, id2 } => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let state_clone = state.clone();
                        tokio::spawn(async move {
                            if mgr.swap(id1, id2).is_ok() {
                                if let Ok(items) = mgr.list(50, 0) {
                                    let event = ServerEvent {
                                        r#type: "clipboard".to_string(),
                                        data: items,
                                    };
                                    if let Ok(msg) = serde_json::to_string(&event) {
                                        let mut s = state_clone.lock().unwrap();
                                        broadcast_message(&mut s.clients, msg);
                                    }
                                }
                            }
                        });
                    }
                }
                ClientCommand::CopyToClipboard { id } => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        tokio::spawn(async move {
                            if let Ok(Some(item)) = mgr.get_item(id) {
                                if let Err(e) = clipboard::copy_to_clipboard(item).await {
                                    eprintln!("Clipboard copy failed: {e}");
                                }
                            }
                        });
                    }
                }
                ClientCommand::GetContentClipboard { id } => {
                    let mgr = {
                        let s = state.lock().unwrap();
                        s.clipboard_mgr.clone()
                    };
                    if let Some(mgr) = mgr {
                        let client_tx = client_tx.clone();
                        tokio::spawn(async move {
                            if let Ok(content) = mgr.get_full_content(id) {
                                let event = ServerEvent {
                                    r#type: "clipboard_content".to_string(),
                                    data: serde_json::json!({
                                        "id": id.to_string(),
                                        "content": content
                                    }),
                                };
                                if let Ok(msg) = serde_json::to_string(&event) {
                                    let _ = client_tx.send(format!("{}\n", msg));
                                }
                            }
                        });
                    }
                }
            }
        }
    }
}
