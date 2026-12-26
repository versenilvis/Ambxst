use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use rusqlite::{params, Connection, OptionalExtension};
use serde::{Serialize, Deserialize};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::sync::mpsc;
use base64::Engine;

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ClipboardItem {
    pub id: i64,
    pub content_hash: String,
    pub mime_type: String,
    pub preview: String,
    pub full_content: String,
    pub is_image: i32,
    pub binary_path: String,
    pub size: i64,
    pub pinned: i32,
    pub alias: Option<String>,
    pub display_index: Option<i32>,
    pub created_at: i64,
    pub updated_at: i64,
}

pub struct ClipboardManager {
    data_dir: PathBuf,
    conn: Arc<Mutex<Connection>>,
}

impl ClipboardManager {
    pub fn new(db_path: &Path, data_dir: &Path) -> Result<Self, rusqlite::Error> {
        if let Some(parent) = db_path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        let _ = fs::create_dir_all(data_dir);

        let conn = Connection::open(db_path)?;
        conn.busy_timeout(std::time::Duration::from_millis(5000))?;
        
        conn.execute_batch("
            pragma journal_mode = WAL;
            pragma synchronous = NORMAL;
            pragma busy_timeout = 5000;
            pragma cache_size = 2000;
            pragma mmap_size = 0;
            pragma foreign_keys = ON;
        ")?;

        conn.execute_batch("
            create table if not exists clipboard_items (
                id integer primary key autoincrement,
                content_hash text not null unique,
                mime_type text not null default 'text/plain',
                preview text not null,
                full_content text,
                is_image integer not null default 0,
                binary_path text,
                size integer not null default 0,
                pinned integer not null default 0,
                alias text,
                display_index integer,
                created_at integer not null,
                updated_at integer not null
            );
            create index if not exists idx_content_hash on clipboard_items(content_hash);
            create index if not exists idx_created_at on clipboard_items(created_at desc);
            create index if not exists idx_is_image on clipboard_items(is_image);
            create index if not exists idx_pinned on clipboard_items(pinned desc);
            create index if not exists idx_pinned_updated_at on clipboard_items(pinned desc, updated_at desc);
            create index if not exists idx_display_index on clipboard_items(pinned desc, display_index asc);

            create virtual table if not exists clipboard_fts using fts5(
                preview, full_content, content=clipboard_items, content_rowid=id
            );
            create trigger if not exists clipboard_items_ai after insert on clipboard_items begin
                insert into clipboard_fts(rowid, preview, full_content) values (new.id, new.preview, new.full_content);
            end;
            create trigger if not exists clipboard_items_ad after delete on clipboard_items begin
                delete from clipboard_fts where rowid = old.id;
            end;
            create trigger if not exists clipboard_items_au after update on clipboard_items begin
                delete from clipboard_fts where rowid = old.id;
                insert into clipboard_fts(rowid, preview, full_content) values (new.id, new.preview, new.full_content);
            end;
        ")?;

        let mgr = Self {
            data_dir: data_dir.to_path_buf(),
            conn: Arc::new(Mutex::new(conn)),
        };
        {
            let conn_guard = mgr.conn.lock().unwrap();
            mgr.clean_legacy_html_items(&conn_guard);
            let _ = mgr.prune_internal(&conn_guard);
        }
        Ok(mgr)
    }

    pub fn list(&self, limit: i64, offset: i64) -> Result<Vec<ClipboardItem>, rusqlite::Error> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare("
            select id, content_hash, mime_type, preview, '',
                   is_image, coalesce(binary_path, ''), size, pinned, alias,
                   display_index, created_at, updated_at
            from clipboard_items
            order by pinned desc, updated_at desc
            limit ?1 offset ?2
        ")?;
        let rows = stmt.query_map(params![limit, offset], |row| {
            Ok(ClipboardItem {
                id: row.get(0)?,
                content_hash: row.get(1)?,
                mime_type: row.get(2)?,
                preview: row.get(3)?,
                full_content: row.get(4)?,
                is_image: row.get(5)?,
                binary_path: row.get(6)?,
                size: row.get(7)?,
                pinned: row.get(8)?,
                alias: row.get(9)?,
                display_index: row.get(10)?,
                created_at: row.get(11)?,
                updated_at: row.get(12)?,
            })
        })?;
        let mut items = Vec::new();
        for r in rows {
            items.push(r?);
        }
        Ok(items)
    }

    pub fn search_fuzzy(&self, query: &str) -> Result<Vec<ClipboardItem>, rusqlite::Error> {
        let query_trimmed = query.trim();
        if query_trimmed.is_empty() {
            return self.list(50, 0);
        }

        let conn = self.conn.lock().unwrap();
        // fetch candidates for search, prioritizing pinned and newest
        let mut stmt = conn.prepare("
            select id, content_hash, mime_type, preview, coalesce(full_content, ''),
                   is_image, coalesce(binary_path, ''), size, pinned, alias,
                   display_index, created_at, updated_at
            from clipboard_items
            where is_image = 0
            order by pinned desc, updated_at desc
            limit 1000
        ")?;
        let rows = stmt.query_map([], |row| {
            Ok(ClipboardItem {
                id: row.get(0)?,
                content_hash: row.get(1)?,
                mime_type: row.get(2)?,
                preview: row.get(3)?,
                full_content: row.get(4)?,
                is_image: row.get(5)?,
                binary_path: row.get(6)?,
                size: row.get(7)?,
                pinned: row.get(8)?,
                alias: row.get(9)?,
                display_index: row.get(10)?,
                created_at: row.get(11)?,
                updated_at: row.get(12)?,
            })
        })?;

        let mut all_items = Vec::new();
        for r in rows {
            all_items.push(r?);
        }

        let q_lower = query_trimmed.to_lowercase();
        let terms: Vec<String> = q_lower.split_whitespace().map(|s| s.to_string()).collect();

        // pass 1: exact substring and multi-term matching
        let mut scored_items: Vec<(i64, ClipboardItem)> = Vec::new();

        for mut item in all_items.clone() {
            let alias_lower = item.alias.as_deref().unwrap_or("").to_lowercase();
            let preview_lower = item.preview.to_lowercase();
            let full_lower = item.full_content.to_lowercase();

            let mut tier: i64 = 0;
            let mut bonus: i64 = 0;
            let mut matched_in_full_only = false;

            // tier 1: exact full query substring match anywhere in item
            if (!alias_lower.is_empty() && alias_lower.contains(&q_lower))
                || preview_lower.contains(&q_lower)
                || full_lower.contains(&q_lower)
            {
                tier = 1_000_000_000_000_000;

                if !alias_lower.is_empty() && alias_lower.contains(&q_lower) {
                    bonus += 100_000_000_000_000;
                }

                // word boundary bonus
                let is_word = is_word_boundary(&alias_lower, &q_lower)
                    || is_word_boundary(&preview_lower, &q_lower)
                    || is_word_boundary(&full_lower, &q_lower);
                if is_word {
                    bonus += 10_000_000_000_000;
                }

                if !preview_lower.contains(&q_lower) && full_lower.contains(&q_lower) {
                    matched_in_full_only = true;
                }
            } else if terms.len() > 1 {
                // tier 2: multi-term match (all terms present in item)
                let mut matched_terms = 0;
                for term in &terms {
                    if (!alias_lower.is_empty() && alias_lower.contains(term))
                        || preview_lower.contains(term)
                        || full_lower.contains(term)
                    {
                        matched_terms += 1;
                    }
                }
                if matched_terms == terms.len() {
                    tier = 500_000_000_000_000;
                    if !preview_lower.contains(&terms[0]) && full_lower.contains(&terms[0]) {
                        matched_in_full_only = true;
                    }
                }
            }

            if tier > 0 {
                // generate dynamic snippet if the match is inside full_content and not visible in preview
                if matched_in_full_only {
                    let first_term = terms.first().map(|s| s.as_str()).unwrap_or(&q_lower);
                    let snippet = create_snippet(&item.full_content, first_term);
                    if !snippet.is_empty() {
                        item.preview = snippet;
                    }
                }

                if item.pinned == 1 {
                    bonus += 500_000_000_000_000;
                }

                // recency determines ranking within the same match quality tier
                let final_score = tier + bonus + item.updated_at;
                scored_items.push((final_score, item));
            }
        }

        // pass 2: fallback to smart word fuzzy search only if pass 1 found 0 results
        if scored_items.is_empty() && q_lower.chars().count() >= 3 {
            for mut item in all_items {
                let alias_lower = item.alias.as_deref().unwrap_or("").to_lowercase();
                let preview_lower = item.preview.to_lowercase();
                let full_lower = item.full_content.to_lowercase();

                let mut fuzzy_tier: i64 = 0;
                let mut matched_in_full_only = false;

                let check_text = |text: &str| -> bool {
                    for word in text.split(|c: char| !c.is_alphanumeric() && c != '_' && c != '-') {
                        if !word.is_empty() && is_fuzzy_word_match(&q_lower, word) {
                            return true;
                        }
                    }
                    false
                };

                if (!alias_lower.is_empty() && check_text(&alias_lower))
                    || check_text(&preview_lower)
                    || check_text(&full_lower)
                {
                    fuzzy_tier = 100_000_000_000_000;
                    if !check_text(&preview_lower) && check_text(&full_lower) {
                        matched_in_full_only = true;
                    }
                }

                if fuzzy_tier > 0 {
                    if matched_in_full_only {
                        let snippet = create_snippet(&item.full_content, &q_lower);
                        if !snippet.is_empty() {
                            item.preview = snippet;
                        }
                    }
                    let mut bonus: i64 = 0;
                    if item.pinned == 1 {
                        bonus += 500_000_000_000_000;
                    }
                    let final_score = fuzzy_tier + bonus + item.updated_at;
                    scored_items.push((final_score, item));
                }
            }
        }

        // sort by highest score first
        scored_items.sort_by(|a, b| b.0.cmp(&a.0));

        // return top 50
        Ok(scored_items.into_iter().map(|(_, item)| item).take(50).collect())
    }

    pub fn get_full_content(&self, id: i64) -> Result<String, Box<dyn std::error::Error + Send + Sync>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare("
            select coalesce(full_content, ''), is_image, coalesce(binary_path, '')
            from clipboard_items where id=?1
        ")?;
        let res: Option<(String, i32, String)> = stmt.query_row(params![id], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?))
        }).optional()?;

        match res {
            Some((content, is_image, binary_path)) => {
                if is_image == 0 && !binary_path.is_empty() {
                    let s = fs::read_to_string(&binary_path)?;
                    Ok(s)
                } else {
                    Ok(content)
                }
            }
            None => Ok(String::new()),
        }
    }

