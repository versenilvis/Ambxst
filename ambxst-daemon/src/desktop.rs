use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::Arc;
use serde::Serialize;
use notify::{Watcher, RecursiveMode, EventKind};

#[derive(Serialize, Clone, Debug)]
pub struct DesktopItem {
    pub name: String,
    pub path: String,
    pub r#type: String,
    pub icon: String,
    pub is_desktop_file: bool,
    pub sort_order: i32,
}

pub struct DesktopWatcher {
    desktop_dir: PathBuf,
    cache_dir: PathBuf,
    on_change: Arc<dyn Fn(Vec<DesktopItem>) + Send + Sync>,
    _watcher: Option<notify::RecommendedWatcher>,
}

impl DesktopWatcher {
    pub fn new<F>(on_change: F) -> Self
    where
        F: Fn(Vec<DesktopItem>) + Send + Sync + 'static,
    {
        let home = std::env::var("HOME").unwrap_or_else(|_| "/".to_string());
        let desktop_env = std::env::var("XDG_DESKTOP_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|_| Path::new(&home).join("Desktop"));

        let cache_base = std::env::var("XDG_CACHE_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|_| Path::new(&home).join(".cache"));
        let cache_dir = cache_base.join("quickshell").join("desktop_thumbnails");

        let _ = fs::create_dir_all(&cache_dir);

        Self {
            desktop_dir: desktop_env,
            cache_dir,
            on_change: Arc::new(on_change),
            _watcher: None,
        }
    }

    pub fn start(&mut self, thumbnail_ready: impl Fn(&Path) + Send + Sync + 'static) -> Result<(), String> {
        let desktop_dir = self.desktop_dir.clone();
        let cache_dir = self.cache_dir.clone();
        let on_change = self.on_change.clone();

        // create desktop directory if missing
        if !desktop_dir.exists() {
            let _ = fs::create_dir_all(&desktop_dir);
        }

        // notify runs on its own thread. Coalesce bursts before touching the desktop
        // model and keep a single thumbnail worker with only the newest queue.
        let (tx, mut changes) = tokio::sync::mpsc::channel(1);
        let mut watcher = notify::recommended_watcher(move |res: Result<notify::Event, notify::Error>| {
            if let Ok(event) = res {
                if matches!(event.kind, EventKind::Create(_) | EventKind::Remove(_) | EventKind::Modify(_)) {
                    let _ = tx.try_send(());
                }
            }
        }).map_err(|e| e.to_string())?;
        watcher.watch(&desktop_dir, RecursiveMode::NonRecursive).map_err(|e| e.to_string())?;
        self._watcher = Some(watcher);

        let (queue, mut jobs) = tokio::sync::watch::channel(Vec::new());
        tokio::spawn(async move {
            while jobs.changed().await.is_ok() {
                let files = jobs.borrow_and_update().clone();
                generate_thumbnails(files, &cache_dir, &thumbnail_ready).await;
            }
        });
        let scan = move || {
            let items = scan_desktop_dir(&desktop_dir);
            let media = items.iter()
                .filter(|item| matches!(item.r#type.as_str(), "image" | "media"))
                .map(|item| PathBuf::from(&item.path))
                .collect();
            let _ = queue.send(media);
            on_change(items);
        };
        scan();
        tokio::spawn(async move {
            while changes.recv().await.is_some() {
                tokio::time::sleep(std::time::Duration::from_millis(100)).await;
                let _ = changes.try_recv();
                scan();
            }
        });

        Ok(())
    }

    pub fn execute_file(&self, path_str: &str) {
        let script = "/home/verse/Ambxst/scripts/open-file.sh";
        if Path::new(script).exists() {
            let _ = Command::new(script)
                .arg(path_str)
                .spawn();
            return;
        }

        let path = Path::new(path_str);
        if path.extension().map(|e| e == "desktop").unwrap_or(false) {
            let _ = Command::new("gio")
                .args(["launch", path_str])
                .spawn();
        } else {
            let _ = Command::new("xdg-open")
                .arg(path_str)
                .spawn();
        }
    }

    pub fn trash_file(&self, path_str: &str) {
        let _ = Command::new("gio")
            .args(["trash", path_str])
            .status();
    }
}

// scan the desktop directory and return sorted items
fn scan_desktop_dir(desktop_dir: &Path) -> Vec<DesktopItem> {
    let mut items = Vec::new();

    let entries = match fs::read_dir(desktop_dir) {
        Ok(e) => e,
        Err(_) => return items,
    };

    for entry in entries.flatten() {
        let path = entry.path();
        let file_name = entry.file_name().to_string_lossy().into_owned();

        if file_name.starts_with('.') {
            continue;
        }

        let is_dir = path.is_dir();
        let path_str = path.to_string_lossy().into_owned();

        if is_dir {
            items.push(DesktopItem {
                name: file_name,
                path: path_str,
                r#type: "folder".to_string(),
                icon: "folder".to_string(),
                is_desktop_file: false,
                sort_order: 0,
            });
        } else if file_name.ends_with(".desktop") {
            let (name, icon) = parse_desktop_file(&path).unwrap_or_else(|| {
                (file_name.clone(), "application-x-executable".to_string())
            });
            items.push(DesktopItem {
                name,
                path: path_str,
                r#type: "application".to_string(),
                icon,
                is_desktop_file: true,
                sort_order: 1,
            });
        } else {
            let file_type = get_file_type(&file_name);
            let icon = get_icon_for_type(&file_type);

            items.push(DesktopItem {
                name: file_name,
                path: path_str,
                r#type: file_type,
                icon,
                is_desktop_file: false,
                sort_order: 2,
            });
        }
    }

    // sort items
    items.sort_by(|a, b| {
        if a.sort_order != b.sort_order {
            a.sort_order.cmp(&b.sort_order)
        } else {
            a.name.to_lowercase().cmp(&b.name.to_lowercase())
        }
    });

    items
}

// read name and icon from desktop file
fn parse_desktop_file(path: &Path) -> Option<(String, String)> {
    let content = fs::read_to_string(path).ok()?;
    let mut name = None;
    let mut icon = None;

    for line in content.lines() {
        let line = line.trim();
        if line.starts_with("Name=") {
            name = Some(line[5..].to_string());
        } else if line.starts_with("Icon=") {
            icon = Some(line[5..].to_string());
        }
        if name.is_some() && icon.is_some() {
            break;
        }
    }

    match (name, icon) {
        (Some(n), Some(i)) => Some((n, i)),
        (Some(n), None) => Some((n, "application-x-executable".to_string())),
        _ => None,
    }
}

// determine file category by extension
fn get_file_type(file_name: &str) -> String {
    let ext = Path::new(file_name)
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_lowercase();

    match ext.as_str() {
        "jpg" | "jpeg" | "png" | "gif" | "webp" | "tif" | "tiff" | "svg" | "bmp" => "image".to_string(),
        "mp4" | "webm" | "mov" | "avi" | "mkv" | "mp3" | "wav" | "ogg" | "flac" => "media".to_string(),
        "pdf" => "pdf".to_string(),
        "txt" | "md" | "log" => "text".to_string(),
        "zip" | "tar" | "gz" | "rar" | "7z" => "archive".to_string(),
        "doc" | "docx" | "odt" => "document".to_string(),
        _ => "file".to_string(),
    }
}

// return default system icon name for category
fn get_icon_for_type(file_type: &str) -> String {
    match file_type {
        "folder" => "folder".to_string(),
        "image" => "image-x-generic".to_string(),
        "media" => "video-x-generic".to_string(),
        "pdf" => "application-pdf".to_string(),
        "text" => "text-x-generic".to_string(),
        "archive" => "package-x-generic".to_string(),
        "document" => "x-office-document".to_string(),
        _ => "text-x-generic".to_string(),
    }
}

fn image_thumbnail(src: &Path, output: &Path) -> image::ImageResult<()> {
    let mut reader = image::ImageReader::open(src)?.with_guessed_format()?;
    let mut limits = image::Limits::default();
    limits.max_alloc = Some(256 * 1024 * 1024);
    reader.limits(limits);
    let img = reader.decode()?;
    let side = img.width().min(img.height());
    use image::GenericImageView;
    let square = img.view((img.width() - side) / 2, (img.height() - side) / 2, side, side);
    let pixels = image::imageops::thumbnail(&*square, 64, 64);
    let thumb = image::DynamicImage::ImageRgba8(pixels).to_rgb8();
    image::codecs::jpeg::JpegEncoder::new_with_quality(fs::File::create(output)?, 85)
        .encode_image(&thumb)
}

async fn generate_thumbnails(files: Vec<PathBuf>, cache_dir: &Path, publish: &impl Fn(&Path)) {
    for path in files {
        let Some(name) = path.file_name() else { continue };
        let ext = path.extension().unwrap_or_default().to_string_lossy().to_lowercase();
        let video = matches!(ext.as_str(), "mp4" | "webm" | "mov" | "avi" | "mkv" | "gif");
        let native = matches!(ext.as_str(), "jpg" | "jpeg" | "png" | "webp" | "bmp");
        if !video && !native && !matches!(ext.as_str(), "tif" | "tiff") {
            continue;
        }
        let dest = cache_dir.join(format!("{}.jpg", name.to_string_lossy()));
        let Ok(modified) = path.metadata().and_then(|m| m.modified()) else { continue };
        if dest.metadata().is_ok_and(|m| m.len() > 0 && m.modified().is_ok_and(|t| t >= modified)) {
            continue;
        }
        let temp = cache_dir.join(format!(".thumb-{}.jpg", std::process::id()));
        let ready = if video {
            tokio::process::Command::new("ffmpeg")
                .args(["-nostdin", "-loglevel", "error", "-y", "-i"]).arg(&path)
                .args(["-ss", "00:00:01", "-vframes", "1", "-vf",
                    "scale=64:64:force_original_aspect_ratio=increase,crop=64:64", "-q:v", "2"])
                .arg(&temp).status().await.is_ok_and(|s| s.success())
        } else if native {
            let input = path.clone();
            let out = temp.clone();
            tokio::task::spawn_blocking(move || image_thumbnail(&input, &out))
                .await.is_ok_and(|result| result.is_ok())
        } else {
            tokio::process::Command::new("convert")
                .arg(&path).args(["-thumbnail", "64x64^", "-gravity", "center", "-extent", "64x64"])
                .arg(&temp).status().await.is_ok_and(|s| s.success())
        };
        if !ready || !path.metadata().and_then(|m| m.modified()).is_ok_and(|t| t == modified)
            || fs::rename(&temp, &dest).is_err() {
            let _ = fs::remove_file(&temp);
        } else {
            publish(&path);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn uppercase_image_and_cache_hit() {
        let dir = std::env::temp_dir().join(format!("ambxst-thumb-{}", std::process::id()));
        fs::create_dir(&dir).unwrap();
        let source = dir.join("wide sample.PNG");
        image::RgbImage::new(200, 80).save(&source).unwrap();
        generate_thumbnails(vec![source.clone()], &dir, &|path| assert_eq!(path, source)).await;
        let dest = dir.join("wide sample.PNG.jpg");
        assert_eq!(image::image_dimensions(&dest).unwrap(), (64, 64));
        let modified = dest.metadata().unwrap().modified().unwrap();
        generate_thumbnails(vec![source], &dir, &|_| panic!("cache miss")).await;
        assert_eq!(dest.metadata().unwrap().modified().unwrap(), modified);
        fs::remove_dir_all(dir).unwrap();
    }
}
