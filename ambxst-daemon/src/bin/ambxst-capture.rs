#[path = "../hypr.rs"]
mod hypr;

use image::{
    codecs::png::{CompressionType, FilterType, PngEncoder},
    ImageEncoder,
};
use std::fs::File;
use std::io::{self, BufWriter, Write};
use std::os::unix::process::CommandExt;
use std::process::Command;
use std::time::Duration;

fn crop(source: &str, geometry: &str, output: &str) -> io::Result<()> {
    let invalid = || io::Error::other("invalid screenshot geometry");
    let mut parts = geometry.split(['x', '+']);
    let mut number = || {
        parts
            .next()
            .and_then(|s| s.parse::<u32>().ok())
            .ok_or_else(invalid)
    };
    let (w, h, x, y) = (number()?, number()?, number()?, number()?);
    let frame = image::open(source).map_err(io::Error::other)?;
    if parts.next().is_some()
        || w == 0
        || h == 0
        || x.checked_add(w).is_none_or(|edge| edge > frame.width())
        || y.checked_add(h).is_none_or(|edge| edge > frame.height())
    {
        return Err(invalid());
    }
    let region = frame.crop_imm(x, y, w, h);
    let mut writer = BufWriter::new(File::create(output)?);
    PngEncoder::new_with_quality(&mut writer, CompressionType::Fast, FilterType::Sub)
        .write_image(region.as_bytes(), w, h, region.color().into())
        .map_err(io::Error::other)?;
    writer.flush()
}

fn cursor(lua: bool, software: bool) -> io::Result<()> {
    let cmd = if lua {
        format!("eval hl.config({{ cursor = {{ no_hardware_cursors = {software} }} }})")
    } else {
        format!("keyword cursor:no_hardware_cursors {software}")
    };
    hypr::request(&cmd).map(|_| ())
}

fn capture(lua: bool, paths: &[String]) -> io::Result<()> {
    let restore = hypr::request("j/getoption cursor:no_hardware_cursors")
        .ok()
        .and_then(|raw| serde_json::from_slice::<serde_json::Value>(&raw).ok())
        .is_some_and(|v| v["int"] == 1);
    if restore {
        cursor(lua, false)?;
        std::thread::sleep(Duration::from_millis(80));
    }
    let mut children = Vec::new();
    let mut failed = false;
    for output in paths.chunks(2) {
        let mut grim = Command::new("grim");
        if let [monitor, dest] = output {
            grim.args(["-l", "0", "-o", monitor, dest]);
        } else {
            grim.arg(&output[0]);
        }
        match grim.spawn() {
            Ok(child) => children.push(child),
            Err(_) => failed = true,
        }
    }
    for mut child in children {
        failed |= !child.wait().is_ok_and(|status| status.success());
    }
    if restore {
        cursor(lua, true)?;
    }
    if failed {
        Err(io::Error::other("capture failed"))
    } else {
        Ok(())
    }
}

fn main() -> io::Result<()> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    match args.as_slice() {
        [cmd, src, geom, dest] if cmd == "crop" => crop(src, geom, dest),
        [cmd, mode, paths @ ..]
            if cmd == "capture"
                && !paths.is_empty()
                && (paths.len() == 1 || paths.len() % 2 == 0) =>
        {
            capture(mode == "lua", paths)
        }
        [cmd, path] if cmd == "copy" => Err(Command::new("wl-copy")
            .args(["--type", "image/png"])
            .stdin(File::open(path)?)
            .exec()),
        _ => Err(io::Error::other("invalid capture command")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn pixel_bounds() {
        let dir = std::env::temp_dir().join(format!("ambxst-crop-{}", std::process::id()));
        std::fs::create_dir(&dir).unwrap();
        let src = dir.join("frame.png");
        let dst = dir.join("result.png");
        let img = image::RgbaImage::from_fn(6, 4, |x, y| image::Rgba([x as u8, y as u8, 100, 123]));
        img.save(&src).unwrap();
        let run = |geom| crop(src.to_str().unwrap(), geom, dst.to_str().unwrap());
        run("4x3+2+1").unwrap();
        let result = image::open(&dst).unwrap().to_rgba8();
        assert_eq!(result.dimensions(), (4, 3));
        assert_eq!(result.get_pixel(0, 0), img.get_pixel(2, 1));
        assert!(run("5x3+2+1").is_err());
        assert!(run("1x1+4294967295+0").is_err());
        std::fs::remove_dir_all(dir).unwrap();
    }
}
