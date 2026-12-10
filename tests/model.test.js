const assert = require("assert")
const Model = require("../Model.js")

// formatBytes takes kB.
assert.strictEqual(Model.formatBytes(0), "0 B")
assert.strictEqual(Model.formatBytes(-5), "0 B")
assert.strictEqual(Model.formatBytes(NaN), "0 B")
assert.strictEqual(Model.formatBytes(512), "512 KiB")
assert.strictEqual(Model.formatBytes(500 * 1024), "500.0 MiB")
assert.strictEqual(Model.formatBytes(2048 * 1024), "2.00 GiB")
assert.strictEqual(Model.formatBytesShort(500 * 1024), "500M")
assert.strictEqual(Model.formatBytesShort(5.24 * 1024 * 1024), "5.2G")

// The vertical bar's form never takes more than four characters.
assert.strictEqual(Model.formatBytesCompact(0), "0M")
assert.strictEqual(Model.formatBytesCompact(500 * 1024), "500M")
assert.strictEqual(Model.formatBytesCompact(1010 * 1024), "1.0G")
assert.strictEqual(Model.formatBytesCompact(5.24 * 1024 * 1024), "5.2G")
assert.strictEqual(Model.formatBytesCompact(9.97 * 1024 * 1024), "10G")
assert.strictEqual(Model.formatBytesCompact(12.3 * 1024 * 1024), "12G")
assert.strictEqual(Model.formatBytesCompact(127.6 * 1024 * 1024), "128G")
for (let mb = 1; mb < 900 * 1024; mb += 37) assert.ok(Model.formatBytesCompact(mb * 1024).length <= 4, String(mb))

assert.strictEqual(Model.formatPercent(42.56), "42.6%")
assert.strictEqual(Model.clamp(150, 0, 100), 100)
assert.strictEqual(Model.clamp(-1, 0, 100), 0)

// meminfo: used = MemTotal - MemAvailable, like free(1).
const meminfo = [
  "MemTotal:       16000000 kB",
  "MemFree:         1000000 kB",
  "MemAvailable:    6000000 kB",
  "Buffers:          100000 kB",
  "Cached:          4000000 kB",
  "SwapTotal:       8000000 kB",
  "SwapFree:        7000000 kB",
  "Hugepagesize:       2048 kB",
  ""
].join("\n")
const mem = Model.parseMeminfo(meminfo)
assert.strictEqual(mem.total_kb, 16000000)
assert.strictEqual(mem.avail_kb, 6000000)
assert.strictEqual(mem.used_kb, 10000000)
assert.strictEqual(mem.used_pct, 62.5)
assert.strictEqual(mem.swap_total_kb, 8000000)
assert.strictEqual(mem.swap_used_kb, 1000000)
// Empty or unreadable file never throws and never divides by zero.
assert.deepStrictEqual(Model.parseMeminfo(""), { total_kb: 0, avail_kb: 0, used_kb: 0, used_pct: 0, swap_total_kb: 0, swap_used_kb: 0 })
assert.strictEqual(Model.parseMeminfo(undefined).used_pct, 0)

// PSI
const psi = Model.parsePsi("some avg10=12.50 avg60=3.00 avg300=1.00 total=123\nfull avg10=4.25 avg60=1.00 avg300=0.00 total=45\n")
assert.strictEqual(psi.some10, 12.5)
assert.strictEqual(psi.full10, 4.25)
assert.deepStrictEqual(Model.parsePsi(""), { some10: -1, full10: -1 })
assert.strictEqual(Model.pressureLevel(-1), "unknown")
assert.strictEqual(Model.pressureLevel(0.3), "ok")
assert.strictEqual(Model.pressureLevel(5), "elevated")
assert.strictEqual(Model.pressureLevel(35), "severe")

// plain(): markup-shaped process names must not survive as markup.
const evil = Model.plain('<img src="https://example.invalid/tracker">')
assert.ok(evil.indexOf("<") === -1 && evil.indexOf(">") === -1, evil)
assert.strictEqual(Model.plain("a&amp;b"), "a＆amp;b")
assert.strictEqual(Model.plain("line\nbreak sep\u0007bell"), "line break sep bell")
assert.strictEqual(Model.plain(null), "")
assert.strictEqual(Model.plain("x".repeat(500), 40).length, 40)

assert.strictEqual(Model.cpuLabel(-1), "CPU …")
assert.strictEqual(Model.cpuLabel(12.34), "CPU 12.3%")
assert.strictEqual(Model.cpuLabel(250), "CPU 250%")

// Numbers go through the language's formatter when one is given.
const comma = function(v, d) { return v.toFixed(d).replace(".", ",") }
assert.strictEqual(Model.formatBytes(2048 * 1024, comma), "2,00 GiB")
assert.strictEqual(Model.formatBytesShort(5.24 * 1024 * 1024, comma), "5,2G")
assert.strictEqual(Model.formatBytesCompact(5.24 * 1024 * 1024, comma), "5,2G")
assert.strictEqual(Model.formatPercent(42.56, comma), "42,6%")
assert.strictEqual(Model.cpuLabel(12.34, comma), "CPU 12,3%")
assert.strictEqual(Model.cpuPercent(-1), "…")
assert.strictEqual(Model.cpuPercent(250), "250%")

// fill() substitutes once: a process named "%2" stays "%2".
assert.strictEqual(Model.fill("Terminate %1 (PID %2)?", "%2", 42), "Terminate %2 (PID 42)?")
assert.strictEqual(Model.fill("%2 before %1", "a", "b"), "b before a")
assert.strictEqual(Model.fill("missing %3", "a"), "missing %3")

// Every key in en.json is in pt-BR.json, with the same placeholders.
const fs = require("fs")
const path = require("path")
const en = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "i18n", "en.json"), "utf8"))
const pt = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "i18n", "pt-BR.json"), "utf8"))
const holes = function(v) { return JSON.stringify(v).match(/%[1-9]/g) || [] }
for (const key of Object.keys(en)) {
  assert.ok(key in pt, "pt-BR is missing " + key)
  assert.deepStrictEqual(holes(pt[key]).sort(), holes(en[key]).sort(), "placeholders differ for " + key)
}

console.log("All memory-watch Model.js tests passed")