    pub fn delete(&self, id: i64) -> Result<Option<String>, rusqlite::Error> {
        let conn = self.conn.lock().unwrap();
        let res: Option<(String, String)> = conn.query_row(
            "select content_hash, coalesce(binary_path, '') from clipboard_items where id=?1",
            params![id],
            |row| Ok((row.get(0)?, row.get(1)?))
        ).optional()?;

        if let Some((hash, binary_path)) = res {
            conn.execute("delete from clipboard_items where id=?1", params![id])?;
            if !binary_path.is_empty() {
                let _ = fs::remove_file(binary_path);
            }
            Ok(Some(hash))
        } else {
            Ok(None)
        }
    }

    pub fn clear(&self) -> Result<(), rusqlite::Error> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare("select coalesce(binary_path, '') from clipboard_items where pinned=0")?;
        let rows = stmt.query_map([], |row| row.get::<_, String>(0))?;
        let mut paths = Vec::new();
        for r in rows {
            let p = r?;
            if !p.is_empty() {
                paths.push(p);
            }
        }
        conn.execute("delete from clipboard_items where pinned=0", [])?;
        for p in paths {
            let _ = fs::remove_file(p);
        }
        Ok(())
    }

    pub fn toggle_pin(&self, id: i64) -> Result<(), rusqlite::Error> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "update clipboard_items set pinned = case when pinned=1 then 0 else 1 end where id=?1",
            params![id]
        )?;
        Ok(())
    }

    pub fn set_alias(&self, id: i64, alias: Option<String>) -> Result<(), rusqlite::Error> {
        let conn = self.conn.lock().unwrap();
        if let Some(ref a) = alias {
            if a.is_empty() {
                conn.execute("update clipboard_items set alias=null where id=?1", params![id])?;
            } else {
                conn.execute("update clipboard_items set alias=?1 where id=?2", params![alias, id])?;
            }
        } else {
            conn.execute("update clipboard_items set alias=null where id=?1", params![id])?;
        }
        Ok(())
    }

    pub fn swap(&self, id1: i64, id2: i64) -> Result<(), rusqlite::Error> {
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        let idx1: Option<i32> = tx.query_row(
            "select display_index from clipboard_items where id=?1",
            params![id1],
            |row| row.get(0)
        ).optional()?.flatten();
        let idx2: Option<i32> = tx.query_row(
            "select display_index from clipboard_items where id=?1",
            params![id2],
            |row| row.get(0)
        ).optional()?.flatten();

        tx.execute("update clipboard_items set display_index=?1 where id=?2", params![idx2, id1])?;
        tx.execute("update clipboard_items set display_index=?1 where id=?2", params![idx1, id2])?;
        tx.commit()?;
        Ok(())
    }

    pub fn get_item(&self, id: i64) -> Result<Option<ClipboardItem>, rusqlite::Error> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare("
            select id, content_hash, mime_type, preview, coalesce(full_content, ''),
                   is_image, coalesce(binary_path, ''), size, pinned, alias,
                   display_index, created_at, updated_at
            from clipboard_items where id = ?1
        ")?;
        let res = stmt.query_row(params![id], |row| {
            Ok(ClipboardItem {
                id: row.get(0)?,
                content_hash: row.get(1)?,
                mime_type: row.get(2)?,
                preview: row.get(3)?,
                full_content: row.get(4)?,
                is_image: row.get(5)?,
                binary_path: row.get(6)?,
                size: row.get(7)?,
                pinned: row.get(8)?,
                alias: row.get(9)?,
                display_index: row.get(10)?,
                created_at: row.get(11)?,
                updated_at: row.get(12)?,
            })
        }).optional()?;

        match res {
            Some(mut item) => {
                if item.is_image == 0 && !item.binary_path.is_empty() {
                    if let Ok(s) = fs::read_to_string(&item.binary_path) {
                        item.full_content = s;
                    }
                }
                Ok(Some(item))
            }
            None => Ok(None),
        }
    }

    pub fn insert_text(&self, content: &str, mime_type: &str) -> Result<bool, rusqlite::Error> {
        let hash = format!("{:x}", md5::compute(content));
        let ts = chrono_ms();

        let conn = self.conn.lock().unwrap();
        let mut check_stmt = conn.prepare("select count(*) from clipboard_items where content_hash = ?1")?;
        let exists: i64 = check_stmt.query_row(params![hash], |row| row.get(0))?;
        if exists > 0 {
            conn.execute(
                "update clipboard_items set updated_at = ?1, display_index = 0 where content_hash = ?2",
                params![ts, hash]
            )?;
            // return true to notify client of item order update
            return Ok(true);
        }

        let preview = make_preview(content, mime_type);
        let mut stored_content = content.to_string();
        let mut binary_path = String::new();

        if content.len() > 10240 {
            let filename = format!("clipboard_text_{}.txt", ts);
            let full_path = self.data_dir.join(filename);
            if fs::write(&full_path, content).is_ok() {
                binary_path = full_path.to_string_lossy().to_string();
                stored_content = truncate_string_bytes(content, 10240);
            }
        }

        conn.execute("
            insert into clipboard_items
              (content_hash, mime_type, preview, full_content, is_image, binary_path, size, pinned, display_index, created_at, updated_at)
            values (?1, ?2, ?3, ?4, 0, ?5, ?6, 0, 0, ?7, ?8)
        ", params![
            hash,
            mime_type,
            preview,
            stored_content,
            binary_path,
            content.len() as i64,
            ts,
            ts
        ])?;

        let _ = self.prune_internal(&conn);
        Ok(true)
    }

    pub fn insert_image(&self, data: &[u8], mime_type: &str) -> Result<bool, Box<dyn std::error::Error + Send + Sync>> {
        let hash = format!("{:x}", md5::compute(data));
        let ts = chrono_ms();

        let conn = self.conn.lock().unwrap();
        let mut check_stmt = conn.prepare("select count(*) from clipboard_items where content_hash = ?1")?;
        let exists: i64 = check_stmt.query_row(params![hash], |row| row.get(0))?;
        if exists > 0 {
            conn.execute(
                "update clipboard_items set updated_at = ?1, display_index = 0 where content_hash = ?2",
                params![ts, hash]
            )?;
            // return true to notify client of item order update
            return Ok(true);
        }

        let ext = mime_to_ext(mime_type);
        let filename = format!("clipboard_{}.{}", ts, ext);
        let full_path = self.data_dir.join(filename);

        fs::write(&full_path, data)?;

        let path_str = full_path.to_string_lossy().to_string();

        conn.execute("
            insert into clipboard_items
              (content_hash, mime_type, preview, full_content, is_image, binary_path, size, pinned, display_index, created_at, updated_at)
            values (?1, ?2, '[Image]', '', 1, ?3, ?4, 0, 0, ?5, ?6)
        ", params![
            hash,
            mime_type,
            path_str,
            data.len() as i64,
            ts,
            ts
        ])?;

        let _ = self.prune_internal(&conn);
        Ok(true)
    }

    fn prune_internal(&self, conn: &Connection) -> Result<(), rusqlite::Error> {
        // prune total unpinned items exceeding 100
        let mut stmt = conn.prepare("
            select id, coalesce(binary_path, '')
            from clipboard_items
            where pinned = 0
            order by updated_at desc
            limit -1 offset ?1
        ")?;
        let rows = stmt.query_map(params![100], |row| {
            Ok((row.get::<_, i64>(0)?, row.get::<_, String>(1)?))
        })?;

        let mut ids = Vec::new();
        let mut paths = Vec::new();
        for r in rows {
            let (id, path) = r?;
            ids.push(id);
            if !path.is_empty() {
                paths.push(path);
            }
        }

        // prune unpinned images exceeding 30
        let mut img_stmt = conn.prepare("
            select id, coalesce(binary_path, '')
            from clipboard_items
            where pinned = 0 and is_image = 1
            order by updated_at desc
            limit -1 offset ?1
        ")?;
        let img_rows = img_stmt.query_map(params![30], |row| {
            Ok((row.get::<_, i64>(0)?, row.get::<_, String>(1)?))
        })?;

        for r in img_rows {
            let (id, path) = r?;
            if !ids.contains(&id) {
                ids.push(id);
                if !path.is_empty() {
                    paths.push(path);
                }
            }
        }

        for id in ids {
            conn.execute("delete from clipboard_items where id=?1", params![id])?;
        }

        for p in paths {
            let _ = fs::remove_file(p);
        }

        // clean orphan files in data_dir
        if let Ok(entries) = fs::read_dir(&self.data_dir) {
            let mut valid_paths = std::collections::HashSet::new();
            if let Ok(mut v_stmt) = conn.prepare("select binary_path from clipboard_items where binary_path is not null and binary_path != ''") {
                if let Ok(v_rows) = v_stmt.query_map([], |row| row.get::<_, String>(0)) {
                    for r in v_rows.flatten() {
                        valid_paths.insert(PathBuf::from(r));
                    }
                }
            }

            for entry in entries.flatten() {
                let p = entry.path();
                if p.is_file() && !valid_paths.contains(&p) {
                    let _ = fs::remove_file(p);
                }
            }
        }

        // rebuild fts index, truncate wal and vacuum
        let _ = conn.execute_batch("
            insert into clipboard_fts(clipboard_fts) values('rebuild');
            pragma wal_checkpoint(TRUNCATE);
            vacuum;
        ");
        Ok(())
    }

    fn clean_legacy_html_items(&self, conn: &Connection) {
        // clean legacy items containing raw html or base64 images
        let mut stmt = match conn.prepare("
            select id, coalesce(full_content, ''), coalesce(binary_path, ''), mime_type
            from clipboard_items
            where is_image = 0 and (preview like '%<meta%' or full_content like '%data:image/%' or mime_type = 'text/html')
        ") {
            Ok(s) => s,
            Err(_) => return,
        };

        let rows: Vec<(i64, String, String, String)> = match stmt.query_map([], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?))
        }) {
            Ok(mapped) => mapped.flatten().collect(),
            Err(_) => return,
        };

        for (id, mut full_content, binary_path, _mime_type) in rows {
            if !binary_path.is_empty() {
                if let Ok(s) = fs::read_to_string(&binary_path) {
                    full_content = s;
                }
            }

            // check if contains base64 image
            if let Some(src_pos) = full_content.find("data:image/") {
                let rest = &full_content[src_pos + "data:image/".len()..];
                if let Some(semi_pos) = rest.find(';') {
                    let format = &rest[..semi_pos];
                    let after_semi = &rest[semi_pos + 1..].trim_start();
                    if after_semi.starts_with("base64,") {
                        let b64_part = &after_semi["base64,".len()..].trim_start();
                        let end_pos = b64_part
                            .find(|c| c == '"' || c == '\'' || c == ' ' || c == '>' || c == '\n' || c == '\r')
                            .unwrap_or(b64_part.len());
                        let raw_b64: String = b64_part[..end_pos]
                            .chars()
                            .filter(|c| !c.is_whitespace())
                            .collect();
                        if let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(&raw_b64) {
                            if !bytes.is_empty() {
                                let ext = if format == "jpg" { "jpeg" } else { format };
                                let ts = chrono_ms();
                                let filename = format!("clipboard_{}.{}", ts, ext);
                                let full_path = self.data_dir.join(filename);
                                if fs::write(&full_path, &bytes).is_ok() {
                                    let path_str = full_path.to_string_lossy().to_string();
                                    let mime = format!("image/{}", ext);
                                    let _ = conn.execute(
                                        "update clipboard_items set is_image=1, mime_type=?1, preview='[Image]', binary_path=?2, full_content='', size=?3 where id=?4",
                                        params![mime, path_str, bytes.len() as i64, id]
                                    );
                                    if !binary_path.is_empty() && binary_path != path_str {
                                        let _ = fs::remove_file(binary_path);
                                    }
                                    continue;
                                }
                            }
                        }
                    }
                }
            }

            // if not an image, clean html tags from preview and content
            let clean = strip_html_tags(&full_content);
            let preview = truncate_string_bytes(&clean, 100);
            let _ = conn.execute(
                "update clipboard_items set preview=?1, full_content=?2, binary_path='' where id=?3",
                params![preview, clean, id]
            );
            if !binary_path.is_empty() {
                let _ = fs::remove_file(binary_path);
            }
        }
    }
}

