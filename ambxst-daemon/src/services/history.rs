use super::{load, store, Result};
use serde_json::{json, Value};
use std::{
    collections::{HashMap, HashSet},
    path::Path,
};

#[derive(Default)]
pub struct History {
    items: HashMap<i64, Value>,
}

fn id(item: &Value) -> Result<i64> {
    item["id"]
        .as_i64()
        .ok_or_else(|| "Missing notification ID".into())
}

fn newest(mut items: Vec<Value>, per_summary: bool) -> Vec<Value> {
    let mut counts = HashMap::new();
    items.sort_by_key(|v| std::cmp::Reverse(v["time"].as_i64().unwrap_or(0)));
    if per_summary {
        items.retain(|v| {
            let key = (
                v["appName"].as_str().unwrap_or("").to_owned(),
                v["summary"].as_str().unwrap_or("").to_owned(),
            );
            let count = counts.entry(key).or_insert(0);
            *count += 1;
            *count <= 5
        });
    }
    items.truncate(50);
    items
}

impl History {
    pub fn handle(&mut self, path: &Path, req: &Value) -> Result<Value> {
        match req["op"].as_str() {
            Some("load") => {
                let Value::Array(items) = load(path, json!([]))? else {
                    return Err("Invalid history file".into());
                };
                let mut items = newest(items, false);
                let mut max_id = 0;
                self.items.clear();
                for item in &mut items {
                    let key = id(item)?;
                    max_id = max_id.max(key);
                    item["isCached"] = json!(true);
                    self.items.insert(key, item.clone());
                }
                Ok(json!({"items":items,"offset":max_id+1}))
            }
            Some("sync") => {
                let ids: HashSet<_> = req["ids"]
                    .as_array()
                    .ok_or("Missing notification IDs")?
                    .iter()
                    .filter_map(Value::as_i64)
                    .filter(|&v| v >= 0)
                    .collect();
                for mut item in req["updates"]
                    .as_array()
                    .ok_or("Invalid notifications")?
                    .iter()
                    .cloned()
                {
                    let key = id(&item)?;
                    item.as_object_mut().unwrap().retain(|k, _| {
                        matches!(
                            k.as_str(),
                            "id" | "actions"
                                | "appIcon"
                                | "appName"
                                | "body"
                                | "image"
                                | "summary"
                                | "time"
                                | "urgency"
                                | "isCached"
                        )
                    });
                    self.items.insert(key, item);
                }
                self.items.retain(|key, _| ids.contains(key));
                if ids.len() != self.items.len() {
                    return Err("History needs a full refresh".into());
                }
                let saved = newest(self.items.values().cloned().collect(), true);
                store(path, &Value::Array(saved)).map_err(|e| e.to_string())?;
                Ok(json!({"saved":true}))
            }
            _ => Err("Invalid history request".into()),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn limits_and_updates() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("history.json");
        let mut history = History::default();
        let ids: Vec<_> = (-1..8).collect();
        let updates: Vec<_> = ids
            .iter()
            .map(|i| json!({"id":i,"time":i,"summary":"same","popup":true}))
            .collect();
        history
            .handle(&file, &json!({"op":"sync","ids":ids,"updates":updates}))
            .unwrap();
        let restored = history.handle(&file, &json!({"op":"load"})).unwrap();
        assert_eq!(restored["items"].as_array().unwrap().len(), 5);
        assert_eq!(restored["offset"], 8);
        assert_eq!(
            restored["items"][0],
            json!({"id":7,"time":7,"summary":"same","isCached":true})
        );
        history
            .handle(
                &file,
                &json!({"op":"sync","ids":[7],"updates":[{"id":7,"image":"updated"}]}),
            )
            .unwrap();
        assert_eq!(
            load(&file, Value::Null).unwrap(),
            json!([{"id":7,"image":"updated"}])
        );
        history
            .handle(&file, &json!({"op":"sync","ids":[],"updates":[]}))
            .unwrap();
        assert_eq!(load(&file, Value::Null).unwrap(), json!([]));
    }
}
