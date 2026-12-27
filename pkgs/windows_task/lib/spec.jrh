// Turns the params of a `task` step into the wanted state that the
// PowerShell in scheduler.ws applies and compares: the property names and
// numbers are those of Task Scheduler's scripting objects.
use value
use regex
use common

// ---------------------------------------------------------------------
// Fields of a trigger or an action. `where` names the entry in an error.
// ---------------------------------------------------------------------

fn text(m: Value, key: string, where: string) -> Result[string, string] {
    if !common::has(m, key) { return Ok("") }
    let Some(v) = m.get(key) else { return Ok("") }
    let Some(s) = v.as_string() else { return Err(where + ": '" + key + "' must be a string") }
    common::single_line(key, s)?
    Ok(s)
}

fn whole(m: Value, key: string, where: string, fallback: int, low: int, high: int) -> Result[int, string] {
    if !common::has(m, key) { return Ok(fallback) }
    let Some(v) = m.get(key) else { return Ok(fallback) }
    let n = v.as_int().unwrap_or(low - 1)
    if n < low || n > high { return Err(where + ": '" + key + "' must be a whole number from " + str(low) + " to " + str(high)) }
    Ok(n)
}

// Seconds of a param of type duration, which arrives as nanoseconds.
fn seconds(params: Value, key: string) -> Result[int, string] {
    if !common::has(params, key) { return Ok(0) }
    let Some(v) = params.get(key) else { return Ok(0) }
    let n = v.as_int().unwrap_or(-1)
    if n < 0 || n % 1000000000 != 0 { return Err("'" + key + "' must be in whole seconds and not negative") }
    Ok(n / 1000000000)
}

// Seconds of a duration in a map. WCL gives a unit a meaning only in a param
// of type duration, so here it is a string with the same units.
fn span(m: Value, key: string, where: string) -> Result[int, string] {
    let s = text(m, key, where)?
    if s == "" { return Ok(0) }
    let hint = where + ": '" + key + "' must be a duration such as \"90s\", \"15min\", \"8h\" or \"1d\", got '" + s + "'"
    let Some(parts) = regex::captures("^([0-9]{{1,7}})(s|min|h|d)$", s) else { return Err(hint) }
    let n = parts.get(1).unwrap_or("").parse_int().unwrap_or(0)
    let unit = parts.get(2).unwrap_or("")
    if unit == "min" { return Ok(n * 60) }
    if unit == "h" { return Ok(n * 3600) }
    if unit == "d" { return Ok(n * 86400) }
    Ok(n)
}

// The XML spelling Task Scheduler stores: 90000 seconds are P1DT1H.
fn iso(secs: int) -> string {
    if secs == 0 { return "PT0S" }
    let out = "P"
    if secs / 86400 > 0 { out = out + str(secs / 86400) + "D" }
    let rest = secs % 86400
    if rest == 0 { return out }
    out = out + "T"
    if rest / 3600 > 0 { out = out + str(rest / 3600) + "H" }
    if rest % 3600 / 60 > 0 { out = out + str(rest % 3600 / 60) + "M" }
    if rest % 60 > 0 { out = out + str(rest % 60) + "S" }
    out
}

fn only_keys(m: Value, where: string, known: List[string]) -> Result[unit, string] {
    for k in m.keys() {
        if !known.contains(k) { return Err(where + ": unknown key '" + k + "' (expected " + known.join(", ") + ")") }
    }
    Ok(())
}

fn date_time(s: string) -> bool {
    regex::is_match("^[0-9]{{4}}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]Z?$", s)
}

// A date and time with its seconds, or '' when it is not one.
fn with_seconds(s: string) -> string {
    if date_time(s) { return s }
    let full = if s.ends_with("Z") { s.slice(0, s.len() - 1) + ":00Z" } else { s + ":00" }
    if date_time(full) { full } else { "" }
}

fn moment(m: Value, key: string, where: string) -> Result[string, string] {
    let s = text(m, key, where)?
    if s == "" { return Ok(s) }
    let full = with_seconds(s)
    if full == "" { return Err(where + ": '" + key + "' must be a date and time such as 2030-01-31T03:00, got '" + s + "'") }
    Ok(full)
}

