.pragma library

// Reads and checks what `dingen today --json` prints. Everything here comes
// from another process, so it is bounded and typed before the panel shows it:
// at most MAX_EVENTS events and MAX_TASKS tasks, strings cut at MAX_TEXT
// characters, ids that fit on a command line safely, colours only as #rrggbb.

var FORMAT_VERSION = 1
var MAX_INPUT = 2 * 1024 * 1024
var MAX_EVENTS = 100
var MAX_TASKS = 300
var MAX_PROJECTS = 50
var MAX_TEXT = 300
// Byte limits while a command's output is read, before anything is parsed:
// today --json (MAX_INPUT), the short JSON answer of add/complete/reopen,
// and the stderr kept of any of them.
var MAX_ANSWER = 64 * 1024
var MAX_STDERR = 16 * 1024

// The number of bytes this text takes as UTF-8. A lone surrogate counts as
// the three bytes of its replacement character.
function utf8Length(value) {
  var s = String(value || "")
  var n = 0
  for (var i = 0; i < s.length; i++) {
    var c = s.charCodeAt(i)
    if (c < 0x80) n += 1
    else if (c < 0x800) n += 2
    else if (c >= 0xd800 && c <= 0xdbff && i + 1 < s.length) {
      var d = s.charCodeAt(i + 1)
      if (d >= 0xdc00 && d <= 0xdfff) { n += 4; i++ } else n += 3
    } else n += 3
  }
  return n
}

// The longest start of this text that fits in max UTF-8 bytes, without
// splitting a surrogate pair.
function utf8Prefix(value, max) {
  var s = String(value || "")
  var n = 0
  for (var i = 0; i < s.length; i++) {
    var c = s.charCodeAt(i)
    var size = 3
    var width = 1
    if (c < 0x80) size = 1
    else if (c < 0x800) size = 2
    else if (c >= 0xd800 && c <= 0xdbff && i + 1 < s.length) {
      var d = s.charCodeAt(i + 1)
      if (d >= 0xdc00 && d <= 0xdfff) { size = 4; width = 2 }
    }
    if (n + size > max) return s.substring(0, i)
    n += size
    i += width - 1
  }
  return s
}

function text(value, max) {
  if (value === undefined || value === null) return ""
  var s = String(value).replace(/[\u0000-\u001f\u007f]+/g, " ").trim()
  var limit = max || MAX_TEXT
  return s.length > limit ? s.substring(0, limit - 1) + "…" : s
}

function isId(value) {
  return typeof value === "string" && /^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$/.test(value)
}

function isDay(value) {
  return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value)
}

function color(value) {
  return typeof value === "string" && /^#[0-9a-fA-F]{6}$/.test(value) ? value : ""
}

// A time as Date, or null. Accepts ISO 8601 date-times only.
function time(value) {
  if (typeof value !== "string" || value.length > 40) return null
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(value)) return null
  var d = new Date(value)
  return isNaN(d.getTime()) ? null : d
}

function count(value) {
  return typeof value === "number" && isFinite(value) ? Math.max(0, Math.min(9999, Math.floor(value))) : 0
}

function parseEvent(raw) {
  if (!raw || typeof raw !== "object") return null
  var title = text(raw.title)
  if (title === "") return null
  var allDay = raw.allDay === true
  var start = time(raw.start)
  var end = time(raw.end)
  if (!allDay && !start) allDay = true
  return {
    id: text(raw.id, 200),
    title: title,
    allDay: allDay,
    start: start,
    end: end,
    color: color(raw.color),
    calendar: text(raw.calendar, 80),
    location: text(raw.location, 120)
  }
}

function parseProject(raw) {
  if (!raw || typeof raw !== "object" || !isId(raw.id)) return null
  var title = text(raw.title)
  if (title === "") return null
  return { id: raw.id, title: title, area: text(raw.area, 80), deadline: isDay(raw.deadline) ? raw.deadline : "" }
}

function isClock(value) {
  return typeof value === "string" && /^([01]\d|2[0-3]):[0-5]\d$/.test(value)
}

function tags(value) {
  var out = []
  if (!Array.isArray(value)) return out
  for (var i = 0; i < value.length && out.length < 8; i++) {
    var t = text(value[i], 40)
    if (t !== "") out.push(t)
  }
  return out
}

function parseTask(raw) {
  if (!raw || typeof raw !== "object" || !isId(raw.id)) return null
  var title = text(raw.title)
  var checklist = null
  if (raw.checklist && typeof raw.checklist === "object" && count(raw.checklist.total) > 0)
    checklist = { done: Math.min(count(raw.checklist.done), count(raw.checklist.total)), total: count(raw.checklist.total) }
  return {
    id: raw.id,
    title: title,
    evening: raw.evening === true,
    overdue: raw.overdue === true,
    deadline: isDay(raw.deadline) ? raw.deadline : "",
    project: text(raw.project, 80),
    area: text(raw.area, 80),
    checklist: checklist,
    tags: tags(raw.tags),
    reminder: isClock(raw.reminder) ? raw.reminder : "",
    repeats: raw.repeats === true,
    done: false
  }
}

