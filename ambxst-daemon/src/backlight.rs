use std::fs::{self, File};
use std::io;
use std::os::fd::AsRawFd;
use std::os::unix::fs::FileExt;
use std::path::Path;

// Linux backlight drivers signal changes on actual_brightness with POLLPRI.
pub fn watch(path: &Path, mut publish: impl FnMut(u32, u32)) -> io::Result<()> {
    let maximum = fs::read_to_string(path.join("max_brightness"))?
        .trim()
        .parse::<u32>()
        .map_err(io::Error::other)?;
    let file = File::open(path.join("actual_brightness"))?;
    let mut descriptor = libc::pollfd {
        fd: file.as_raw_fd(),
        events: libc::POLLPRI,
        revents: 0,
    };
    let mut bytes = [0u8; 32];
    loop {
        let n = file.read_at(&mut bytes, 0)?;
        let raw = std::str::from_utf8(&bytes[..n])
            .map_err(io::Error::other)?
            .trim()
            .parse::<u32>()
            .map_err(io::Error::other)?;
        if maximum > 0 && raw <= maximum {
            publish(raw, maximum);
        }
        // The file owns the descriptor until the loop exits.
        if unsafe { libc::poll(&mut descriptor, 1, -1) } < 0 {
            return Err(io::Error::last_os_error());
        }
        if descriptor.revents & libc::POLLPRI == 0 {
            return Err(io::Error::other("backlight disconnected"));
        }
    }
}
