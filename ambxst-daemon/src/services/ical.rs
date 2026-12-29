// Minimal Linux libical 3/4 ABI. No native pointer leaves parse().
use super::Result;
use libc::{c_char, c_int, c_void, time_t};
use std::collections::BTreeSet;
use std::ffi::{CStr, CString};

type Component = *mut c_void;
#[repr(C)]
#[derive(Clone, Copy)]
struct Time {
    year: c_int,
    month: c_int,
    day: c_int,
    hour: c_int,
    minute: c_int,
    second: c_int,
    is_date: c_int,
    is_daylight: c_int,
    zone: *const c_void,
}
#[repr(C)]
struct Span {
    start: time_t,
    end: time_t,
    busy: c_int,
}

#[link(name = "ical")]
extern "C" {
    fn icalcomponent_new_from_string(s: *const c_char) -> Component;
    fn icalcomponent_free(c: Component);
    fn icalcomponent_isa(c: Component) -> c_int;
    fn icalcomponent_string_to_kind(s: *const c_char) -> c_int;
    fn icalcomponent_get_first_component(c: Component, k: c_int) -> Component;
    fn icalcomponent_get_next_component(c: Component, k: c_int) -> Component;
    fn icalcomponent_as_ical_string(c: Component) -> *const c_char;
    fn icalcomponent_get_uid(c: Component) -> *const c_char;
    fn icalcomponent_get_summary(c: Component) -> *const c_char;
    fn icalcomponent_get_description(c: Component) -> *const c_char;
    fn icalcomponent_get_location(c: Component) -> *const c_char;
    fn icalcomponent_get_status(c: Component) -> c_int;
    fn icalproperty_status_to_string(status: c_int) -> *const c_char;
    fn icalcomponent_get_dtstart(c: Component) -> Time;
    fn icalcomponent_get_recurrenceid(c: Component) -> Time;
    fn icaltime_from_string(s: *const c_char) -> Time;
    fn icaltime_as_timet_with_zone(t: Time, zone: *const c_void) -> time_t;
    fn icalcomponent_foreach_recurrence(
        c: Component,
        start: Time,
        end: Time,
        cb: unsafe extern "C" fn(Component, *const Span, *mut c_void),
        ctx: *mut c_void,
    );
}

struct Calendar(Component);
impl Drop for Calendar {
    fn drop(&mut self) {
        unsafe { icalcomponent_free(self.0) }
    }
}
#[derive(Default)]
pub struct Event {
    pub uid: String,
    pub raw: String,
    pub title: String,
    pub body: String,
    pub all_day: bool,
    pub floating: bool,
    pub override_id: Option<i64>,
    pub spans: BTreeSet<(i64, i64)>,
}

// libical owns these strings. Copy them before making another library call.
unsafe fn text(s: *const c_char) -> String {
    if s.is_null() {
        String::new()
    } else {
        CStr::from_ptr(s).to_string_lossy().into_owned()
    }
}
unsafe extern "C" fn collect(_: Component, span: *const Span, ctx: *mut c_void) {
    let event = &mut *ctx.cast::<Event>();
    event.spans.insert(((*span).start, (*span).end));
}

pub fn parse(input: &str, bounds: Option<(&str, &str)>) -> Result<(String, Vec<Event>)> {
    let input = CString::new(input).map_err(|_| "Invalid iCalendar file.")?;
    // All children are borrowed from cal. The callback runs synchronously with
    // a unique pointer to the current stack-local Event.
    unsafe {
        let ptr = icalcomponent_new_from_string(input.as_ptr());
        if ptr.is_null() {
            return Err("Invalid iCalendar file.".into());
        }
        let cal = Calendar(ptr);
        if icalcomponent_isa(cal.0) != icalcomponent_string_to_kind(c"VCALENDAR".as_ptr()) {
            return Err("Invalid iCalendar file.".into());
        }
        let mut zones = String::new();
        let mut events = Vec::new();
        let zone_kind = icalcomponent_string_to_kind(c"VTIMEZONE".as_ptr());
        let mut zone = icalcomponent_get_first_component(cal.0, zone_kind);
        while !zone.is_null() {
            zones.push_str(&text(icalcomponent_as_ical_string(zone)));
            zone = icalcomponent_get_next_component(cal.0, zone_kind);
        }
        let kind = icalcomponent_string_to_kind(c"VEVENT".as_ptr());
        let mut ptr = icalcomponent_get_first_component(cal.0, kind);
        while !ptr.is_null() {
            let mut event = Event::default();
            let cancelled =
                text(icalproperty_status_to_string(icalcomponent_get_status(ptr))) == "CANCELLED";
            let start = icalcomponent_get_dtstart(ptr);
            event.uid = text(icalcomponent_get_uid(ptr));
            if event.uid.is_empty() || (!cancelled && start.year == 0) {
                return Err("An event is missing its UID or start date.".into());
            }
            event.raw = text(icalcomponent_as_ical_string(ptr));
            if event.raw.lines().any(|l| {
                l.starts_with("RRULE:")
                    && (l.contains("FREQ=SECONDLY") || l.contains("FREQ=MINUTELY"))
            }) {
                return Err("Recurrences shorter than one hour are not supported.".into());
            }
            if let Some((first, end)) = bounds {
                let rid = icalcomponent_get_recurrenceid(ptr);
                if rid.year != 0 {
                    event.override_id = Some(icaltime_as_timet_with_zone(rid, rid.zone))
                }
                if !cancelled {
                    event.all_day = start.is_date != 0;
                    event.floating = event.all_day || start.zone.is_null();
                    event.title = text(icalcomponent_get_summary(ptr));
                    if event.title.is_empty() {
                        event.title = "Untitled".into()
                    }
                    event.body = [
                        text(icalcomponent_get_location(ptr)),
                        text(icalcomponent_get_description(ptr)),
                    ]
                    .into_iter()
                    .filter(|s| !s.is_empty())
                    .collect::<Vec<_>>()
                    .join("\n");
                    let from = CString::new(first).map_err(|_| "Invalid start")?;
                    let to = CString::new(end).map_err(|_| "Invalid end")?;
                    icalcomponent_foreach_recurrence(
                        ptr,
                        icaltime_from_string(from.as_ptr()),
                        icaltime_from_string(to.as_ptr()),
                        collect,
                        (&mut event as *mut Event).cast(),
                    );
                }
            }
            events.push(event);
            ptr = icalcomponent_get_next_component(cal.0, kind);
        }
        if events.is_empty() {
            return Err("No events found in this calendar.".into());
        }
        Ok((zones, events))
    }
}
