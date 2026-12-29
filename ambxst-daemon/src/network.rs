use std::collections::HashMap;
use std::time::Duration;
use futures::stream::StreamExt;
use serde::Serialize;
use tokio::sync::mpsc;
use zbus::zvariant::OwnedObjectPath;
use zbus::{Connection, MatchRule, MessageStream};

#[derive(Serialize, Clone, Debug)]
pub struct WifiApInfo {
    pub active: bool,
    pub strength: u8,
    pub frequency: u32,
    pub ssid: String,
    pub bssid: String,
    pub security: String,
}

#[derive(Serialize, Clone, Debug)]
pub struct NetworkState {
    pub wifi_enabled: bool,
    pub wifi: bool,
    pub ethernet: bool,
    pub wifi_status: String,
    pub network_name: String,
    pub network_strength: i32,
    pub networks: Vec<WifiApInfo>,
}

const NM_SERVICE: &str = "org.freedesktop.NetworkManager";
const NM_PATH: &str = "/org/freedesktop/NetworkManager";
const NM_IFACE: &str = "org.freedesktop.NetworkManager";
const NM_DEV_IFACE: &str = "org.freedesktop.NetworkManager.Device";
const NM_WIRELESS_IFACE: &str = "org.freedesktop.NetworkManager.Device.Wireless";
const NM_AP_IFACE: &str = "org.freedesktop.NetworkManager.AccessPoint";
const NM_ACTIVE_CONN_IFACE: &str = "org.freedesktop.NetworkManager.Connection.Active";

pub async fn get_network_state(conn: &Connection) -> NetworkState {
    let mut state = NetworkState {
        wifi_enabled: false,
        wifi: false,
        ethernet: false,
        wifi_status: "disconnected".to_string(),
        network_name: String::new(),
        network_strength: 0,
        networks: Vec::new(),
    };

    let nm = match zbus::Proxy::new(conn, NM_SERVICE, NM_PATH, NM_IFACE).await {
        Ok(p) => p,
        Err(_) => return state,
    };

    state.wifi_enabled = nm.get_property::<bool>("WirelessEnabled").await.unwrap_or(false);
    let connectivity: u32 = nm.get_property("Connectivity").await.unwrap_or(4);

    // read active wireless connection name (skip tailscale0 / docker0 / bridges)
    if let Ok(active_conns) = nm.get_property::<Vec<OwnedObjectPath>>("ActiveConnections").await {
        for ac_path in active_conns {
            if let Ok(ac) = zbus::Proxy::new(conn, NM_SERVICE, ac_path, NM_ACTIVE_CONN_IFACE).await {
                let ac_state: u32 = ac.get_property("State").await.unwrap_or(0);
                let ac_type: String = ac.get_property("Type").await.unwrap_or_default();
                if ac_state == 2 && ac_type == "802-11-wireless" {
                    if let Ok(id) = ac.get_property::<String>("Id").await {
                        state.network_name = id;
                        break;
                    }
                }
            }
        }
    }

    let devices: Vec<OwnedObjectPath> = match nm.call("GetAllDevices", &()).await {
        Ok(d) => d,
        Err(_) => return state,
    };

    let mut wireless_path: Option<OwnedObjectPath> = None;

    for dev_path in devices {
        if let Ok(dev) = zbus::Proxy::new(conn, NM_SERVICE, dev_path.clone(), NM_DEV_IFACE).await {
            let dev_type: u32 = dev.get_property("DeviceType").await.unwrap_or(0);
            let dev_state: u32 = dev.get_property("State").await.unwrap_or(0);

            if dev_type == 1 && dev_state == 100 {
                state.ethernet = true;
            } else if dev_type == 2 && wireless_path.is_none() {
                wireless_path = Some(dev_path);
                if !state.wifi_enabled || dev_state <= 20 {
                    state.wifi_status = "disabled".to_string();
                } else if dev_state == 100 {
                    state.wifi = true;
                    state.wifi_status = if connectivity == 3 {
                        "limited".to_string()
                    } else {
                        "connected".to_string()
                    };
                } else if (40..=90).contains(&dev_state) {
                    state.wifi_status = "connecting".to_string();
                } else {
                    state.wifi_status = "disconnected".to_string();
                }
            }
        }
    }

    if !state.wifi_enabled {
        state.wifi_status = "disabled".to_string();
        state.wifi = false;
        return state;
    }

    if let Some(w_path) = wireless_path {
        if let Ok(wireless) = zbus::Proxy::new(conn, NM_SERVICE, w_path, NM_WIRELESS_IFACE).await {
            let active_ap_path: Option<OwnedObjectPath> = wireless.get_property("ActiveAccessPoint").await.ok();
            let active_ap_str = active_ap_path
                .as_ref()
                .map(|p| p.as_str().to_string())
                .unwrap_or_default();

            if let Ok(aps) = wireless.call::<_, _, Vec<OwnedObjectPath>>("GetAllAccessPoints", &()).await {
                let mut by_ssid: HashMap<String, WifiApInfo> = HashMap::new();

                for ap_path in aps {
                    let is_active = !active_ap_str.is_empty() && ap_path.as_str() == active_ap_str;
                    if let Ok(ap) = zbus::Proxy::new(conn, NM_SERVICE, ap_path, NM_AP_IFACE).await {
                        let raw_ssid: Vec<u8> = ap.get_property("Ssid").await.unwrap_or_default();
                        let ssid = String::from_utf8_lossy(&raw_ssid).trim().to_string();
                        if ssid.is_empty() {
                            continue;
                        }
                        let strength: u8 = ap.get_property("Strength").await.unwrap_or(0);
                        let frequency: u32 = ap.get_property("Frequency").await.unwrap_or(0);
                        let bssid: String = ap.get_property("HwAddress").await.unwrap_or_default();
                        let flags: u32 = ap.get_property("Flags").await.unwrap_or(0);
                        let wpa: u32 = ap.get_property("WpaFlags").await.unwrap_or(0);
                        let rsn: u32 = ap.get_property("RsnFlags").await.unwrap_or(0);

                        let security = if rsn > 0 {
                            "WPA2".to_string()
                        } else if wpa > 0 {
                            "WPA".to_string()
                        } else if flags > 0 {
                            "WEP".to_string()
                        } else {
                            String::new()
                        };

                        if is_active {
                            state.network_strength = strength as i32;
                            if state.network_name.is_empty() {
                                state.network_name = ssid.clone();
                            }
                        }

                        let candidate = WifiApInfo {
                            active: is_active,
                            strength,
                            frequency,
                            ssid: ssid.clone(),
                            bssid,
                            security,
                        };

                        match by_ssid.get(&ssid) {
                            Some(existing) if existing.active && !candidate.active => {}
                            Some(existing) if !candidate.active && existing.strength >= candidate.strength => {}
                            _ => {
                                by_ssid.insert(ssid, candidate);
                            }
                        }
                    }
                }

                let mut list: Vec<WifiApInfo> = by_ssid.into_values().collect();
                list.sort_by(|a, b| {
                    b.active
                        .cmp(&a.active)
                        .then_with(|| b.strength.cmp(&a.strength))
                });
                state.networks = list;
            }
        }
    }

    state
}