fn strip_html_tags(html: &str) -> String {
    let mut result = String::with_capacity(html.len());
    let mut in_tag = false;
    let mut in_style_or_script = false;
    let chars: Vec<char> = html.chars().collect();
    let mut i = 0;

    while i < chars.len() {
        if !in_tag && chars[i] == '<' {
            in_tag = true;
            let remaining: String = chars[i..std::cmp::min(i + 8, chars.len())].iter().collect();
            let rem_low = remaining.to_lowercase();
            if rem_low.starts_with("<style") || rem_low.starts_with("<script") {
                in_style_or_script = true;
            } else if rem_low.starts_with("</style") || rem_low.starts_with("</script") {
                in_style_or_script = false;
            }
            i += 1;
            continue;
        }

        if in_tag {
            if chars[i] == '>' {
                in_tag = false;
            }
            i += 1;
            continue;
        }

        if !in_style_or_script {
            result.push(chars[i]);
        }
        i += 1;
    }

    result
        .replace("&nbsp;", " ")
        .replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&#39;", "'")
        .trim()
        .to_string()
}

async fn extract_image_from_html(html: &str) -> Option<(Vec<u8>, String)> {
    // 1. check for base64 data uri (common in google docs image copy)
    if let Some(src_pos) = html.find("data:image/") {
        let rest = &html[src_pos + "data:image/".len()..];
        if let Some(semi_pos) = rest.find(';') {
            let format = &rest[..semi_pos];
            let after_semi = &rest[semi_pos + 1..].trim_start();
            if after_semi.starts_with("base64,") {
                let b64_part = &after_semi["base64,".len()..].trim_start();
                let end_pos = b64_part
                    .find(|c| c == '"' || c == '\'' || c == ' ' || c == '>' || c == '\n' || c == '\r')
                    .unwrap_or(b64_part.len());
                let raw_b64: String = b64_part[..end_pos]
                    .chars()
                    .filter(|c| !c.is_whitespace())
                    .collect();
                if let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(&raw_b64) {
                    if !bytes.is_empty() {
                        let mime = format!("image/{}", if format == "jpg" { "jpeg" } else { format });
                        return Some((bytes, mime));
                    }
                }
            }
        }
    }

    // 2. check for standalone img tag with http/https url (e.g. google docs remote image)
    if let Some(img_pos) = html.find("<img") {
        let rest = &html[img_pos..];
        if let Some(src_pos) = rest.find("src=") {
            let after_src = &rest[src_pos + 4..].trim_start();
            if let Some(quote) = after_src.chars().next() {
                if quote == '"' || quote == '\'' {
                    let url_candidate = &after_src[1..];
                    if let Some(end_quote) = url_candidate.find(quote) {
                        let url = &url_candidate[..end_quote];
                        if (url.starts_with("https://") || url.starts_with("http://")) && !url.contains("data:image") {
                            // only treat as image if the html does not contain substantial text body
                            let stripped = strip_html_tags(html);
                            if stripped.len() < 20 {
                                if let Ok(client) = reqwest::Client::builder()
                                    .timeout(std::time::Duration::from_millis(2500))
                                    .build()
                                {
                                    if let Ok(resp) = client.get(url).send().await {
                                        if resp.status().is_success() {
                                            let content_type = resp
                                                .headers()
                                                .get("content-type")
                                                .and_then(|h| h.to_str().ok())
                                                .unwrap_or("image/png")
                                                .to_string();
                                            if let Ok(bytes) = resp.bytes().await {
                                                if !bytes.is_empty() {
                                                    let mime = if content_type.starts_with("image/") {
                                                        content_type.split(';').next().unwrap_or("image/png").trim().to_string()
                                                    } else {
                                                        "image/png".to_string()
                                                    };
                                                    return Some((bytes.to_vec(), mime));
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    None
}

fn chrono_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as i64
}

fn make_preview(content: &str, mime_type: &str) -> String {
    if mime_type == "text/uri-list" {
        let uri = content.trim();
        let first_uri = uri.lines().next().unwrap_or(uri);
        if first_uri.starts_with("file://") {
            let path = Path::new(&first_uri[7..]);
            if let Some(filename) = path.file_name() {
                return format!("[File] {}", filename.to_string_lossy());
            }
        }
    }

    // if content is html, strip tags so preview is human-readable text
    if mime_type == "text/html" || content.trim_start().starts_with('<') {
        let clean = strip_html_tags(content);
        if !clean.is_empty() {
            return truncate_string_bytes(&clean, 100);
        }
    }

    truncate_string_bytes(content, 100)
}

fn truncate_string_bytes(s: &str, limit: usize) -> String {
    if s.len() <= limit {
        return s.to_string();
    }
    let target = if limit >= 3 { limit - 3 } else { 0 };
    let mut end = target;
    while end > 0 && !s.is_char_boundary(end) {
        end -= 1;
    }
    if end == 0 && target > 0 {
        // If we somehow couldn't find a boundary, just return '...'
        return "...".to_string();
    }
    format!("{}...", &s[..end])
}

fn mime_to_ext(mime: &str) -> &'static str {
    match mime {
        "image/png" => "png",
        "image/jpeg" | "image/jpg" => "jpg",
        "image/gif" => "gif",
        "image/webp" => "webp",
        "image/bmp" => "bmp",
        _ => "img",
    }
}

pub fn spawn_watcher(
    manager: Arc<ClipboardManager>,
    on_change: mpsc::UnboundedSender<()>,
) {
    tokio::spawn(async move {
        loop {
            let mut cmd = tokio::process::Command::new("wl-paste");
            cmd.args(&["--watch", "echo", "CLIPBOARD_CHANGE"])
                .stdout(std::process::Stdio::piped())
                .stderr(std::process::Stdio::null());
            unsafe {
                cmd.pre_exec(|| {
                    libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                    Ok(())
                });
            }
            let mut child = match cmd.spawn() {
                Ok(child) => child,
                Err(e) => {
                    eprintln!("failed to start wl-paste --watch: {}, retrying in 2s", e);
                    tokio::time::sleep(tokio::time::Duration::from_secs(2)).await;
                    continue;
                }
            };

            let stdout = child.stdout.take().unwrap();
            let reader = BufReader::new(stdout);
            let mut lines = reader.lines();
            
            let mut debounce_task: Option<tokio::task::JoinHandle<()>> = None;

            while let Ok(Some(line)) = lines.next_line().await {
                if line.trim() == "CLIPBOARD_CHANGE" {
                    let mgr = manager.clone();
                    let tx = on_change.clone();

                    if let Some(task) = debounce_task.take() {
                        task.abort();
                    }

                    debounce_task = Some(tokio::spawn(async move {
                        // wait for spammy events to settle and payload to be ready
                        tokio::time::sleep(tokio::time::Duration::from_millis(50)).await;
                        
                        match check_and_insert(&mgr).await {
                            Ok(inserted) => {
                                if inserted {
                                    let _ = tx.send(());
                                }
                            }
                            Err(e) => {
                                eprintln!("clipboard check/insert error: {}", e);
                            }
                        }
                    }));
                }
            }

            let _ = child.kill().await;
            tokio::time::sleep(tokio::time::Duration::from_millis(500)).await;
        }
    });
}

async fn check_and_insert(manager: &ClipboardManager) -> Result<bool, String> {
    let mut types = Vec::new();
    for attempt in 0..3 {
        if let Ok(t) = wl_paste_list_types().await {
            if !t.is_empty() {
                types = t;
                break;
            }
        }
        tokio::time::sleep(tokio::time::Duration::from_millis(40 * (attempt + 1))).await;
    }

    // wl-copy --sensitive advertises this hint alongside the plaintext.
    if types.is_empty() || types.iter().any(|m| m == "x-kde-passwordManagerHint") {
        return Ok(false);
    }

    for mime in &types {
        if mime.starts_with("image/") {
            if let Ok(data) = wl_paste_bytes(mime).await {
                if !data.is_empty() {
                    return manager.insert_image(&data, mime).map_err(|e| e.to_string());
                }
            }
        }
    }

    if types.iter().any(|m| m == "text/uri-list") {
        if let Ok(uri_list) = wl_paste("text/uri-list").await {
            if !uri_list.is_empty() {
                let cleaned = uri_list.replace('\r', "");
                return manager.insert_text(&cleaned, "text/uri-list").map_err(|e| e.to_string());
            }
        }
    }

    // check if html payload contains an image (e.g. google docs image copy)
    if let Some(html_mime) = types.iter().find(|m| m.starts_with("text/html")) {
        if let Ok(html) = wl_paste(html_mime).await {
            if !html.is_empty() {
                if let Some((img_bytes, img_mime)) = extract_image_from_html(&html).await {
                    let stripped = strip_html_tags(&html);
                    if stripped.len() < 50 {
                        return manager.insert_image(&img_bytes, &img_mime).map_err(|e| e.to_string());
                    }
                }
            }
        }
    }

    for mime in &["text/plain;charset=utf-8", "text/plain", "UTF8_STRING", "STRING"] {
        if types.iter().any(|m| m == mime) {
            if let Ok(text) = wl_paste(mime).await {
                if !text.trim().is_empty() {
                    let cleaned = text.replace('\r', "");
                    return manager.insert_text(&cleaned, "text/plain").map_err(|e| e.to_string());
                }
            }
        }
    }

    for mime in &types {
        if mime.starts_with("text/") {
            if let Ok(text) = wl_paste(mime).await {
                if !text.trim().is_empty() {
                    let cleaned = text.replace('\r', "");
                    return manager.insert_text(&cleaned, mime).map_err(|e| e.to_string());
                }
            }
        }
    }

    Ok(false)
}

async fn wl_paste(mime: &str) -> Result<String, String> {
    for _ in 0..2 {
        let child_fut = tokio::process::Command::new("wl-paste")
            .args(&["--no-newline", "--type", mime])
            .output();

        if let Ok(Ok(out)) = tokio::time::timeout(tokio::time::Duration::from_millis(1500), child_fut).await {
            if out.status.success() {
                return Ok(String::from_utf8_lossy(&out.stdout).to_string());
            }
        }
        tokio::time::sleep(tokio::time::Duration::from_millis(30)).await;
    }
    Err("wl-paste failed or timed out".to_string())
}

async fn wl_paste_bytes(mime: &str) -> Result<Vec<u8>, String> {
    for _ in 0..2 {
        let child_fut = tokio::process::Command::new("wl-paste")
            .args(&["--no-newline", "--type", mime])
            .output();

        if let Ok(Ok(out)) = tokio::time::timeout(tokio::time::Duration::from_millis(1500), child_fut).await {
            if out.status.success() {
                return Ok(out.stdout);
            }
        }
        tokio::time::sleep(tokio::time::Duration::from_millis(30)).await;
    }
    Err("wl-paste bytes failed or timed out".to_string())
}

async fn wl_paste_list_types() -> Result<Vec<String>, String> {
    for _ in 0..2 {
        let child_fut = tokio::process::Command::new("wl-paste")
            .arg("--list-types")
            .output();

        if let Ok(Ok(out)) = tokio::time::timeout(tokio::time::Duration::from_millis(1500), child_fut).await {
            if out.status.success() {
                let s = String::from_utf8_lossy(&out.stdout);
                let mut list = Vec::new();
                for line in s.lines() {
                    let trimmed = line.trim();
                    if !trimmed.is_empty() {
                        list.push(trimmed.to_string());
                    }
                }
                if !list.is_empty() {
                    return Ok(list);
                }
            }
        }
        tokio::time::sleep(tokio::time::Duration::from_millis(30)).await;
    }
    Err("wl-paste list types failed or timed out".to_string())
}

pub async fn copy_to_clipboard(item: &ClipboardItem) -> Result<(), std::io::Error> {
    let mime = if item.mime_type.is_empty() { "text/plain" } else { &item.mime_type };
    if item.is_image == 1 && !item.binary_path.is_empty() {
        let file = fs::read(&item.binary_path)?;
        let mut child = tokio::process::Command::new("wl-copy")
            .args(&["--type", mime])
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .spawn()?;
        if let Some(mut stdin) = child.stdin.take() {
            use tokio::io::AsyncWriteExt;
            let _ = stdin.write_all(&file).await;
            // drop stdin → EOF → wl-copy serves the data and stays alive as server
        }
    } else {
        let mut child = tokio::process::Command::new("wl-copy")
            .args(&["--type", mime])
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .spawn()?;
        if let Some(mut stdin) = child.stdin.take() {
            use tokio::io::AsyncWriteExt;
            let _ = stdin.write_all(item.full_content.as_bytes()).await;
        }
        // detach — wl-copy keeps running until another app replaces the selection
        let _ = child;
    }
    Ok(())
}

pub fn clear_system_clipboard_if_matches(hash: &str) {
    let hash_clone = hash.to_string();
    tokio::spawn(async move {
        if let Ok(text) = wl_paste("text/plain").await {
            let cur_hash = format!("{:x}", md5::compute(text));
            if cur_hash == hash_clone {
                let _ = tokio::process::Command::new("wl-copy")
                    .arg("--clear")
                    .output()
                    .await;
            }
        }
    });
}

fn is_word_boundary(haystack: &str, needle: &str) -> bool {
    let mut start = 0;
    while let Some(pos) = haystack[start..].find(needle) {
        let abs_pos = start + pos;
        let before_ok = if abs_pos == 0 {
            true
        } else {
            let prev_char = haystack[..abs_pos].chars().last().unwrap_or(' ');
            !prev_char.is_alphanumeric()
        };
        let after_pos = abs_pos + needle.len();
        let after_ok = if after_pos >= haystack.len() {
            true
        } else {
            let next_char = haystack[after_pos..].chars().next().unwrap_or(' ');
            !next_char.is_alphanumeric()
        };

        if before_ok && after_ok {
            return true;
        }
        start = abs_pos + 1;
        if start >= haystack.len() {
            break;
        }
    }
    false
}

fn create_snippet(content: &str, query: &str) -> String {
    let content_lower = content.to_lowercase();
    let query_lower = query.to_lowercase();

    let match_byte_idx = if let Some(idx) = content_lower.find(&query_lower) {
        idx
    } else {
        let first_term = query_lower.split_whitespace().next().unwrap_or("");
        if !first_term.is_empty() {
            content_lower.find(first_term).unwrap_or(0)
        } else {
            0
        }
    };

    let char_indices: Vec<(usize, char)> = content.char_indices().collect();
    if char_indices.is_empty() {
        return String::new();
    }

    let match_char_idx = char_indices.iter().position(|(b, _)| *b >= match_byte_idx).unwrap_or(0);
    let start_char = match_char_idx.saturating_sub(25);
    let end_char = std::cmp::min(char_indices.len(), match_char_idx + 85);

    let start_byte = char_indices[start_char].0;
    let end_byte = if end_char < char_indices.len() {
        char_indices[end_char].0
    } else {
        content.len()
    };

    let raw_slice = &content[start_byte..end_byte];
    let cleaned = raw_slice.replace(['\n', '\r', '\t'], " ");
    let trimmed = cleaned.trim();

    let mut snippet = String::new();
    if start_char > 0 {
        snippet.push_str("...");
    }
    snippet.push_str(trimmed);
    if end_char < char_indices.len() {
        snippet.push_str("...");
    }
    snippet
}

fn levenshtein(a: &str, b: &str) -> usize {
    let b_chars: Vec<char> = b.chars().collect();
    let b_len = b_chars.len();
    if b_len == 0 {
        return a.chars().count();
    }
    let mut prev_row: Vec<usize> = (0..=b_len).collect();
    let mut curr_row: Vec<usize> = vec![0; b_len + 1];

    for (i, ca) in a.chars().enumerate() {
        curr_row[0] = i + 1;
        for (j, &cb) in b_chars.iter().enumerate() {
            let cost = if ca == cb { 0 } else { 1 };
            curr_row[j + 1] = std::cmp::min(
                std::cmp::min(curr_row[j] + 1, prev_row[j + 1] + 1),
                prev_row[j] + cost,
            );
        }
        prev_row.copy_from_slice(&curr_row);
    }
    prev_row[b_len]
}

fn is_fuzzy_word_match(query: &str, word: &str) -> bool {
    let q_len = query.chars().count();
    let w_len = word.chars().count();
    if q_len < 3 || w_len < 3 {
        return false;
    }
    if q_len.abs_diff(w_len) > 2 {
        return false;
    }
    if word.starts_with(query) {
        return true;
    }
    let max_dist = if q_len <= 5 { 1 } else { 2 };
    levenshtein(query, word) <= max_dist
}
