use rusqlite::{params, Connection};
use std::fs::{self, File, OpenOptions};
use std::io::{Read, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::{Path, PathBuf};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

fn encrypted(path: &Path, key: &[u8; 32]) -> Result<Connection> {
    let conn = Connection::open(path)?;
    let hex: String = key.iter().map(|b| format!("{b:02x}")).collect();
    conn.execute_batch(&format!(
        "PRAGMA key = \"x'{hex}'\"; PRAGMA temp_store=MEMORY;"
    ))?;
    conn.query_row("PRAGMA cipher_version", [], |_| Ok(()))?;
    conn.query_row("SELECT count(*) FROM sqlite_master", [], |_| Ok(()))?;
    Ok(conn)
}

pub fn open(path: &Path, legacy: &Path, runtime: &Path, schema: &str) -> Result<Connection> {
    let parent = path.parent().ok_or("missing clipboard directory")?;
    for dir in [parent, runtime] {
        fs::DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(dir)?;
    }
    let mut header = [0; 16];
    let plain = path.exists()
        && File::open(path)?.read(&mut header)? == 16
        && &header == b"SQLite format 3\0";
    let key_path = path.with_extension("key");
    let mut key = [0; 32];
    if key_path.exists() || (path.exists() && !plain) {
        File::open(&key_path)?.read_exact(&mut key)?;
    } else {
        File::open("/dev/urandom")?.read_exact(&mut key)?;
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&key_path)?;
        file.write_all(&key)?;
        file.sync_all()?;
        File::open(parent)?.sync_all()?;
    }
    if plain {
        migrate(path, legacy, &key, schema)?;
    }
    let conn = encrypted(path, &key)?;
    conn.execute_batch(schema)?;
    // QML needs file URLs. Only materialize previews in the private runtime directory.
    let mut stmt =
        conn.prepare("SELECT id, image_data, mime_type FROM clipboard_items WHERE is_image=1")?;
    let mut rows = stmt.query([])?;
    while let Some(row) = rows.next()? {
        let id: i64 = row.get(0)?;
        let ext = super::mime_to_ext(&row.get::<_, String>(2)?);
        let file = runtime.join(format!("clipboard_{id}.{ext}"));
        fs::write(&file, row.get_ref(1)?.as_blob()?)?;
        conn.execute(
            "UPDATE clipboard_items SET binary_path=?1 WHERE id=?2 AND binary_path IS NOT ?1",
            params![file.to_string_lossy(), id],
        )?;
    }
    drop(rows);
    drop(stmt);
    Ok(conn)
}

fn migrate(path: &Path, legacy: &Path, key: &[u8; 32], schema: &str) -> Result<()> {
    // Drain the old WAL before replacing the database. Never reuse a plaintext WAL.
    let old = Connection::open(path)?;
    let mode: String = old.query_row("PRAGMA journal_mode=DELETE", [], |r| r.get(0))?;
    if mode != "delete" {
        return Err("clipboard database is busy".into());
    }
    drop(old);
    let staging = path.with_extension("db.migrating");
    if staging.exists() {
        fs::remove_file(&staging)?;
    }
    let mut dst = encrypted(&staging, key)?;
    dst.execute_batch(schema)?;
    dst.execute(
        "ATTACH DATABASE ?1 AS legacy KEY ''",
        [path.to_string_lossy()],
    )?;
    let tx = dst.transaction()?;
    let count = tx.execute("INSERT INTO clipboard_items
        (id,content_hash,mime_type,preview,full_content,is_image,binary_path,size,pinned,alias,display_index,created_at,updated_at)
        SELECT id,content_hash,mime_type,preview,full_content,is_image,binary_path,size,pinned,alias,display_index,created_at,updated_at
        FROM legacy.clipboard_items", [])?;
    let mut originals = Vec::new();
    {
        let mut stmt = tx.prepare("SELECT id, binary_path, is_image FROM legacy.clipboard_items WHERE is_image=1 OR binary_path != ''")?;
        let mut rows = stmt.query([])?;
        while let Some(row) = rows.next()? {
            let id: i64 = row.get(0)?;
            let file = PathBuf::from(row.get::<_, String>(1)?);
            if file.parent() != Some(legacy) || !file.symlink_metadata()?.is_file() {
                return Err("unexpected clipboard file; migration cancelled".into());
            }
            if row.get::<_, bool>(2)? {
                tx.execute(
                    "UPDATE clipboard_items SET image_data=?1, binary_path='' WHERE id=?2",
                    params![fs::read(&file)?, id],
                )?;
            } else {
                tx.execute(
                    "UPDATE clipboard_items SET full_content=?1, binary_path='' WHERE id=?2",
                    params![fs::read_to_string(&file)?, id],
                )?;
            }
            originals.push(file);
        }
    }
    tx.commit()?;
    drop(dst);
    let check = encrypted(&staging, key)?;
    let ok: String = check.query_row("PRAGMA integrity_check", [], |r| r.get(0))?;
    let actual: usize =
        check.query_row("SELECT count(*) FROM clipboard_items", [], |r| r.get(0))?;
    if ok != "ok" || actual != count {
        return Err("clipboard migration verification failed".into());
    }
    drop(check);
    fs::rename(staging, path)?;
    File::open(path.parent().unwrap())?.sync_all()?;
    for file in originals {
        if let Err(e) = fs::remove_file(file) {
            eprintln!("Legacy clipboard file cleanup: {e}");
        }
    }
    Ok(())
}
