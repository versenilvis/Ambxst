"""Local agenda worker. One JSON request per line from CalendarService."""
import json
import os
import re
import sys
import tempfile
import uuid
from datetime import date, datetime, time, timedelta, timezone
from pathlib import Path

DAY = timedelta(days=1)
MODES = ("fixed", "before")


def title_key(title):
    return " ".join(title.lower().split())


def clock(value):
    if not re.fullmatch(r"(?:[01]\d|2[0-3]):[0-5]\d", value):
        raise ValueError("Use a 24-hour time, for example 09:30.")
    return time.fromisoformat(value)


def ical():
    try:
        import gi
        for version in ("4.0", "3.0"):
            try:
                gi.require_version("ICalGLib", version)
                break
            except ValueError:
                continue
        from gi.repository import ICalGLib
        return ICalGLib
    except ImportError as exc:
        raise ValueError("ICS import requires PyGObject and libical-glib.") from exc


def components(calendar, kind):
    item = calendar.get_first_component(kind)
    while item:
        yield item
        item = calendar.get_next_component(kind)


def parse_ics(path):
    lib = ical()
    if path.suffix.lower() != ".ics" or not path.is_file() or path.stat().st_size > 10_000_000:
        raise ValueError("Choose an .ics file up to 10 MB.")
    calendar = lib.Component.new_from_string(path.read_text(encoding="utf-8-sig"))
    if not calendar or calendar.isa() != lib.ComponentKind.VCALENDAR_COMPONENT:
        raise ValueError("Invalid iCalendar file.")
    zones = "".join(z.as_ical_string() for z in components(calendar, lib.ComponentKind.VTIMEZONE_COMPONENT))
    series = {}
    for event in components(calendar, lib.ComponentKind.VEVENT_COMPONENT):
        uid = event.get_uid()
        cancelled = event.get_status() == lib.PropertyStatus.CANCELLED
        start = event.get_dtstart()
        if not uid or (not cancelled and (not start or start.is_null_time())):
            raise ValueError("An event is missing its UID or start date.")
        raw = event.as_ical_string()
        if re.search(r"RRULE:.*FREQ=(SECONDLY|MINUTELY)", raw):
            raise ValueError("Recurrences shorter than one hour are not supported.")
        series.setdefault(uid, []).append(raw)
    if not series:
        raise ValueError("No events found in this calendar.")
    return zones, {uid: "".join(events) for uid, events in series.items()}


def imported(uid, raw, zones, first, end):
    lib = ical()
    cal = lib.Component.new_from_string("BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + zones + raw
                                        + "END:VCALENDAR\r\n")
    events = list(components(cal, lib.ComponentKind.VEVENT_COMPONENT))
    overrides = set()
    for event in events:
        rid = event.get_recurrenceid()
        if rid and not rid.is_null_time():
            overrides.add(rid.as_timet_with_zone(rid.get_timezone()) if rid.get_timezone() else rid.as_timet())

    def bound(day):
        return lib.Time.new_from_string(day.strftime("%Y%m%dT000000Z"))

    for event in events:
        if event.get_status() == lib.PropertyStatus.CANCELLED:
            continue
        start = event.get_dtstart()
        floating = not start.get_timezone() or start.is_date()
        rid = event.get_recurrenceid()
        master = not rid or rid.is_null_time()
        spans = []
        event.foreach_recurrence(bound(first - DAY), bound(end + DAY),
                                 lambda _, span, *args: spans.append((span.get_start(), span.get_end())), None)
        for stamp, stop in sorted(set(spans)):
            if master and stamp in overrides:
                continue
            zone = timezone.utc if floating else None
            dt = datetime.fromtimestamp(stamp, zone)
            until = datetime.fromtimestamp(max(stamp, stop - 1), zone).date()
            day = max(first, dt.date())
            while day < end and day <= until:
                yield dict(id=f"ics:{uid}:{stamp}", day=day.isoformat(), title=event.get_summary() or "Untitled",
                           body="\n".join(filter(None, [event.get_location(), event.get_description()])),
                           at="" if start.is_date() else dt.strftime("%H:%M"), imported=True,
                           startDay=dt.date().isoformat(), endDay=until.isoformat())
                day += DAY


