import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Memory Watch bar widget.
//
// Cost is the whole point of this file. The bar label is fed by reading
// /proc/meminfo and /proc/pressure/memory directly (no process is spawned).
// The process scan, which is the only thing that runs the helper, happens
// every few seconds while the panel is open and on a slow, configurable
// cadence while it is closed. The bar exists once per monitor, so the first
// instance does the reading and scanning and hands the results to its
// siblings; extra monitors cost nothing extra.
BarWidget {
  id: root
  moduleName: "io.github.leandrooricchio.memory-watch"

  // The plugin's own catalogs (i18n/<language>.json), following Setup >
  // Language live. `fmt.num` gives Model.js the language's number format.
  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var fmt: ({
    num: function(value, decimals) { return I18n.formatNumber(value, decimals) }
  })

  readonly property string ctlPath: String(Qt.resolvedUrl("bin/memory-watch-ctl")).replace(/^file:\/\//, "")

  property var mem: ({ total_kb: 0, avail_kb: 0, used_kb: 0, used_pct: 0, swap_total_kb: 0, swap_used_kb: 0 })
  property var psi: ({ some10: -1, full10: -1 })
  property var categories: []
  property var alerts: []
  property var topProcs: []
  property int processCount: 0
  property bool cpuReady: false
  property bool hasScan: false
  property string statsError: ""
  property string actionMessage: ""
  property bool actionOk: true
  property bool panelWanted: false
  property real lastScanAt: 0
  property bool started: false

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property int alertCount: root.alerts ? root.alerts.length : 0
  readonly property string pressure: Model.pressureLevel(root.psi ? root.psi.some10 : -1)
  readonly property bool unhealthy: root.alertCount > 0 || root.pressure === "severe" || root.pressure === "elevated"

  readonly property int refreshSec: Model.clamp(Number(root.setting("refreshSec", 5)) || 5, 2, 60)
  // 0 turns the background scan off: the helper then runs only while the
  // panel is open.
  readonly property int scanIntervalSec: {
    var v = Number(root.setting("scanIntervalSec", 30))
    if (isNaN(v)) v = 30
    return v <= 0 ? 0 : Model.clamp(v, 10, 600)
  }
  readonly property int cpuAlertPct: Model.clamp(Number(root.setting("cpuAlertPct", 80)) || 80, 10, 1600)
  readonly property int ramAlertMb: Model.clamp(Number(root.setting("ramAlertMb", 2048)) || 2048, 256, 1048576)

  // --- sibling coordination (one bar per monitor) ---------------------------

  function siblings() {
    return root.bar && typeof root.bar.moduleWidgets === "function"
      ? root.bar.moduleWidgets(root.moduleName) : []
  }

  function leaderWidget() {
    var items = root.siblings()
    for (var i = 0; i < items.length; i++) {
      if (items[i] && typeof items[i].scan === "function") return items[i]
    }
    return root
  }

  // Until the bar has registered this instance there is no telling which
  // monitor leads, so nobody does; the startup timer gives it a moment.
  function isLeader() {
    if (!root.bar || !root.started) return false
    return root.leaderWidget() === root
  }

  function anyOpen() {
    var items = root.siblings()
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].opened === true) return true
    }
    return root.opened
  }

  function forEachSibling(fn) {
    var items = root.siblings()
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i] !== root) fn(items[i])
    }
  }

  // --- data in --------------------------------------------------------------

  function receiveMem(mem, psi) {
    root.mem = mem
    root.psi = psi
  }

  function receiveScan(data, error) {
    if (error) {
      root.statsError = error
      return
    }
    root.categories = data.categories || []
    root.alerts = data.alerts || []
    root.topProcs = data.topProcs || []
    root.processCount = data.processCount || 0
    root.cpuReady = data.cpuReady === true
    root.hasScan = true
    root.statsError = ""
  }

  function readMem() {
    var mem = Model.parseMeminfo(memFile.text())
    if (mem.total_kb <= 0) return
    root.receiveMem(mem, root.psi)
    root.forEachSibling(function(w) { if (typeof w.receiveMem === "function") w.receiveMem(mem, root.psi) })
  }

  function readPsi() {
    var psi = Model.parsePsi(psiFile.text())
    root.receiveMem(root.mem, psi)
    root.forEachSibling(function(w) { if (typeof w.receiveMem === "function") w.receiveMem(root.mem, psi) })
  }

  function finishScan(text) {
    stallTimer.stop()
    var data = null
    var error = ""
    try {
      data = JSON.parse(text)
      if (!data || !Array.isArray(data.categories)) throw new Error("shape")
    } catch (e) {
      // Keep showing the last good scan; only say that this one failed.
      error = "Process scan failed"
      data = null
    }
    root.receiveScan(data, error)
    root.forEachSibling(function(w) { if (typeof w.receiveScan === "function") w.receiveScan(data, error) })
  }

  // --- actions --------------------------------------------------------------

  // Runs on the leader only. `force` skips the debounce, for an explicit
  // refresh or right after a kill.
  function scan(force) {
    if (statsProc.running) return
    var now = Date.now()
    if (!force && now - root.lastScanAt < 1500) return
    root.lastScanAt = now
    statsProc.command = [
      root.ctlPath, "stats",
      "--cpu-alert", String(root.cpuAlertPct),
      "--ram-alert-mb", String(root.ramAlertMb)
    ]
    statsProc.running = true
    stallTimer.restart()
  }

  function reloadReaders() {
    psiFile.reload()
    memFile.reload()
  }

  function refresh() {
    var leader = root.leaderWidget()
    if (typeof leader.reloadReaders === "function") leader.reloadReaders()
    leader.scan(true)
  }

  function killProcess(pid, starttime) {
    if (actionProc.running) return
    root.actionOk = true
    root.actionMessage = strings.t("kill.working", "Terminating PID %1…").arg(pid)
    actionProc.command = [root.ctlPath, "kill", String(pid), String(starttime)]
    actionProc.running = true
  }

  // The helper answers with a code; the sentence is ours, in the user's
  // language. Its English `message` is the fallback for a code we do not know.
  function killText(result) {
    if (!result || typeof result.code !== "string") return strings.t("kill.failed", "Could not terminate the process")
    var name = Model.plain(result.name, 40)
    var pid = String(result.pid || "")
    var fallback = result.message ? String(result.message) : strings.t("kill.failed", "Could not terminate the process")
    switch (result.code) {
    case "sent": return Model.fill(strings.t("kill.sent", "Sent SIGTERM to %1 (%2)"), name, pid)
    case "session": return Model.fill(strings.t("kill.session", "%1 is part of the desktop session; not terminating it"), name)
    case "reused": return strings.t("kill.reused", "PID %1 now belongs to a different process; nothing was sent").arg(pid)
    case "gone": return strings.t("kill.gone", "Process already exited")
    case "other-user": return strings.t("kill.other-user", "That process belongs to another user")
    case "kernel": return strings.t("kill.kernel", "Refusing to terminate a kernel thread")
    case "refused": return strings.t("kill.refused", "Refusing to terminate that process")
    case "denied": return strings.t("kill.denied", "Permission denied")
    }
    return fallback
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
  }

  onBarChanged: root.injectPanel()
  onSettingsChanged: root.injectPanel()

  function open() {
    root.panelWanted = true
    root.injectPanel()
    if (panelLoader.item) panelLoader.item.open()
    root.refresh()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  // --- readers --------------------------------------------------------------

  // /proc files report size 0 and change on every read, so they are reloaded
  // on a timer rather than watched. FileView reads off the UI thread.
  FileView {
    id: memFile
    path: "/proc/meminfo"
    printErrors: false
    onLoaded: root.readMem()
  }

  FileView {
    id: psiFile
    path: "/proc/pressure/memory"
    printErrors: false
    onLoaded: root.readPsi()
  }

  Timer {
    id: memTimer
    running: true
    repeat: true
    interval: root.refreshSec * 1000
    onTriggered: {
      if (root.isLeader()) root.reloadReaders()
    }
  }

  // First reading and scan, once the bar has had a moment to register every
  // monitor's instance, so exactly one of them leads.
  Timer {
    id: startupTimer
    interval: 2000
    running: true
    onTriggered: {
      root.started = true
      if (!root.isLeader()) return
      root.reloadReaders()
      root.scan(true)
    }
  }

  Timer {
    id: scanTimer
    repeat: true
    running: root.started && (root.opened || root.scanIntervalSec > 0)
    interval: root.opened ? 3000 : Math.max(10, root.scanIntervalSec) * 1000
    onTriggered: {
      // Closed, only the leader keeps the slow cadence; an open panel on any
      // monitor asks the leader for the fast one.
      if (root.opened) root.leaderWidget().scan(false)
      else if (root.isLeader()) root.scan(false)
    }
  }

  // A scan that never returns would block every later one, since a running
  // Process cannot be started again. Give up on it so the next tick gets
  // through.
  Timer {
    id: stallTimer
    interval: 10000
    onTriggered: {
      statsProc.running = false
      root.finishScan("")
    }
  }

  Timer {
    id: messageTimer
    interval: 5000
    onTriggered: root.actionMessage = ""
  }

  Process {
    id: statsProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.finishScan(text)
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var result = null
        try { result = JSON.parse(text) } catch (e) { result = null }
        root.actionOk = !!(result && result.ok)
        root.actionMessage = Model.plain(root.killText(result), 120)
        messageTimer.restart()
        root.leaderWidget().scan(true)
      }
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // A bar on the left or right edge is only a few characters wide, so there
    // the figure goes under the icon, in its compact form.
    text: {
      var icon = root.unhealthy ? "󰀦" : "󰘚"
      var known = root.mem && root.mem.total_kb > 0
      if (root.vertical) return icon + "\n" + (known ? Model.formatBytesCompact(root.mem.used_kb, root.fmt.num) : "RAM")
      return icon + " " + (known ? Model.formatBytesShort(root.mem.used_kb, root.fmt.num) : "RAM")
    }
    fontSize: Style.font.bodySmall
    active: root.unhealthy
    dimmed: false
    tooltipText: {
      var lines = []
      if (root.mem && root.mem.total_kb > 0) {
        lines.push(strings.t("bar.memory", "Memory %1 / %2 (%3)")
          .arg(Model.formatBytes(root.mem.used_kb, root.fmt.num))
          .arg(Model.formatBytes(root.mem.total_kb, root.fmt.num))
          .arg(Model.formatPercent(root.mem.used_pct, root.fmt.num)))
      } else {
        lines.push(strings.t("bar.checking", "Memory: checking…"))
      }
      if (root.pressure === "severe" || root.pressure === "elevated") {
        lines.push(strings.t("bar.pressure", "Memory pressure: stalled %1 of the last 10 s")
          .arg(Model.formatPercent(root.psi.some10, root.fmt.num)))
      }
      if (root.alertCount > 0) {
        lines.push(strings.tn("bar.alerts", root.alertCount, "%1 process alerts")
          .arg(I18n.formatNumber(root.alertCount, 0)))
      }
      return lines.join("\n")
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refresh()
        return
      }
      root.toggle()
    }
  }

  // The panel is built the first time it is opened, not at shell startup,
  // and then kept so reopening it is instant.
  Loader {
    id: panelLoader
    active: root.panelWanted
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: root.injectPanel()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
}
