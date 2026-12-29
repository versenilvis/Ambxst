use super::{ical, load, store, Result};
use chrono::{
    DateTime, Days, Duration, Months, NaiveDate as Date, NaiveDateTime as Stamp, NaiveTime,
};
use serde_json::{json, Value};
use std::{
    collections::{HashMap, HashSet},
    fs,
    path::PathBuf,
};

const MODES: [&str; 2] = ["fixed", "before"];
fn key(title: &str) -> String {
    title
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}
fn uid() -> Result<String> {
    fs::read_to_string("/proc/sys/kernel/random/uuid")
        .map(|s| s.trim().replace('-', ""))
        .map_err(|e| e.to_string())
}
fn string(v: &Value) -> &str {
    v.as_str().unwrap_or("")
}
fn date(v: &Value) -> Result<Date> {
    string(v).parse().map_err(|_| "Invalid date.".into())
}
fn clock(v: &Value) -> Result<NaiveTime> {
    let t = string(v);
    if t.len() == 5 && t.as_bytes()[2] == b':' {
        if let Ok(time) = NaiveTime::parse_from_str(t, "%H:%M") {
            return Ok(time);
        }
    }
    Err("Use a 24-hour time, for example 09:30.".into())
}
fn local(stamp: i64) -> Result<Stamp> {
    // Calendar reminders follow local wall time, including across DST boundaries.
    let mut parts = std::mem::MaybeUninit::uninit();
    let tm = unsafe {
        if libc::localtime_r(&stamp, parts.as_mut_ptr()).is_null() {
            return Err("Invalid local time".into());
        }
        parts.assume_init()
    };
    Date::from_ymd_opt(tm.tm_year + 1900, tm.tm_mon as u32 + 1, tm.tm_mday as u32)
        .and_then(|d| d.and_hms_opt(tm.tm_hour as u32, tm.tm_min as u32, tm.tm_sec as u32))
        .ok_or_else(|| "Invalid local date".into())
}

fn reminders(data: &Value, entry: &Value) -> Value {
    if entry["note"] == true {
        return json!({});
    }
    let rules = &data["rules"][key(string(&entry["title"]))];
    let own = &data["overrides"][string(&entry["id"])];
    let mut out = json!({});
    for mode in MODES {
        let shared = own.get(mode).is_none() && rules.get(mode).is_some();
        out[mode] = json!({"value":if shared {&rules[mode]}else{&own[mode]},"shared":shared});
    }
    out
}

fn save(data: &mut Value, entry: &Value) -> Result<()> {
    let day = date(&entry["day"])?;
    let title = string(&entry["title"]).trim();
    if title.is_empty() {
        return Err("Enter a title.".into());
    }
    let note = entry["note"] == true;
    let imported = entry["imported"] == true;
    if !note && (!imported || !string(&entry["at"]).is_empty()) {
        clock(&entry["at"])?;
    }
    let id = match string(&entry["id"]) {
        "" => uid()?,
        s => s.to_owned(),
    };
    if !imported {
        data["entries"][&id] = json!({"id":id,"day":day.to_string(),"title":title,
            "at":if note {""}else{string(&entry["at"])},"body":string(&entry["body"]),
            "note":note,"weekly":!note && entry["weekly"]==true});
    }
    if note {
        return Ok(());
    }
    let name = key(title);
    let mut rules = data["rules"].get(&name).cloned().unwrap_or(json!({}));
    let mut own = data["overrides"].get(&id).cloned().unwrap_or(json!({}));
    for mode in MODES {
        let Some(config) = entry["reminders"].get(mode) else {
            continue;
        };
        let value = &config["value"];
        if !value.is_null() {
            if mode == "fixed" {
                clock(value)?;
            } else if !matches!(value.as_i64(), Some(1..=1440)) {
                return Err("Choose 1 to 1440 minutes before the event.".into());
            }
        }
        if config["shared"] == true {
            own.as_object_mut().ok_or("Invalid reminder")?.remove(mode);
            if rules[mode] != *value {
                for other in data["overrides"]
                    .as_object_mut()
                    .ok_or("Invalid overrides")?
                    .values_mut()
                {
                    if other["name"] == name {
                        other.as_object_mut().unwrap().remove(mode);
                    }
                }
            }
            if value.is_null() {
                rules.as_object_mut().ok_or("Invalid rules")?.remove(mode);
            } else {
                rules[mode] = value.clone()
            }
        } else if !value.is_null() || rules.get(mode).is_some() {
            own[mode] = value.clone()
        } else {
            own.as_object_mut().ok_or("Invalid reminder")?.remove(mode);
        }
    }
    if rules.as_object().is_some_and(|r| r.is_empty()) {
        data["rules"].as_object_mut().unwrap().remove(&name);
    } else {
        data["rules"][&name] = rules
    }
    if MODES.iter().any(|m| own.get(m).is_some()) {
        own["name"] = json!(name);
        data["overrides"][id] = own;
    } else {
        data["overrides"].as_object_mut().unwrap().remove(&id);
    }
    Ok(())
}