// When a scheduled trigger starts. A time alone gets a fixed date in the
// past, so that every run asks for the same trigger.
fn start(m: Value, where: string, time_only: bool) -> Result[string, string] {
    let s = text(m, "at", where)?
    if s == "" { return Err(where + ": 'at' is required") }
    let full = with_seconds("2000-01-01T" + s)
    if time_only && full != "" { return Ok(full) }
    moment(m, "at", where)
}

// ---------------------------------------------------------------------
// Bit masks of days, weeks and months
// ---------------------------------------------------------------------

struct Mask { bits: int, last: bool }

fn bit(n: int) -> int {
    let out = 1
    for i in 0..n { out = out * 2 }
    out
}

// A list of numbers from 1 to `high`, and "last" where `last` allows it.
fn number_mask(m: Value, key: string, where: string, high: int, last: bool) -> Result[Mask, string] {
    let hint = where + ": '" + key + "' must be a list of numbers from 1 to " + str(high) + (if last { " or \"last\"" } else { "" })
    let out = Mask { bits: 0, last: false }
    let Some(v) = m.get(key) else { return Ok(out) }
    let Some(items) = v.as_list() else { return Err(hint) }
    if items.is_empty() { return Err(hint) }
    let seen: List[int] = []
    for item in items {
        if last && item.as_string() == Some("last") {
            out.last = true
        } else {
            let n = item.as_int().unwrap_or(0)
            if n < 1 || n > high { return Err(hint) }
            if !seen.contains(n) {
                seen.push(n)
                out.bits = out.bits + bit(n - 1)
            }
        }
    }
    Ok(out)
}

fn weekday_mask(m: Value, where: string) -> Result[int, string] {
    let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    let hint = where + ": 'weekdays' must be a list of " + days.join(", ")
    let Some(v) = m.get("weekdays") else { return Err(where + ": 'weekdays' is required") }
    let Some(items) = v.as_list() else { return Err(hint) }
    let names: List[string] = []
    for item in items {
        let name = item.as_string().unwrap_or("").to_lower()
        if !days.contains(name) { return Err(hint) }
        names.push(name)
    }
    if names.is_empty() { return Err(hint) }
    let bits = 0
    for i in 0..7 { if names.contains(days.get(i).unwrap_or("")) { bits = bits + bit(i) } }
    Ok(bits)
}

// ---------------------------------------------------------------------
// Triggers
// ---------------------------------------------------------------------

fn xml_text(s: string) -> string {
    s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")
}

