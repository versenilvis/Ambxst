use std::collections::HashMap;
use std::time::Duration;
use futures::stream::StreamExt;
use serde::Serialize;
use tokio::sync::mpsc;
use zbus::fdo::ManagedObjects;
use zbus::names::OwnedInterfaceName;
use zbus::zvariant::{OwnedObjectPath, OwnedValue, Value};
use zbus::{Connection, MatchRule, MessageStream};

#[derive(Serialize, Clone, Debug)]
pub struct BluetoothDeviceInfo {
    pub address: String,
    pub name: String,
    pub icon: String,
    pub paired: bool,
    pub connected: bool,
    pub trusted: bool,
    pub battery: i32,
}

#[derive(Serialize, Clone, Debug)]
pub struct BluetoothState {
    pub enabled: bool,
    pub discovering: bool,
    pub devices: Vec<BluetoothDeviceInfo>,
}

fn get_iface<'a>(
    ifaces: &'a HashMap<OwnedInterfaceName, HashMap<String, OwnedValue>>,
    name: &str,
) -> Option<&'a HashMap<String, OwnedValue>> {
    ifaces.iter().find(|(k, _)| k.as_str() == name).map(|(_, v)| v)
}

fn get_str(props: &HashMap<String, OwnedValue>, key: &str) -> Option<String> {
    props.get(key).and_then(|v| match &**v {
        Value::Str(s) => Some(s.to_string()),
        _ => None,
    })
}

fn get_bool(props: &HashMap<String, OwnedValue>, key: &str) -> Option<bool> {
    props.get(key).and_then(|v| match &**v {
        Value::Bool(b) => Some(*b),
        _ => None,
    })
}

fn get_u8(props: &HashMap<String, OwnedValue>, key: &str) -> Option<u8> {
    props.get(key).and_then(|v| match &**v {
        Value::U8(n) => Some(*n),
        _ => None,
    })
}

pub async fn get_bluetooth_state(conn: &Connection) -> BluetoothState {
    let proxy = match zbus::fdo::ObjectManagerProxy::builder(conn)
        .destination("org.bluez")
        .and_then(|b| b.path("/"))
    {
        Ok(b) => match b.build().await {
            Ok(p) => p,
            Err(_) => {
                return BluetoothState {
                    enabled: false,
                    discovering: false,
                    devices: Vec::new(),
                };
            }
        },
        Err(_) => {
            return BluetoothState {
                enabled: false,
                discovering: false,
                devices: Vec::new(),
            };
        }
    };

    let objects: ManagedObjects = match proxy.get_managed_objects().await {
        Ok(o) => o,
        Err(_) => {
            return BluetoothState {
                enabled: false,
                discovering: false,
                devices: Vec::new(),
            };
        }
    };

    let mut enabled = false;
    let mut discovering = false;
    let mut devices = Vec::new();

    for (_path, ifaces) in &objects {
        if let Some(adapter) = get_iface(ifaces, "org.bluez.Adapter1") {
            if get_bool(adapter, "Powered").unwrap_or(false) {
                enabled = true;
            }
            if get_bool(adapter, "Discovering").unwrap_or(false) {
                discovering = true;
            }
        }
    }

    for (_path, ifaces) in &objects {
        if let Some(dev) = get_iface(ifaces, "org.bluez.Device1") {
            let address = get_str(dev, "Address").unwrap_or_default();
            if address.is_empty() {
                continue;
            }
            let name = get_str(dev, "Alias")
                .or_else(|| get_str(dev, "Name"))
                .unwrap_or_else(|| "Unknown".to_string());
            let icon = get_str(dev, "Icon").unwrap_or_else(|| "bluetooth".to_string());
            let paired = get_bool(dev, "Paired").unwrap_or(false);
            let connected = get_bool(dev, "Connected").unwrap_or(false);
            let trusted = get_bool(dev, "Trusted").unwrap_or(false);
            let battery = get_iface(ifaces, "org.bluez.Battery1")
                .and_then(|b| get_u8(b, "Percentage"))
                .map(|p| p as i32)
                .unwrap_or(-1);

            devices.push(BluetoothDeviceInfo {
                address,
                name,
                icon,
                paired,
                connected,
                trusted,
                battery,
            });
        }
    }

    BluetoothState {
        enabled,
        discovering,
        devices,
    }
}

async fn find_adapter_path(conn: &Connection) -> Option<OwnedObjectPath> {
    let proxy = zbus::fdo::ObjectManagerProxy::builder(conn)
        .destination("org.bluez")
        .ok()?
        .path("/")
        .ok()?
        .build()
        .await
        .ok()?;
    let objects: ManagedObjects = proxy.get_managed_objects().await.ok()?;
    for (path, ifaces) in objects {
        if get_iface(&ifaces, "org.bluez.Adapter1").is_some() {
            return Some(path);
        }
    }
    None
}

async fn find_device_path(conn: &Connection, address: &str) -> Option<(OwnedObjectPath, OwnedObjectPath)> {
    let proxy = zbus::fdo::ObjectManagerProxy::builder(conn)
        .destination("org.bluez")
        .ok()?
        .path("/")
        .ok()?
        .build()
        .await
        .ok()?;
    let objects: ManagedObjects = proxy.get_managed_objects().await.ok()?;
    let mut adapter_path = None;
    let mut device_path = None;
    for (path, ifaces) in &objects {
        if get_iface(ifaces, "org.bluez.Adapter1").is_some() && adapter_path.is_none() {
            adapter_path = Some(path.clone());
        }
        if let Some(dev) = get_iface(ifaces, "org.bluez.Device1") {
            if get_str(dev, "Address").as_deref() == Some(address) {
                device_path = Some(path.clone());
            }
        }
    }
    match (adapter_path, device_path) {
        (Some(a), Some(d)) => Some((a, d)),
        _ => None,
    }
}