fn import(data: &mut Value, path: &str) -> Result<usize> {
    if !path.to_lowercase().ends_with(".ics")
        || !fs::metadata(path).is_ok_and(|m| m.is_file() && m.len() <= 10_000_000)
    {
        return Err("Choose an .ics file up to 10 MB.".into());
    }
    let input = fs::read_to_string(path).map_err(|e| e.to_string())?;
    let (zones, events) = ical::parse(input.trim_start_matches('\u{feff}'), None)?;
    let mut series = HashMap::<String, String>::new();
    for event in events {
        series.entry(event.uid).or_default().push_str(&event.raw);
    }
    let zone = uid()?;
    data["zones"][&zone] = json!(zones);
    let count = series.len();
    for (id, raw) in series {
        data["imports"][id] = json!({"events":raw,"zone":zone});
    }
    let used: HashSet<_> = data["imports"]
        .as_object()
        .unwrap()
        .values()
        .map(|v| string(&v["zone"]).to_owned())
        .collect();
    data["zones"]
        .as_object_mut()
        .unwrap()
        .retain(|k, _| used.contains(k));
    Ok(count)
}

fn month(data: &Value, month: &str) -> Result<Value> {
    let first: Date = format!("{month}-01").parse().map_err(|_| "Invalid month")?;
    let end = first
        .checked_add_months(Months::new(1))
        .ok_or("Invalid month")?;
    let mut days = json!({});
    let mut add = |mut item: Value| {
        if data["overrides"][string(&item["id"])]["hidden"] == true {
            return;
        }
        let day = string(&item["day"]).to_string();
        item["reminders"] = reminders(data, &item);
        let items = days
            .as_object_mut()
            .unwrap()
            .entry(day)
            .or_insert_with(|| json!([]));
        items.as_array_mut().unwrap().push(item);
    };
    for entry in data["entries"].as_object().unwrap().values() {
        let mut day = date(&entry["day"])?;
        let weekly = entry["weekly"] == true;
        if weekly && day < first {
            day = first + Duration::days((day - first).num_days().rem_euclid(7))
        }
        while day >= first && day < end {
            let mut item = entry.clone();
            item["origin"] = item["day"].clone();
            item["day"] = json!(day.to_string());
            add(item);
            if !weekly {
                break;
            }
            day += Duration::weeks(1);
        }
    }
    let from = (first - Days::new(1)).format("%Y%m%dT000000Z").to_string();
    let to = (end + Days::new(1)).format("%Y%m%dT000000Z").to_string();
    for (id, series) in data["imports"].as_object().unwrap() {
        let zones = string(&data["zones"][string(&series["zone"])]);
        let raw = string(&series["events"]);
        let input = format!("BEGIN:VCALENDAR\r\nVERSION:2.0\r\n{zones}{raw}END:VCALENDAR\r\n");
        let (_, events) = ical::parse(&input, Some((&from, &to)))?;
        let overrides: HashSet<_> = events.iter().filter_map(|e| e.override_id).collect();
        for event in events {
            let convert = |stamp: i64| {
                if event.floating {
                    DateTime::from_timestamp(stamp, 0)
                        .map(|dt| dt.naive_utc())
                        .ok_or_else(|| "Invalid time".to_string())
                } else {
                    local(stamp)
                }
            };
            for (stamp, stop) in event.spans {
                if event.override_id.is_none() && overrides.contains(&stamp) {
                    continue;
                }
                let dt = convert(stamp)?;
                let until = convert(stamp.max(stop.saturating_sub(1)))?.date();
                let mut day = dt.date().max(first);
                while day < end && day <= until {
                    add(
                        json!({"id":format!("ics:{id}:{stamp}"),"day":day.to_string(),"title":event.title,"body":event.body,
                        "at":if event.all_day {String::new()}else{dt.format("%H:%M").to_string()},
                        "imported":true,"startDay":dt.date().to_string(),"endDay":until.to_string()}),
                    );
                    day += Duration::days(1);
                }
            }
        }
    }
    fn order(v: &Value) -> (bool, &str, &str) {
        (v["note"] == true, string(&v["at"]), string(&v["title"]))
    }
    for items in days.as_object_mut().unwrap().values_mut() {
        items
            .as_array_mut()
            .unwrap()
            .sort_by(|a, b| order(a).cmp(&order(b)));
    }
    Ok(days)
}