fn trigger(m: Value, where: string) -> Result[Value, string] {
    let kind = text(m, "type", where)?
    let common_keys = ["type", "enabled", "until", "repeat_every", "repeat_for"]
    let props: Map[string, Value] = #{}
    let number = 0
    let user = ""
    let own: List[string] = []
    let scheduled = true
    if kind == "once" {
        number = 1
        own = ["at"]
        props["StartBoundary"] = Value::String(start(m, where, false)?)
    } else if kind == "daily" {
        number = 2
        own = ["at", "every_days"]
        props["StartBoundary"] = Value::String(start(m, where, true)?)
        props["DaysInterval"] = Value::Int(whole(m, "every_days", where, 1, 1, 365)?)
    } else if kind == "weekly" {
        number = 3
        own = ["at", "weekdays", "every_weeks"]
        props["StartBoundary"] = Value::String(start(m, where, true)?)
        props["DaysOfWeek"] = Value::Int(weekday_mask(m, where)?)
        props["WeeksInterval"] = Value::Int(whole(m, "every_weeks", where, 1, 1, 52)?)
    } else if kind == "monthly" {
        own = ["at", "days", "weekdays", "weeks", "months"]
        props["StartBoundary"] = Value::String(start(m, where, true)?)
        let months = number_mask(m, "months", where, 12, false)?
        props["MonthsOfYear"] = Value::Int(if months.bits == 0 { 4095 } else { months.bits })
        if common::has(m, "days") {
            if common::has(m, "weekdays") || common::has(m, "weeks") { return Err(where + ": give 'days', or 'weekdays' and 'weeks', not both") }
            number = 4
            let days = number_mask(m, "days", where, 31, true)?
            props["DaysOfMonth"] = Value::Int(days.bits)
            props["RunOnLastDayOfMonth"] = Value::Bool(days.last)
        } else {
            if !common::has(m, "weekdays") || !common::has(m, "weeks") { return Err(where + ": a monthly trigger needs 'days', or 'weekdays' and 'weeks'") }
            number = 5
            let weeks = number_mask(m, "weeks", where, 4, true)?
            props["DaysOfWeek"] = Value::Int(weekday_mask(m, where)?)
            props["WeeksOfMonth"] = Value::Int(weeks.bits)
            props["RunOnLastWeekOfMonth"] = Value::Bool(weeks.last)
        }
    } else if kind == "startup" {
        number = 8
        scheduled = false
    } else if kind == "logon" {
        number = 9
        scheduled = false
        own = ["user"]
        user = text(m, "user", where)?
    } else if kind == "event" {
        number = 0
        scheduled = false
        own = ["log", "query"]
        let log = text(m, "log", where)?
        if log == "" { return Err(where + ": 'log' is required, for example \"System\"") }
        let query = text(m, "query", where)?
        props["Subscription"] = Value::String("<QueryList><Query Id=\"0\" Path=\"" + xml_text(log) + "\"><Select Path=\"" + xml_text(log) + "\">" +
            xml_text(if query == "" { "*" } else { query }) + "</Select></Query></QueryList>")
    } else {
        return Err(where + ": 'type' must be once, daily, weekly, monthly, startup, logon or event, got '" + kind + "'")
    }
    let delay_key = if scheduled { "random_delay" } else { "delay" }
    let known = common_keys
    known.push(delay_key)
    for k in own { known.push(k) }
    only_keys(m, where + " (" + kind + ")", known)?

    let delay = span(m, delay_key, where)?
    if delay > 0 { props[if scheduled { "RandomDelay" } else { "Delay" }] = Value::String(iso(delay)) }
    let until = moment(m, "until", where)?
    if until != "" { props["EndBoundary"] = Value::String(until) }
    if common::has(m, "enabled") {
        let Some(v) = m.get("enabled") else { return Err(where) }
        if v.as_bool().is_none() { return Err(where + ": 'enabled' must be true or false") }
        props["Enabled"] = v
    }
    let every = span(m, "repeat_every", where)?
    let length = span(m, "repeat_for", where)?
    if every == 0 && length > 0 { return Err(where + ": 'repeat_for' needs 'repeat_every'") }
    if every > 0 && every < 60 { return Err(where + ": 'repeat_every' must be at least 1min") }
    if length > 0 && length < every { return Err(where + ": 'repeat_for' must not be shorter than 'repeat_every'") }
    Ok(Value::Map(#{
        "type": Value::Int(number),
        "user": Value::String(user),
        "props": Value::Map(props),
        "repeat_every": Value::String(if every > 0 { iso(every) } else { "" }),
        "repeat_for": Value::String(if length > 0 { iso(length) } else { "" })
    }))
}

// An entry list as a JSON list, or null when the step does not give it.
fn triggers(params: Value) -> Result[Value, string] {
    if !common::has(params, "triggers") { return Ok(Value::Null) }
    let out: List[Value] = []
    if let Some(v) = params.get("triggers") {
        for item in v.as_list().unwrap_or([]) {
            let where = "triggers entry " + str(out.len() + 1)
            if item.as_map().is_none() { return Err(where + " must be a map, for example {{ type: \"daily\", at: \"03:00\" }}") }
            out.push(trigger(item, where)?)
        }
    }
    Ok(Value::List(out))
}

// ---------------------------------------------------------------------
// Actions
// ---------------------------------------------------------------------

