use super::*;
use std::os::unix::fs::PermissionsExt;

#[test]
fn migrate_and_reopen() {
    let dir = std::env::temp_dir().join(format!(
        "ambxst-test-{}-{}",
        std::process::id(),
        chrono_ms()
    ));
    fs::create_dir(&dir).unwrap();
    let path = dir.join("clipboard.db");
    let legacy = dir.join("legacy");
    let runtime = dir.join("runtime");
    fs::create_dir(&legacy).unwrap();
    let image = legacy.join("clipboard_1.png");
    let open = || ClipboardManager::open(&path, &legacy, runtime.clone());
    let old = Connection::open(&path).unwrap();
    old.execute_batch("PRAGMA journal_mode=WAL;
        CREATE TABLE clipboard_items(id INTEGER PRIMARY KEY,content_hash,mime_type,preview,full_content,is_image,binary_path,size,pinned,alias,display_index,created_at,updated_at);
        INSERT INTO clipboard_items VALUES(1,'a','text/plain','sample','sample',0,'',6,1,'label',1,1,1);").unwrap();
    old.execute(
        "INSERT INTO clipboard_items VALUES(2,'b','image/png','[Image]','',1,?1,5,0,NULL,0,2,2)",
        [image.to_str().unwrap()],
    )
    .unwrap();
    drop(old);
    assert!(open().is_err());
    assert!(fs::read(&path).unwrap().starts_with(b"SQLite format 3"));
    fs::write(&image, b"bytes").unwrap();
    let db = open().unwrap();
    assert_eq!(db.list(100, 0).unwrap().len(), 2);
    assert!(!image.exists());
    let text = "long text".repeat(1600);
    db.insert_text(&text, "text/plain").unwrap();
    db.insert_image(b"second", "image/png").unwrap();
    drop(db);
    fs::remove_dir_all(&runtime).unwrap();
    let db = open().unwrap();
    assert_eq!(
        db.get_item(1).unwrap().unwrap().alias.as_deref(),
        Some("label")
    );
    assert_eq!(db.get_item(1).unwrap().unwrap().pinned, 1);
    assert_eq!(db.get_full_content(3).unwrap(), text);
    assert_eq!(
        fs::read(db.get_item(2).unwrap().unwrap().binary_path).unwrap(),
        b"bytes"
    );
    assert_eq!(
        fs::read(db.get_item(4).unwrap().unwrap().binary_path).unwrap(),
        b"second"
    );
    db.clear().unwrap();
    assert_eq!(db.list(100, 0).unwrap().len(), 1);
    drop(db);
    assert!(!fs::read(&path).unwrap().starts_with(b"SQLite format 3"));
    let key = path.with_extension("key");
    assert_eq!(key.metadata().unwrap().permissions().mode() & 0o777, 0o600);
    fs::remove_file(key).unwrap();
    assert!(open().is_err());
    fs::remove_dir_all(dir).unwrap();
}