struct Agenda {
    path: PathBuf,
    data: Value,
    cache: HashMap<String, Value>,
}
impl Agenda {
    pub fn open(path: PathBuf) -> Result<Self> {
        let data = load(
            &path,
            json!({"entries":{},"imports":{},"rules":{},"overrides":{},"sent":{}}),
        )?;
        for field in ["entries", "imports", "rules", "overrides", "sent"] {
            if !data[field].is_object() {
                return Err(format!("Invalid calendar {field}"));
            }
        }
        for field in ["entries", "imports", "rules", "overrides"] {
            if data[field]
                .as_object()
                .unwrap()
                .values()
                .any(|v| !v.is_object())
            {
                return Err(format!("Invalid calendar {field}"));
            }
        }
        if data.get("zones").is_some_and(|v| !v.is_object()) {
            return Err("Invalid time zones".into());
        }
        Ok(Self {
            path,
            data,
            cache: HashMap::new(),
        })
    }

    fn days(&mut self, name: &str) -> Result<&Value> {
        if !self.cache.contains_key(name) {
            let value = month(&self.data, name)?;
            if self.cache.len() >= 12 {
                self.cache.clear()
            }
            self.cache.insert(name.to_owned(), value);
        }
        Ok(&self.cache[name])
    }

    fn due(&mut self, now: Stamp) -> Result<Value> {
        let mut pending = Vec::new();
        for offset in -1..=1 {
            let day = now.date() + Duration::days(offset);
            let key = day.to_string();
            let Some(items) = self.days(&key[..7])?[&key].as_array() else {
                continue;
            };
            for item in items {
                if item["note"] == true || item.get("startDay").is_some_and(|d| d != &key) {
                    continue;
                }
                for mode in MODES {
                    let value = &item["reminders"][mode]["value"];
                    if value.is_null() {
                        continue;
                    }
                    let when = if mode == "fixed" {
                        day.and_time(clock(value)?)
                    } else {
                        let time = if item["at"] == "" {
                            NaiveTime::MIN
                        } else {
                            clock(&item["at"])?
                        };
                        let lead = value
                            .as_i64()
                            .filter(|n| (1..=1440).contains(n))
                            .ok_or("Invalid lead time")?;
                        day.and_time(time) - Duration::minutes(lead)
                    };
                    if (0..60).contains(&(now - when).num_seconds()) {
                        let token = format!(
                            "{}:{key}:{mode}:{}",
                            string(&item["id"]),
                            when.format("%Y-%m-%dT%H:%M:%S")
                        );
                        pending.push((token,json!({"title":item["title"],"day":key,"at":item["at"],"mode":mode,"value":value})));
                    }
                }
            }
        }
        let mut alerts = Vec::new();
        let mut sent = self.data["sent"].clone();
        for (token, alert) in pending {
            if sent.get(&token).is_some() {
                continue;
            }
            sent[token] = json!(now.format("%Y-%m-%dT%H:%M:%S").to_string());
            alerts.push(alert);
        }
        if !alerts.is_empty() {
            let cutoff = (now - Duration::days(2))
                .format("%Y-%m-%dT%H:%M:%S")
                .to_string();
            sent.as_object_mut()
                .unwrap()
                .retain(|_, v| string(v) >= cutoff.as_str());
            let mut next = self.data.clone();
            next["sent"] = sent;
            store(&self.path, &next).map_err(|e| e.to_string())?;
            self.data = next;
        }
        Ok(json!({"alerts":alerts}))
    }