fn actions(params: Value) -> Result[Value, string] {
    if !common::has(params, "actions") { return Ok(Value::Null) }
    let out: List[Value] = []
    if let Some(v) = params.get("actions") {
        for item in v.as_list().unwrap_or([]) {
            let where = "actions entry " + str(out.len() + 1)
            if item.as_map().is_none() { return Err(where + " must be a map, for example {{ path: \"C:\\\\app\\\\job.exe\", arguments: \"-q\" }}") }
            only_keys(item, where, ["path", "arguments", "working_directory"])?
            let path = text(item, "path", where)?
            if path.trim() == "" { return Err(where + ": 'path' is required") }
            if path.contains("\"") { return Err(where + ": 'path' must be the program alone, without quotes. Put arguments in 'arguments'") }
            let dir = text(item, "working_directory", where)?
            if dir.contains("\"") { return Err(where + ": 'working_directory' must not contain quotes") }
            out.push(Value::Map(#{
                "path": Value::String(path),
                "arguments": Value::String(text(item, "arguments", where)?),
                "working_directory": Value::String(dir)
            }))
        }
    }
    // Windows does not take a task without an action, and at most 32.
    if out.is_empty() || out.len() > 32 { return Err("'actions' must have 1 to 32 entries") }
    Ok(Value::List(out))
}

// ---------------------------------------------------------------------
// Settings: [param, property, group]. A param that the step leaves out is
// not in the map, so the task keeps what it has.
// ---------------------------------------------------------------------

fn settings(params: Value) -> Result[Value, string] {
    let out: Map[string, Value] = #{}
    for row in [
        ["enabled", "Enabled"], ["hidden", "Hidden"],
        ["start_when_available", "StartWhenAvailable"],
        ["allow_demand_start", "AllowDemandStart"],
        ["run_only_if_network_available", "RunOnlyIfNetworkAvailable"],
        ["run_only_if_idle", "RunOnlyIfIdle"],
        ["stop_on_batteries", "StopIfGoingOnBatteries"],
        ["wake_to_run", "WakeToRun"]
    ] {
        let key = row.get(0).unwrap_or("")
        if common::has(params, key) { out[row.get(1).unwrap_or("")] = Value::Bool(common::get_bool(params, key)) }
    }
    if common::has(params, "start_on_batteries") {
        out["DisallowStartIfOnBatteries"] = Value::Bool(!common::get_bool(params, "start_on_batteries"))
    }
    if common::has(params, "priority") { out["Priority"] = Value::Int(whole(params, "priority", "task", 7, 0, 10)?) }
    if common::has(params, "time_limit") { out["ExecutionTimeLimit"] = Value::String(iso(seconds(params, "time_limit")?)) }

    let multiple = common::param_str(params, "multiple_instances", "unmanaged")
    if multiple == "parallel" { out["MultipleInstances"] = Value::Int(0) }
    else if multiple == "queue" { out["MultipleInstances"] = Value::Int(1) }
    else if multiple == "ignore_new" { out["MultipleInstances"] = Value::Int(2) }
    else if multiple == "stop_existing" { out["MultipleInstances"] = Value::Int(3) }
    else if multiple != "unmanaged" { return Err("invalid 'multiple_instances' value '" + multiple + "'") }

    // Task Scheduler takes the two only together.
    let interval = seconds(params, "restart_interval")?
    if common::has(params, "restart_count") {
        let count = whole(params, "restart_count", "task", 0, 0, 999)?
        if count > 0 && interval == 0 { return Err("'restart_count' needs 'restart_interval'") }
        if count == 0 && interval > 0 { return Err("'restart_interval' needs a 'restart_count' of at least 1") }
        if count > 0 && (interval < 60 || interval > 31 * 86400) { return Err("'restart_interval' must be from 1min to 31 days") }
        out["RestartCount"] = Value::Int(count)
        out["RestartInterval"] = Value::String(if count > 0 { iso(interval) } else { "" })
    } else if interval > 0 {
        return Err("'restart_interval' needs 'restart_count'")
    }
    Ok(Value::Map(out))
}

fn idle_settings(params: Value) -> Value {
    let out: Map[string, Value] = #{}
    if common::has(params, "stop_on_idle_end") { out["StopOnIdleEnd"] = Value::Bool(common::get_bool(params, "stop_on_idle_end")) }
    if common::has(params, "restart_on_idle") { out["RestartOnIdle"] = Value::Bool(common::get_bool(params, "restart_on_idle")) }
    Value::Map(out)
}
