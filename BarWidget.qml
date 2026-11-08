import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "leandro.task-health"

  readonly property string ctlPath: String(Qt.resolvedUrl("bin/task-health-ctl")).replace(/^file:\/\//, "")

  property var mem: ({ total_kb: 0, avail_kb: 0, free_kb: 0, cached_kb: 0, used_kb: 0, used_pct: 0 })
  property var zram: ({ data_kb: 0, compr_kb: 0, ratio: 1.0 })
  property var categories: []
  property var alerts: []
  property var topProcs: []
  property string statsError: ""
  property string actionMessage: ""

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property int alertCount: root.alerts ? root.alerts.length : 0

  readonly property int refreshSec: Math.max(3, Number(root.setting("refreshSec", 5)) || 5)

  readonly property var mirroredProperties: [
    "bar", "settings", "mem", "zram", "categories", "alerts", "topProcs", "statsError", "actionMessage"
  ]

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    for (var i = 0; i < root.mirroredProperties.length; i++) {
      var k = root.mirroredProperties[i]
      if (k in target && k in root) target[k] = root[k]
    }
  }

  onBarChanged: root.injectPanel()

  function refresh() {
    if (statsProc.running) return
    statsProc.command = [root.ctlPath, "stats"]
    statsProc.running = true
  }

  function killPid(pid) {
    if (actionProc.running) return
    root.actionMessage = "Terminating PID " + pid + "…"
    actionProc.command = [root.ctlPath, "kill", String(pid)]
    actionProc.running = true
  }

  function open() {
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

  Timer {
    id: statsTimer
    running: true
    repeat: true
    interval: root.opened ? 3000 : (root.refreshSec * 1000)
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: statsProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: statsProc.outText = text }
    property string outText: ""
    onExited: function(code) {
      if (code === 0 && statsProc.outText) {
        try {
          var data = JSON.parse(statsProc.outText)
          root.mem = data.mem || {}
          root.zram = data.zram || {}
          root.categories = data.categories || []
          root.alerts = data.alerts || []
          root.topProcs = data.topProcs || []
          root.statsError = ""
        } catch (e) {
          root.statsError = "Parse error"
        }
      } else {
        root.statsError = "Diagnostic failed"
      }
      statsProc.outText = ""
      root.injectPanel()
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: actionProc.errText = text }
    property string errText: ""
    onExited: function(code) {
      if (code === 0) {
        root.actionMessage = "Process terminated"
      } else {
        root.actionMessage = "Action failed"
      }
      actionProc.errText = ""
      root.injectPanel()
      root.refresh()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: (root.alertCount > 0 ? "󰀦 " : "󰘚 ") + (root.mem && root.mem.used_kb ? Model.formatBytes(root.mem.used_kb) : "RAM")
    fontSize: Style.font.bodySmall
    active: root.alertCount > 0
    dimmed: false
    tooltipText: root.alertCount > 0
      ? (root.alertCount + " process alert" + (root.alertCount === 1 ? "" : "s") + " detected! Click to view.")
      : ("Memory: " + (root.mem && root.mem.used_kb ? (Model.formatBytes(root.mem.used_kb) + " / " + Model.formatBytes(root.mem.total_kb) + " (" + root.mem.used_pct + "%)") : "Checking…"))
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refresh()
        return
      }
      root.toggle()
    }
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
}