pub async fn handle_action(action: &str, address: Option<&str>, enabled: Option<bool>) {
    let conn = match Connection::system().await {
        Ok(c) => c,
        Err(e) => {
            eprintln!("bluetooth dbus connect error: {}", e);
            return;
        }
    };

    match action {
        "power" => {
            if let Some(adapter) = find_adapter_path(&conn).await {
                if let Ok(props) = zbus::fdo::PropertiesProxy::builder(&conn)
                    .destination("org.bluez")
                    .and_then(|b| b.path(adapter.clone()))
                {
                    if let Ok(p) = props.build().await {
                        let val = Value::Bool(enabled.unwrap_or(false));
                        let _ = p
                            .set(
                                "org.bluez.Adapter1".try_into().unwrap(),
                                "Powered",
                                &val,
                            )
                            .await;
                    }
                }
            }
        }
        "scan_on" | "scan_off" => {
            if let Some(adapter) = find_adapter_path(&conn).await {
                if let Ok(proxy) = zbus::Proxy::new(&conn, "org.bluez", adapter, "org.bluez.Adapter1").await {
                    let method = if action == "scan_on" {
                        "StartDiscovery"
                    } else {
                        "StopDiscovery"
                    };
                    let _: zbus::Result<()> = proxy.call(method, &()).await;
                }
            }
        }
        "connect" | "disconnect" | "pair" => {
            if let Some(addr) = address {
                if let Some((_adapter, dev_path)) = find_device_path(&conn, addr).await {
                    if let Ok(proxy) = zbus::Proxy::new(&conn, "org.bluez", dev_path, "org.bluez.Device1").await {
                        let method = match action {
                            "connect" => "Connect",
                            "disconnect" => "Disconnect",
                            _ => "Pair",
                        };
                        let _: zbus::Result<()> = proxy.call(method, &()).await;
                    }
                }
            }
        }
        "trust" => {
            if let Some(addr) = address {
                if let Some((_adapter, dev_path)) = find_device_path(&conn, addr).await {
                    if let Ok(props) = zbus::fdo::PropertiesProxy::builder(&conn)
                        .destination("org.bluez")
                        .and_then(|b| b.path(dev_path))
                    {
                        if let Ok(p) = props.build().await {
                            let val = Value::Bool(enabled.unwrap_or(true));
                            let _ = p
                                .set(
                                    "org.bluez.Device1".try_into().unwrap(),
                                    "Trusted",
                                    &val,
                                )
                                .await;
                        }
                    }
                }
            }
        }
        "remove" => {
            if let Some(addr) = address {
                if let Some((adapter, dev_path)) = find_device_path(&conn, addr).await {
                    if let Ok(proxy) = zbus::Proxy::new(&conn, "org.bluez", adapter, "org.bluez.Adapter1").await {
                        let _: zbus::Result<()> = proxy.call("RemoveDevice", &(dev_path,)).await;
                    }
                }
            }
        }
        _ => {}
    }
}

pub async fn monitor_bluetooth(tx: mpsc::Sender<String>) -> Result<(), Box<dyn std::error::Error>> {
    let conn = Connection::system().await?;

    let rule_props = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface("org.freedesktop.DBus.Properties")?
        .member("PropertiesChanged")?
        .sender("org.bluez")?
        .build();

    let rule_added = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface("org.freedesktop.DBus.ObjectManager")?
        .member("InterfacesAdded")?
        .sender("org.bluez")?
        .build();

    let rule_removed = MatchRule::builder()
        .msg_type(zbus::MessageType::Signal)
        .interface("org.freedesktop.DBus.ObjectManager")?
        .member("InterfacesRemoved")?
        .sender("org.bluez")?
        .build();

    let dbus = zbus::fdo::DBusProxy::new(&conn).await?;
    dbus.add_match_rule(rule_props).await?;
    dbus.add_match_rule(rule_added).await?;
    dbus.add_match_rule(rule_removed).await?;

    let mut stream = MessageStream::from(&conn);

    while let Some(msg) = stream.next().await {
        if let Ok(m) = msg {
            let iface = m.header().ok().and_then(|h| h.interface().ok().flatten().map(|i| i.as_str().to_string()));
            let is_bluez_event = matches!(
                iface.as_deref(),
                Some("org.freedesktop.DBus.Properties") | Some("org.freedesktop.DBus.ObjectManager")
            );
            if !is_bluez_event {
                continue;
            }

            // coalesce rapid bursts from bluez signals
            tokio::time::sleep(Duration::from_millis(80)).await;
            while let Ok(Some(_)) = tokio::time::timeout(Duration::from_millis(5), stream.next()).await {}

            let bt_state = get_bluetooth_state(&conn).await;
            let event = crate::ServerEvent {
                r#type: "bluetooth_state".to_string(),
                data: bt_state,
            };
            if let Ok(json) = serde_json::to_string(&event) {
                let _ = tx.send(json).await;
            }
        }
    }

    Ok(())
}