    pub fn handle(&mut self, req: &Value) -> Result<Value> {
        let op = string(&req["op"]);
        if op == "tick" {
            return self.due(local(unsafe { libc::time(std::ptr::null_mut()) })?);
        }
        // Commit a validated copy so a bad reminder or failed write cannot leak into a later save.
        let mut next = self.data.clone();
        let mut response = json!({"changed":true});
        match op {
            "save" => save(&mut next, &req["entry"])?,
            "delete" => {
                let id = string(&req["id"]);
                if id.starts_with("ics:") {
                    next["overrides"][id] = json!({"hidden":true})
                } else {
                    for section in ["entries", "overrides"] {
                        next[section].as_object_mut().unwrap().remove(id);
                    }
                }
            }
            "import" => response["imported"] = json!(import(&mut next, string(&req["path"]))?),
            _ => return Err("Invalid calendar request".into()),
        }
        store(&self.path, &next).map_err(|e| e.to_string())?;
        self.data = next;
        self.cache.clear();
        Ok(response)
    }
}

pub fn run(path: PathBuf, rx: std::sync::mpsc::Receiver<Value>) {
    #[derive(serde::Serialize)]
    struct Month<'a> {
        month: &'a str,
        days: &'a Value,
        rules: &'a Value,
    }
    let mut agenda = Agenda::open(path);
    for request in rx {
        let result = match &mut agenda {
            Ok(db) if request["op"] == "month" => {
                let month = string(&request["month"]);
                let rules = db.data["rules"].clone();
                match db.days(month) {
                    Ok(days) => {
                        super::publish(
                            "calendar",
                            &Month {
                                month,
                                days,
                                rules: &rules,
                            },
                        );
                        continue;
                    }
                    Err(e) => Err(e),
                }
            }
            Ok(db) => db.handle(&request),
            Err(e) => Err(e.clone()),
        };
        super::emit("calendar", result);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn count(db: &mut Agenda, now: &str) -> usize {
        db.due(now.parse().unwrap()).unwrap()["alerts"]
            .as_array()
            .unwrap()
            .len()
    }
    fn event(db: &mut Agenda, day: &str, title: &str, reminders: Value, weekly: bool) {
        db.handle(&json!({"op":"save","entry":{"title":title,"day":day,"at":"00:10","weekly":weekly,"reminders":reminders}})).unwrap();
    }
    #[test]
    fn independent_reminders_cross_month_and_restart() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("calendar.json");
        let mut db = Agenda::open(path.clone()).unwrap();
        event(
            &mut db,
            "2027-01-01",
            "Team sync",
            json!({"fixed":{"value":"08:12","shared":false},"before":{"value":20,"shared":true}}),
            true,
        );
        event(&mut db, "2027-01-02", " TEAM   sync ", json!({}), false);
        db.handle(&json!({"op":"save","entry":{"title":"Team sync","day":"2027-01-02","note":true,"body":"private"}})).unwrap();
        assert_eq!(count(&mut db, "2026-12-31T23:50:00"), 1);
        let mut db = Agenda::open(path).unwrap();
        assert_eq!(count(&mut db, "2026-12-31T23:50:45"), 0);
        assert_eq!(count(&mut db, "2027-01-08T08:12:00"), 1);
        assert_eq!(count(&mut db, "2027-01-01T23:50:00"), 1);
        assert_eq!(count(&mut db, "2027-01-02T08:12:00"), 0);
        assert_eq!(
            db.days("2027-01").unwrap()["2027-01-02"][1]["body"],
            "private"
        );
    }
    #[test]
    fn exceptions_survive_shared_rule_resave() {
        let dir = tempfile::tempdir().unwrap();
        let mut db = Agenda::open(dir.path().join("calendar.json")).unwrap();
        event(
            &mut db,
            "2027-01-01",
            "Sync",
            json!({"fixed":{"value":"08:00","shared":true}}),
            false,
        );
        event(
            &mut db,
            "2027-01-02",
            "Sync",
            json!({"fixed":{"value":null,"shared":false},"before":{"value":5,"shared":false}}),
            false,
        );
        let entry = db.days("2027-01").unwrap()["2027-01-01"][0].clone();
        db.handle(&json!({"op":"save","entry":entry})).unwrap();
        event(&mut db, "2027-01-03", "Sync", json!({}), false);
        assert_eq!(count(&mut db, "2027-01-02T08:00:00"), 0);
        assert_eq!(count(&mut db, "2027-01-02T00:05:00"), 1);
        assert_eq!(count(&mut db, "2027-01-03T08:00:00"), 1);
    }
    #[test]
    fn invalid_inputs_do_not_modify_calendar() {
        let dir = tempfile::tempdir().unwrap();
        let mut db = Agenda::open(dir.path().join("calendar.json")).unwrap();
        for (mode, value) in [
            ("fixed", json!("24:00")),
            ("before", json!(0)),
            ("before", json!(1441)),
        ] {
            assert!(db.handle(&json!({"op":"save","entry":{"day":"2027-01-01","title":"test","at":"09:00","reminders":{mode:{"value":value}}}})).is_err());
        }
        assert!(!db.path.exists());
        event(&mut db, "2027-02-01", "Sync", json!({}), false);
        assert_eq!(count(&mut db, "2027-02-01T00:10:00"), 0);
        assert!(ical::parse("broken", None).is_err());
        assert_eq!(db.days("2027-01").unwrap(), &json!({}));
    }
    #[test]
    fn import_and_repeat() {
        let dir = tempfile::tempdir().unwrap();
        let mut db = Agenda::open(dir.path().join("calendar.json")).unwrap();
        let path = dir.path().join("sample.ics");
        fs::write(
            &path,
            "BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:lecture
SUMMARY:Design
 workshop
DTSTART:20270104T100000
DTEND:20270104T110000
RRULE:FREQ=WEEKLY;COUNT=4
EXDATE:20270111T100000
BEGIN:VALARM
ACTION:DISPLAY
TRIGGER:-PT15M
DESCRIPTION:Ignore this
END:VALARM
END:VEVENT
BEGIN:VEVENT
UID:holiday
SUMMARY:Holiday
DTSTART;VALUE=DATE:20270102
DTEND;VALUE=DATE:20270104
END:VEVENT
BEGIN:VEVENT
UID:meeting
SUMMARY:Meeting
DTSTART;TZID=Asia/Ho_Chi_Minh:20270109T120000
END:VEVENT
END:VCALENDAR\n",
        )
        .unwrap();
        for _ in 0..2 {
            db.handle(&json!({"op":"import","path":path})).unwrap();
        }
        let days = db.days("2027-01").unwrap();
        assert_eq!(days.as_object().unwrap().len(), 6);
        assert_eq!(days["2027-01-03"][0]["at"], "");
        let expected = local(
            "2027-01-09T05:00:00"
                .parse::<Stamp>()
                .unwrap()
                .and_utc()
                .timestamp(),
        )
        .unwrap();
        assert_eq!(
            days["2027-01-09"][0]["at"],
            expected.format("%H:%M").to_string()
        );
        assert!(days.get("2027-01-11").is_none());
        assert_eq!(days["2027-01-04"].as_array().unwrap().len(), 1);
        let mut entry = days["2027-01-04"][0].clone();
        assert_eq!(entry["at"], "10:00");
        assert_eq!(entry["title"], "Designworkshop");
        assert!(entry["reminders"]["before"]["value"].is_null());
        entry["reminders"]["fixed"] = json!({"value":"07:00","shared":true});
        db.handle(&json!({"op":"save","entry":entry})).unwrap();
        assert_eq!(count(&mut db, "2027-01-18T07:00:00"), 1);
        db.handle(&json!({"op":"delete","id":entry["id"]})).unwrap();
        assert!(db.days("2027-01").unwrap().get("2027-01-04").is_none());
    }
}
