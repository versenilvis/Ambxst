// One Chrome sendNativeMessage per artwork. The host never receives page URLs.
use base64::{engine::general_purpose::STANDARD, Engine};
use serde::{Deserialize, Serialize};
use std::io::{self, Read, Write};
use std::{fs, path::Path};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const LIMIT: usize = 2 * 1024 * 1024;

#[derive(Deserialize)]
struct Message {
    titles: Vec<String>,
    artist: String,
    jpeg: String,
}

#[derive(Serialize, Deserialize)]
struct Entry {
    titles: Vec<String>,
    artist: String,
    file: String,
}

fn receive(mut input: impl Read) -> Result<Message> {
    let mut len = [0; 4];
    input.read_exact(&mut len)?;
    let size = u32::from_ne_bytes(len) as usize;
    if size == 0 || size > LIMIT {
        return Err("invalid message length".into());
    }
    let mut buf = vec![0; size];
    input.read_exact(&mut buf)?;
    Ok(serde_json::from_slice(&buf)?)
}

fn publish(dir: &Path, msg: Message) -> Result<()> {
    if !(1..=3).contains(&msg.titles.len())
        || msg
            .titles
            .iter()
            .any(|s| s.trim().is_empty() || s.len() > 2048)
        || msg.artist.len() > 2048
    {
        return Err("invalid track".into());
    }
    let bytes = STANDARD.decode(msg.jpeg)?;
    let (w, h) = image::ImageReader::with_format(io::Cursor::new(&bytes), image::ImageFormat::Jpeg)
        .into_dimensions()?;
    if w.max(h) > 1600 || w.min(h) < 96 {
        return Err("invalid cover dimensions".into());
    }

    // Concurrent tabs can finish together. Publish the JPEG before the index.
    let lock = fs::File::create(dir.join("ambxst-artwork.lock"))?;
    lock.lock()?;
    let index = dir.join("ambxst-artwork.json");
    let mut entries: Vec<Entry> = match fs::read(&index) {
        Ok(data) => serde_json::from_slice(&data).unwrap_or_default(),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Vec::new(),
        Err(e) => return Err(e.into()),
    };
    let file = format!("ambxst-cover-{:x}.jpg", md5::compute(&bytes));
    let mut cover = tempfile::NamedTempFile::new_in(dir)?;
    cover.write_all(&bytes)?;
    cover.persist(dir.join(&file))?;
    entries.insert(
        0,
        Entry {
            titles: msg.titles,
            artist: msg.artist,
            file,
        },
    );
    let old = entries.split_off(entries.len().min(4));
    let tmp = tempfile::NamedTempFile::new_in(dir)?;
    serde_json::to_writer(&tmp, &entries)?;
    tmp.persist(index)?;
    for entry in old {
        if entry.file.starts_with("ambxst-cover-")
            && entry.file.ends_with(".jpg")
            && !entry.file.contains('/')
            && !entries.iter().any(|e| e.file == entry.file)
        {
            let _ = fs::remove_file(dir.join(entry.file));
        }
    }
    Ok(())
}

fn main() -> Result<()> {
    let runtime = std::env::var("XDG_RUNTIME_DIR")?;
    publish(Path::new(&runtime), receive(io::stdin())?)?;
    let reply = br#"{"ok":true}"#;
    let mut output = io::stdout().lock();
    output.write_all(&(reply.len() as u32).to_ne_bytes())?;
    output.write_all(reply)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_oversized_and_short_frames() {
        assert!(receive(u32::MAX.to_ne_bytes().as_slice()).is_err());
        assert!(receive(12u32.to_ne_bytes().as_slice()).is_err());
    }

    #[test]
    fn bounded_cache_keeps_shared_covers() -> Result<()> {
        let dir = tempfile::tempdir()?;
        for n in [1, 2, 3, 4, 1, 5] {
            let mut buf = Vec::new();
            image::codecs::jpeg::JpegEncoder::new(&mut buf).encode(
                &vec![n * 30; 96 * 96 * 3],
                96,
                96,
                image::ExtendedColorType::Rgb8,
            )?;
            publish(
                dir.path(),
                Message {
                    titles: vec![n.to_string()],
                    artist: String::new(),
                    jpeg: STANDARD.encode(buf),
                },
            )?;
        }
        let entries: Vec<Entry> =
            serde_json::from_slice(&fs::read(dir.path().join("ambxst-artwork.json"))?)?;
        assert_eq!(entries.len(), 4);
        assert!(entries.iter().all(|e| dir.path().join(&e.file).exists()));
        assert_eq!(fs::read_dir(dir.path())?.count(), 6);
        Ok(())
    }
}