class Agenda:
    def __init__(self, path):
        self.path = path
        self.data = json.loads(path.read_text()) if path.exists() else {
            "entries": {}, "imports": {}, "rules": {}, "overrides": {}, "sent": {}}
        self.cache = {}

    def commit(self):
        self.path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile("w", dir=self.path.parent, delete=False) as tmp:
            json.dump(self.data, tmp, ensure_ascii=False)
        os.replace(tmp.name, self.path)
        self.cache.clear()

    def reminders(self, entry):
        if entry.get("note"):
            return {}
        rules = self.data["rules"].get(title_key(entry["title"]), {})
        local = self.data["overrides"].get(entry["id"], {})
        return {mode: {"value": local.get(mode, rules.get(mode)), "shared": mode not in local and mode in rules}
                for mode in MODES}

    def save(self, entry):
        day = date.fromisoformat(entry["day"])
        title = entry["title"].strip()
        if not title:
            raise ValueError("Enter a title.")
        note = entry.get("note", False)
        at = "" if note else entry.get("at", "")
        if not note and (at or not entry.get("imported")):
            clock(at)
        key = entry.get("id") or uuid.uuid4().hex
        if not entry.get("imported"):
            self.data["entries"][key] = dict(id=key, day=day.isoformat(), title=title, at=at,
                body=entry.get("body", ""), note=note, weekly=not note and entry.get("weekly", False))
        if not note:
            name = title_key(title)
            rules = self.data["rules"].setdefault(name, {})
            local = self.data["overrides"].setdefault(key, {})
            for mode, config in entry.get("reminders", {}).items():
                if mode not in MODES:
                    continue
                value = config["value"]
                if value is not None:
                    if mode == "fixed":
                        clock(value)
                    elif not isinstance(value, int) or not 1 <= value <= 1440:
                        raise ValueError("Choose 1 to 1440 minutes before the event.")
                if config["shared"]:
                    local.pop(mode, None)
                    # Editing notes must not reset exceptions on other dates.
                    if rules.get(mode) != value:
                        for override in self.data["overrides"].values():
                            if override.get("name") == name:
                                override.pop(mode, None)
                    if value is None:
                        rules.pop(mode, None)
                    else:
                        rules[mode] = value
                elif value is not None or mode in rules:
                    local[mode] = value
                else:
                    local.pop(mode, None)
            if not rules:
                self.data["rules"].pop(name)
            if any(mode in local for mode in MODES):
                local["name"] = name
            else:
                self.data["overrides"].pop(key)
        self.commit()

    def month(self, month):
        if month in self.cache:
            return self.cache[month]
        first = date.fromisoformat(month + "-01")
        end = (first + timedelta(days=32)).replace(day=1)
        days = {}

        def add(item):
            if self.data["overrides"].get(item["id"], {}).get("hidden"):
                return
            item["reminders"] = self.reminders(item)
            days.setdefault(item["day"], []).append(item)

        for entry in self.data["entries"].values():
            day = date.fromisoformat(entry["day"])
            if entry["weekly"] and day < first:
                day = first + timedelta(days=(day - first).days % 7)
            while first <= day < end:
                add(dict(entry, day=day.isoformat(), origin=entry["day"]))
                if not entry["weekly"]:
                    break
                day += 7 * DAY
        for uid, series in self.data["imports"].items():
            zones = self.data["zones"][series["zone"]]
            for occurrence in imported(uid, series["events"], zones, first, end):
                add(occurrence)
        for items in days.values():
            items.sort(key=lambda item: (item.get("note", False), item["at"], item["title"]))
        self.cache[month] = days
        return days

    def due(self, now):
        sent = self.data["sent"]
        alerts = []
        # A lead reminder may fall on the previous day, even across a month boundary.
        for offset in (-1, 0, 1):
            day = now.date() + offset * DAY
            key = day.isoformat()
            for item in self.month(key[:7]).get(key, []):
                if item.get("note") or item.get("startDay", key) != key:
                    continue
                for mode, config in item["reminders"].items():
                    value = config["value"]
                    if value is None:
                        continue
                    if mode == "fixed":
                        when = datetime.combine(day, clock(value))
                    else:
                        when = datetime.combine(day, clock(item["at"] or "00:00")) - timedelta(minutes=value)
                    token = f'{item["id"]}:{key}:{mode}:{when.isoformat()}'
                    if token not in sent and 0 <= (now - when).total_seconds() < 60:
                        sent[token] = now.isoformat()
                        alerts.append(dict(title=item["title"], day=key, at=item["at"], mode=mode, value=value))
        if alerts:
            self.data["sent"] = {k: v for k, v in sent.items() if v >= (now - 2 * DAY).isoformat()}
            self.commit()
        return alerts

    def handle(self, request):
        op = request["op"]
        if op == "month":
            return {"month": request["month"], "days": self.month(request["month"]), "rules": self.data["rules"]}
        if op == "tick":
            return {"alerts": self.due(datetime.now())}
        if op == "save":
            self.save(request["entry"])
        elif op == "delete":
            key = request["id"]
            if key.startswith("ics:"):
                self.data["overrides"][key] = {"hidden": True}
            else:
                self.data["entries"].pop(key, None)
                self.data["overrides"].pop(key, None)
            self.commit()
        elif op == "import":
            zones, imported_series = parse_ics(Path(request["path"]))
            # Keep a single copy of the timezone definitions per imported calendar.
            zone = uuid.uuid4().hex
            self.data.setdefault("zones", {})[zone] = zones
            for uid, events in imported_series.items():
                self.data["imports"][uid] = {"events": events, "zone": zone}
            used = {item["zone"] for item in self.data["imports"].values()}
            self.data["zones"] = {k: v for k, v in self.data["zones"].items() if k in used}
            self.commit()
            return {"changed": True, "imported": len(imported_series)}
        return {"changed": True}


if __name__ == "__main__":
    path = Path(sys.argv[1])
    agenda = Agenda(path)
    for line in sys.stdin:
        try:
            response = agenda.handle(json.loads(line))
        except Exception as exc:
            agenda = Agenda(path)
            response = {"error": str(exc) or "Cannot update calendar."}
        print(json.dumps(response, ensure_ascii=False), flush=True)
