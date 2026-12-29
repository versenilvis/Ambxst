use std::env;
use std::io::{self, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

pub fn request(command: &str) -> io::Result<Vec<u8>> {
    let var = |key| env::var_os(key).ok_or_else(|| io::Error::other("Missing Hyprland session"));
    let path = PathBuf::from(var("XDG_RUNTIME_DIR")?)
        .join("hypr")
        .join(var("HYPRLAND_INSTANCE_SIGNATURE")?)
        .join(".socket.sock");
    let mut socket = UnixStream::connect(path)?;
    let timeout = Some(Duration::from_secs(2));
    socket.set_read_timeout(timeout)?;
    socket.set_write_timeout(timeout)?;
    socket.write_all(command.as_bytes())?;
    let mut response = Vec::new();
    socket.take(16 * 1024 * 1024).read_to_end(&mut response)?;
    Ok(response)
}
