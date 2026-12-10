// Model.js - pure helpers for Memory Watch. No QML imports, so the tests can
// load it in node.
//
// Every formatter takes an optional `num(value, decimals)`; the widgets pass
// Commons.I18n.formatNumber so numbers follow the chosen language's decimal
// separator and digits. Without it, numbers come out as toFixed() would.

function fixed(value, decimals, num) {
  return typeof num === "function" ? num(value, decimals) : value.toFixed(decimals)
}

// kB in, human units out (binary, as the kernel reports them).
function formatBytes(kb, num) {
  if (typeof kb !== "number" || isNaN(kb) || kb <= 0) return "0 B"
  if (kb < 1024) return fixed(kb, 0, num) + " KiB"
  if (kb < 1024 * 1024) return fixed(kb / 1024, 1, num) + " MiB"
  return fixed(kb / (1024 * 1024), 2, num) + " GiB"
}

// Short form for the bar, where every character is width.
function formatBytesShort(kb, num) {
  if (typeof kb !== "number" || isNaN(kb) || kb <= 0) return "0M"
  if (kb < 1024 * 1024) return fixed(Math.round(kb / 1024), 0, num) + "M"
  return fixed(kb / (1024 * 1024), 1, num) + "G"
}

// At most four characters, for a vertical bar: "512M", "9.4G", "12G", "128G".
function formatBytesCompact(kb, num) {
  if (typeof kb !== "number" || isNaN(kb) || kb <= 0) return "0M"
  var mb = Math.round(kb / 1024)
  if (mb < 1000) return fixed(mb, 0, num) + "M"
  var gb = kb / (1024 * 1024)
  return fixed(gb, gb < 9.95 ? 1 : 0, num) + "G"
}

function formatPercent(pct, num) {
  if (typeof pct !== "number" || isNaN(pct)) return "0%"
  return fixed(pct, 1, num) + "%"
}

// Fills %1, %2… in one pass, so a value that itself contains "%1" (a process
// can be named anything) is never substituted again, as chained .arg() would.
function fill(template) {
  var args = arguments
  return String(template).replace(/%([1-9])/g, function(match, n) {
    var i = Number(n)
    return i < args.length ? String(args[i]) : match
  })
}

function clamp(val, min, max) {
  return Math.max(min, Math.min(max, val))
}

// /proc/meminfo text -> numbers in kB. "Used" is what the kernel says cannot
// be reclaimed without swapping (MemTotal - MemAvailable), the same figure
// free(1) and btop show.
function parseMeminfo(text) {
  var m = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var match = /^([A-Za-z0-9_()]+):\s+(\d+)/.exec(lines[i])
    if (match) m[match[1]] = Number(match[2])
  }
  var total = m.MemTotal || 0
  var avail = m.MemAvailable !== undefined ? m.MemAvailable : (m.MemFree || 0)
  var used = Math.max(0, total - avail)
  var swapTotal = m.SwapTotal || 0
  var swapUsed = Math.max(0, swapTotal - (m.SwapFree || 0))
  return {
    total_kb: total,
    avail_kb: avail,
    used_kb: used,
    used_pct: total > 0 ? Math.round(used / total * 1000) / 10 : 0,
    swap_total_kb: swapTotal,
    swap_used_kb: swapUsed
  }
}

// /proc/pressure/memory text -> share of the last 10 s in which some task
// was stalled waiting for memory. Missing PSI (an old kernel, or PSI turned
// off) reads as -1 so the UI can hide the line instead of claiming 0.
function parsePsi(text) {
  var out = { some10: -1, full10: -1 }
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var match = /^(some|full)\s.*\bavg10=([\d.]+)/.exec(lines[i])
    if (!match) continue
    if (match[1] === "some") out.some10 = Number(match[2])
    else out.full10 = Number(match[2])
  }
  return out
}

// How the kernel's stall figure reads to a person. Thresholds follow the
// usual reading of memory PSI: a few percent is a machine starting to swap,
// tens of percent is one that feels frozen.
function pressureLevel(some10) {
  if (typeof some10 !== "number" || some10 < 0) return "unknown"
  if (some10 >= 20) return "severe"
  if (some10 >= 5) return "elevated"
  return "ok"
}

// Neutralize text before it reaches a component whose Text format the plugin
// cannot set (tooltips, dialogs): no markup-shaped tags, no control
// characters, bounded length. The plugin's own Text items also set
// textFormat: Text.PlainText; this is the second line.
function plain(text, limit) {
  var src = String(text === undefined || text === null ? "" : text)
  // A character loop rather than a regex class: QML's JS engine rejects
  // line-separator escapes inside a regex literal.
  var out = ""
  for (var i = 0; i < src.length; i++) {
    var c = src.charCodeAt(i)
    var ch = src.charAt(i)
    if (c < 0x20 || (c >= 0x7f && c < 0xa0) || c === 0x2028 || c === 0x2029) out += " "
    else if (ch === "<") out += "‹"
    else if (ch === ">") out += "›"
    else if (ch === "&") out += "＆"
    else out += ch
  }
  var s = out.replace(/\s+/g, " ").trim()
  var max = typeof limit === "number" && limit > 0 ? limit : 120
  if (s.length > max) s = s.slice(0, max - 1) + "…"
  return s
}

// "CPU 12.3%", or "CPU …" before a second scan gives it a figure.
function cpuLabel(cpu, num) {
  if (typeof cpu !== "number" || cpu < 0) return "CPU …"
  return "CPU " + cpuPercent(cpu, num)
}

function cpuPercent(cpu, num) {
  if (typeof cpu !== "number" || cpu < 0) return "…"
  return fixed(cpu, cpu >= 100 ? 0 : 1, num) + "%"
}

if (typeof module !== "undefined") {
  module.exports = {
    formatBytes: formatBytes,
    formatBytesShort: formatBytesShort,
    formatBytesCompact: formatBytesCompact,
    formatPercent: formatPercent,
    clamp: clamp,
    fill: fill,
    parseMeminfo: parseMeminfo,
    parsePsi: parsePsi,
    pressureLevel: pressureLevel,
    plain: plain,
    cpuLabel: cpuLabel,
    cpuPercent: cpuPercent
  }
}
