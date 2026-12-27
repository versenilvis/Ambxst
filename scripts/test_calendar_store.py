import tempfile
import unittest
from datetime import datetime
from pathlib import Path

from calendar_store import Agenda


class CalendarTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "agenda.json"
        self.agenda = Agenda(self.path)

    def load(self, body):
        path = self.path.with_suffix(".ics")
        path.write_text("BEGIN:VCALENDAR\nVERSION:2.0\n" + body + "\nEND:VCALENDAR\n")
        return self.agenda.handle({"op": "import", "path": str(path)})

    def entry(self, day, **values):
        return dict(day=day, title="Team sync", at="00:10", **values)

    def test_alarms(self):
        self.agenda.save(self.entry("2027-01-01", weekly=True, reminders={
            "fixed": {"value": "08:12", "shared": False},
            "before": {"value": 20, "shared": True}}))
        self.agenda.save(dict(day="2027-01-02", title="  TEAM   sync ", at="11:00"))
        self.agenda.save(dict(day="2027-01-02", title="Team sync", note=True, body="private note"))
        self.agenda.save(dict(day="2027-01-02", title="Team sync 2", at="11:00"))
        self.assertEqual(len(self.agenda.due(datetime(2026, 12, 31, 23, 50))), 1)
        self.assertEqual(Agenda(self.path).due(datetime(2026, 12, 31, 23, 50, 45)), [])
        self.assertEqual(len(self.agenda.due(datetime(2027, 1, 8, 8, 12))), 1)
        self.assertEqual(len(self.agenda.due(datetime(2027, 1, 2, 10, 40))), 1)
        self.assertEqual(self.agenda.due(datetime(2027, 1, 2, 8, 12)), [])
        self.assertEqual(self.agenda.month("2027-01")["2027-01-02"][-1]["body"], "private note")

    def test_shared_rule_preserves_exception_on_resave(self):
        self.agenda.save(self.entry("2027-01-01", reminders={
            "fixed": {"value": "08:00", "shared": True}}))
        self.agenda.save(self.entry("2027-01-02", reminders={
            "fixed": {"value": None, "shared": False},
            "before": {"value": 5, "shared": False}}))
        first = self.agenda.month("2027-01")["2027-01-01"][0]
        self.agenda.save(dict(first, body="Updated notes"))
        self.assertFalse(self.agenda.due(datetime(2027, 1, 2, 8)))
        self.assertEqual(len(self.agenda.due(datetime(2027, 1, 2, 0, 5))), 1)
        self.agenda.save(self.entry("2027-01-03"))
        self.assertEqual(len(self.agenda.due(datetime(2027, 1, 3, 8))), 1)

    def test_invalid_reminders(self):
        for mode, value in (("fixed", "24:00"), ("before", 0), ("before", 1441)):
            with self.assertRaises(ValueError):
                self.agenda.save(self.entry("2027-01-01", reminders={
                    mode: {"value": value, "shared": False}}))
            self.assertFalse(self.path.exists())

    def test_import(self):
        event = """BEGIN:VEVENT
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
END:VEVENT"""
        self.load(event)
        self.load(event)
        days = self.agenda.month("2027-01")
        self.assertEqual(len(days), 3)
        self.assertNotIn("2027-01-11", days)
        self.assertEqual(len(days["2027-01-04"]), 1)
        entry = days["2027-01-04"][0]
        self.assertEqual(entry["title"], "Designworkshop")
        self.assertEqual(entry["at"], "10:00")
        self.assertFalse(any(v["value"] for v in entry["reminders"].values()))
        entry["reminders"]["fixed"] = {"value": "07:00", "shared": True}
        self.agenda.save(entry)
        self.assertEqual(len(self.agenda.due(datetime(2027, 1, 18, 7))), 1)
        self.agenda.handle({"op":"delete", "id":entry["id"]})
        self.assertNotIn("2027-01-04", self.agenda.month("2027-01"))

    def test_dates(self):
        self.load("""BEGIN:VEVENT
UID:holiday
SUMMARY:Holiday
DTSTART;VALUE=DATE:20270102
DTEND;VALUE=DATE:20270104
END:VEVENT
BEGIN:VEVENT
UID:meeting
SUMMARY:Meeting
DTSTART;TZID=Asia/Ho_Chi_Minh:20270109T120000
END:VEVENT""")
        days = self.agenda.month("2027-01")
        self.assertEqual(set(days), {"2027-01-02", "2027-01-03", "2027-01-09"})
        self.assertEqual(days["2027-01-09"][0]["at"], datetime.fromisoformat("2027-01-09T05:00:00+00:00").astimezone().strftime("%H:%M"))

    def test_off(self):
        self.agenda.save(self.entry("2027-02-01"))
        self.assertFalse(self.agenda.due(datetime(2027, 2, 1, 0, 10)))
        with self.assertRaises(ValueError):
            self.load("broken")
        self.assertEqual(len(Agenda(self.path).month("2027-02")), 1)


if __name__ == "__main__":
    unittest.main()