pub async fn request_scan() {
    if let Ok(conn) = Connection::system().await {
        if let Ok(nm) = zbus::Proxy::new(&conn, NM_SERVICE, NM_PATH, NM_IFACE).await {
            if let Ok(devices) = nm.call::<_, _, Vec<OwnedObjectPath>>("GetAllDevices", &()).await {
                for dev_path in devices {
                    if let Ok(dev) = zbus::Proxy::new(&conn, NM_SERVICE, dev_path.clone(), NM_DEV_IFACE).await {
                        if dev.get_property::<u32>("DeviceType").await.unwrap_or(0) == 2 {
                            if let Ok(w) = zbus::Proxy::new(&conn, NM_SERVICE, dev_path, NM_WIRELESS_IFACE).await {
                                let opts: HashMap<&str, zbus::zvariant::Value> = HashMap::new();
                                let _: zbus::Result<()> = w.call("RequestScan", &(opts,)).await;
                            }
                            break;
                        }
                    }
                }
            }
        }
    }
}

pub async fn monitor_network(tx: mpsc::Sender<String>) -> Result<(), Box<dyn std::error::Error>> {
    let connection = Connection::system().await?;

    let rule_props = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface("org.freedesktop.DBus.Properties")?
        .member("PropertiesChanged")?
        .sender(NM_SERVICE)?
        .build();

    let rule_nm_state = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface(NM_IFACE)?
        .member("StateChanged")?
        .sender(NM_SERVICE)?
        .build();

    let rule_ap_added = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface(NM_WIRELESS_IFACE)?
        .member("AccessPointAdded")?
        .sender(NM_SERVICE)?
        .build();

    let rule_ap_removed = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface(NM_WIRELESS_IFACE)?
        .member("AccessPointRemoved")?
        .sender(NM_SERVICE)?
        .build();

    let dbus = zbus::fdo::DBusProxy::new(&connection).await?;
    dbus.add_match_rule(rule_props).await?;
    dbus.add_match_rule(rule_nm_state).await?;
    dbus.add_match_rule(rule_ap_added).await?;
    dbus.add_match_rule(rule_ap_removed).await?;

    let mut stream = MessageStream::from(&connection);

    while let Some(msg) = stream.next().await {
        if !matches!(msg, Ok(m) if m.message_type() == zbus::MessageType::Signal) {
            continue;
        }
        // coalesce bursty NetworkManager signals
        tokio::time::sleep(Duration::from_millis(120)).await;
        while let Ok(Some(_)) = tokio::time::timeout(Duration::from_millis(5), stream.next()).await {}

        let net_state = get_network_state(&connection).await;
        let event = crate::ServerEvent {
            r#type: "network_state".to_string(),
            data: net_state,
        };
        if let Ok(json) = serde_json::to_string(&event) {
            let _ = tx.send(json).await;
        }
    }

    Ok(())
}
