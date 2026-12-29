use serde::{Deserialize, Serialize};

use fff_search::file_picker::{FilePicker, FilePickerOptions, FuzzySearchOptions};
use fff_search::shared::{SharedFilePicker, SharedFrecency};
use fff_search::types::PaginationArgs;
use fff_search::QueryParser;

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct FileHit {
    pub path: String,
    pub name: String,
    pub dir: String,
    pub score: i32,
}

#[derive(Default)]
pub struct FileSearcher {
    shared_picker: SharedFilePicker,
    started: bool,
}

impl FileSearcher {
    pub fn search(&mut self, query: &str, limit: usize) -> Vec<FileHit> {
        let trimmed = query.trim();
        if trimmed.is_empty() {
            return Vec::new();
        }

        if !self.started {
            let Ok(home) = std::env::var("HOME") else {
                return Vec::new();
            };
            let options = FilePickerOptions {
                base_path: home,
                watch: true,
                enable_home_dir_scanning: true,
                ..Default::default()
            };
            if let Err(err) = FilePicker::new_with_shared_state(
                self.shared_picker.clone(),
                SharedFrecency::default(),
                options,
            ) {
                eprintln!("failed to initialize file picker: {}", err);
                return Vec::new();
            }
            self.started = true;
        }
        // The picker publishes its scan asynchronously. Keep the first query.
        self.shared_picker
            .wait_for_scan(std::time::Duration::from_secs(30));

        let guard = match self.shared_picker.read() {
            Ok(guard) => guard,
            Err(_) => return Vec::new(),
        };

        let picker = match guard.as_ref() {
            Some(p) => p,
            None => return Vec::new(),
        };

        if picker.is_scan_active() {
            return Vec::new();
        }

        let parser = QueryParser::default();
        let parsed_query = parser.parse(trimmed);

        let cap = if limit == 0 { 50 } else { limit.min(50) };

        let options = FuzzySearchOptions {
            pagination: PaginationArgs {
                offset: 0,
                limit: cap,
            },
            ..Default::default()
        };

        let search_results = picker.fuzzy_search(&parsed_query, None, options);

        let mut hits = Vec::with_capacity(search_results.items.len());
        for (i, item) in search_results.items.iter().enumerate() {
            let abs_path = item.absolute_path(picker, &picker.base_path);
            let path = abs_path.to_string_lossy().to_string();
            let name = item.file_name(picker);
            let dir = abs_path
                .parent()
                .map(|p| p.to_string_lossy().to_string())
                .unwrap_or_default();
            let score = search_results.scores.get(i).map(|s| s.total).unwrap_or(0);

            hits.push(FileHit {
                path,
                name,
                dir,
                score,
            });
        }

        hits
    }
}
