// node tests/model.test.mjs: checks Model.js (the parser of `dingen today --json`).
import { readFileSync } from "node:fs"
import { execFileSync } from "node:child_process"
import assert from "node:assert/strict"
import vm from "node:vm"

const here = new URL(".", import.meta.url).pathname
const source = readFileSync(here + "../Model.js", "utf8").replace(/^\.pragma library\s*/, "")
const M = {}
vm.runInNewContext(source + "\nObject.assign(out, { captureTitle, MAX_TITLE, utf8Length, utf8Prefix, parseToday, openCount, overdueCount, mergeLingering, argv, absolutePath, isId, text, dayKey })", { out: M })
// Values from the vm realm compare by content.
const plain = (v) => JSON.parse(JSON.stringify(v))

const fixture = execFileSync(here + "fake-dingen", ["today", "--json"], { encoding: "utf8" })
const today = M.parseToday(fixture)
assert.equal(today.ok, true)
assert.equal(today.tasks.length, 6)
assert.equal(today.events.length, 3)
assert.equal(today.events[0].allDay, true, "all-day events first")
assert.equal(M.openCount(today.tasks), 6)
assert.equal(M.overdueCount(today.tasks), 1)
assert.deepEqual(plain(today.tasks.filter(t => t.evening).map(t => t.id)), ["t5", "t6"])
assert.equal(today.projects.length, 1)
assert.equal(today.tasks[1].reminder, "14:00")
assert.equal(today.tasks[4].repeats, true)
assert.equal(today.tasks[0].checklist, null)
assert.equal(today.events[2].location, "De Kas")
assert.ok(today.lastSynced && !isNaN(today.lastSynced.getTime()))
// Local times without a zone read as this machine's local time.
assert.equal(today.events[1].start.getHours(), 9)
assert.equal(today.events[1].start.getMinutes(), 30)
assert.equal(M.parseToday(JSON.stringify({ version: 1, tasks: [{ id: "a", title: "a", reminder: "25:00", tags: ["x", 3, ""] }] })).tasks[0].reminder, "")
assert.deepEqual(plain(M.parseToday(JSON.stringify({ version: 1, tasks: [{ id: "a", title: "a", tags: ["x", 3, ""] }] })).tasks[0].tags), ["x", "3"])
assert.equal(M.parseToday('{"version":1,"error":"replica"}').error, "replica")

// Markup-shaped titles stay text; the widget shows them with PlainText.
assert.match(today.tasks[3].title, /<img src=/)

// Signed out, errors, junk.
assert.equal(M.parseToday('{"error":"signed-out"}').signedOut, true)
assert.equal(M.parseToday("").ok, false)
assert.equal(M.parseToday("nope").ok, false)
assert.equal(M.parseToday('{"version":2,"tasks":[]}').ok, false)

// Ids go on a command line: only plain ones pass.
const odd = M.parseToday(JSON.stringify({ version: 1, events: [], tasks: [
  { id: "--help", title: "a" }, { id: "x; rm -rf ~", title: "b" }, { id: "ok_1-A", title: "c" }, { id: "ok_1-A", title: "dup" }
] }))
assert.deepEqual(plain(odd.tasks.map(t => t.id)), ["ok_1-A"])

// Bounds: long strings are cut, control characters go.
const long = M.parseToday(JSON.stringify({ version: 1, events: [{ title: "x".repeat(5000) }], tasks: [{ id: "a", title: "a\u0000b\nc" }] }))
assert.equal(long.events[0].title.length, 300)
assert.equal(long.tasks[0].title, "a b c")
assert.equal(long.events[0].allDay, true, "an event without a start counts as all day")
const many = M.parseToday(JSON.stringify({ version: 1, events: [], tasks: Array.from({ length: 1000 }, (_, i) => ({ id: "t" + i, title: "t" })) }))
assert.equal(many.tasks.length, 300)
assert.equal(M.parseToday(JSON.stringify({ version: 1, events: [{ title: "e", color: "red; x" }] })).events[0].color, "")

// A checked-off task keeps its place while it lingers.
const prev = [{ id: "a", done: false }, { id: "b", done: true }, { id: "c", done: false }]
const merged = M.mergeLingering([{ id: "a", done: false }, { id: "c", done: false }], prev, { b: 1 })
assert.deepEqual(plain(merged.map(t => t.id + (t.done ? "+" : ""))), ["a", "b+", "c"])

assert.deepEqual(plain(M.argv("  env DINGEN_FAKE=offline  /x/dingen ")), ["env", "DINGEN_FAKE=offline", "/x/dingen"])
assert.equal(M.absolutePath("/home/u/.local/bin/dingen\n"), "/home/u/.local/bin/dingen")
assert.equal(M.absolutePath("/usr/bin/env\n/other\n"), "/usr/bin/env")
assert.equal(M.absolutePath("dingen\n"), "")
assert.equal(M.absolutePath(""), "")
assert.equal(M.absolutePath("/bad\tpath\n"), "")
// Quick entry: one trimmed line, bounded; a leading dash stays (after `--`).
assert.equal(M.captureTitle("  Buy\nmilk\t now  "), "Buy milk now")
assert.equal(M.captureTitle("   "), "")
assert.equal(M.captureTitle("--help"), "--help")
assert.equal(M.captureTitle("x".repeat(2000)).length, M.MAX_TITLE)
// The commands the app lists, or null when it does not list them.
assert.deepEqual(plain(today.commands), ["today", "complete", "reopen", "open", "add", "add-stdin"])
assert.equal(M.parseToday(JSON.stringify({ version: 1, tasks: [] })).commands, null)
assert.deepEqual(plain(M.parseToday(JSON.stringify({ version: 1, commands: ["today", "add", "Bad Name", 3] })).commands), ["today", "add"])

// Byte counts for the output limits: UTF-8 widths, pairs, lone surrogates.
assert.equal(M.utf8Length(""), 0)
assert.equal(M.utf8Length("abc"), 3)
assert.equal(M.utf8Length("é"), 2)
assert.equal(M.utf8Length("€"), 3)
assert.equal(M.utf8Length("😀"), 4)
assert.equal(M.utf8Length("\ud800x"), 4)
assert.equal(M.utf8Length("x".repeat(10) + "é😀"), Buffer.byteLength("x".repeat(10) + "é😀"))
assert.equal(M.utf8Prefix("abc", 2), "ab")
assert.equal(M.utf8Prefix("aé", 2), "a")
assert.equal(M.utf8Prefix("a😀b", 4), "a")
assert.equal(M.utf8Prefix("a😀b", 5), "a😀")
assert.equal(M.utf8Prefix("abc", 10), "abc")

console.log("model tests: ok")
