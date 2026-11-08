// Model.js - Helper and formatting utilities for Task Health

function formatBytes(kb) {
  if (typeof kb !== "number" || isNaN(kb) || kb <= 0) return "0 B"
  var bytes = kb * 1024
  if (bytes < 1024 * 1024) return (bytes / 1024).toFixed(0) + " KiB"
  if (bytes < 1024 * 1024 * 1024) return (bytes / (1024 * 1024)).toFixed(1) + " MiB"
  return (bytes / (1024 * 1024 * 1024)).toFixed(2) + " GiB"
}

function formatPercent(pct) {
  if (typeof pct !== "number" || isNaN(pct)) return "0%"
  return pct.toFixed(1) + "%"
}

function clamp(val, min, max) {
  return Math.max(min, Math.min(max, val))
}

if (typeof module !== "undefined") {
  module.exports = {
    formatBytes: formatBytes,
    formatPercent: formatPercent,
    clamp: clamp
  }
}