// { ok: true, date, account, offline, running, lastSynced, area, events,
//   projects, tasks } or
// { ok: false, signedOut: bool, error: string }.
function parseToday(raw) {
  var input = String(raw || "")
  if (input.length === 0) return { ok: false, signedOut: false, error: "empty output" }
  if (input.length > MAX_INPUT) return { ok: false, signedOut: false, error: "output too large" }
  var data
  try {
    data = JSON.parse(input)
  } catch (e) {
    return { ok: false, signedOut: false, error: "not JSON" }
  }
  if (!data || typeof data !== "object") return { ok: false, signedOut: false, error: "not an object" }
  if (data.error === "signed-out") return { ok: false, signedOut: true, error: "signed out" }
  if (typeof data.error === "string") return { ok: false, signedOut: false, error: text(data.error, 140) }
  if (data.version !== FORMAT_VERSION) return { ok: false, signedOut: false, error: "unknown format version" }

  var events = []
  var listedEvents = Array.isArray(data.events) ? data.events : []
  for (var i = 0; i < listedEvents.length && events.length < MAX_EVENTS; i++) {
    var ev = parseEvent(listedEvents[i])
    if (ev) events.push(ev)
  }
  // In the order Today shows them (all-day first, then by time), as given.

  var projects = []
  var listedProjects = Array.isArray(data.projects) ? data.projects : []
  for (var p = 0; p < listedProjects.length && projects.length < MAX_PROJECTS; p++) {
    var project = parseProject(listedProjects[p])
    if (project) projects.push(project)
  }

  var tasks = []
  var seen = ({})
  var listedTasks = Array.isArray(data.tasks) ? data.tasks : []
  for (var j = 0; j < listedTasks.length && tasks.length < MAX_TASKS; j++) {
    var task = parseTask(listedTasks[j])
    if (task && !seen[task.id]) {
      seen[task.id] = true
      tasks.push(task)
    }
  }

  return {
    ok: true,
    date: isDay(data.date) ? data.date : "",
    account: text(data.account, 80),
    offline: data.offline === true,
    running: data.running === true,
    lastSynced: time(data.lastSynced),
    area: text(data.area, 80),
    commands: commands(data.commands),
    events: events,
    projects: projects,
    tasks: tasks
  }
}

// The commands the app says it has, or null when it does not say (a build
// from before that field): then they are found out by trying.
function commands(value) {
  if (!Array.isArray(value)) return null
  var out = []
  for (var i = 0; i < value.length && out.length < 32; i++)
    if (typeof value[i] === "string" && /^[a-z][a-z-]{0,31}$/.test(value[i])) out.push(value[i])
  return out
}

var MAX_TITLE = 500

// A title typed into the quick-entry field, ready for `dingen add -- <title>`:
// one line, trimmed, at most MAX_TITLE characters, or "" when nothing is left.
function captureTitle(value) {
  var s = String(value || "").replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/\s+/g, " ").trim()
  return s.length > MAX_TITLE ? s.substring(0, MAX_TITLE) : s
}

function openCount(tasks) {
  var n = 0
  for (var i = 0; i < tasks.length; i++) if (!tasks[i].done) n++
  return n
}

function overdueCount(tasks) {
  var n = 0
  for (var i = 0; i < tasks.length; i++) if (!tasks[i].done && tasks[i].overdue) n++
  return n
}

function dayKey(d) {
  function pad(n) { return n < 10 ? "0" + n : String(n) }
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
}

// Keep the tasks that are checked off and still lingering where they were,
// even when the fresh list no longer has them.
function mergeLingering(fresh, previous, lingering) {
  var out = fresh.slice()
  var index = ({})
  for (var i = 0; i < out.length; i++) index[out[i].id] = i
  for (var p = 0; p < previous.length; p++) {
    var old = previous[p]
    if (!lingering[old.id]) continue
    var copy = {}
    for (var k in old) copy[k] = old[k]
    copy.done = true
    if (index[old.id] !== undefined) out[index[old.id]] = copy
    else out.splice(Math.min(p, out.length), 0, copy)
    index = ({})
    for (var r = 0; r < out.length; r++) index[out[r].id] = r
  }
  return out
}

// Splits the arguments of a command setting on whitespace. No shell is
// involved; quoting is not supported on purpose.
// The first line of `which` output when it is a plain absolute path, else "".
function absolutePath(value) {
  var line = String(value || "").split("\n")[0]
  if (line.length === 0 || line.length > 1024 || line.charAt(0) !== "/") return ""
  if (/[\u0000-\u001f\u007f]/.test(line)) return ""
  return line
}

function argv(command) {
  var parts = String(command || "").trim().split(/\s+/)
  var out = []
  for (var i = 0; i < parts.length; i++) if (parts[i] !== "") out.push(parts[i])
  return out
}
