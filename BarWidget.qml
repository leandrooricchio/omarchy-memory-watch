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

  property var healthData: ({
    mem: { total_kb: 0, avail_kb: 0, free_kb: 0, cached_kb: 0, used_kb: 0, used_pct: 0 },
    zram: { data_kb: 0, compr_kb: 0, ratio: 1.0 },
    categories: [],
    alerts: [],
    topProcs: []
  })
  property string statsError: ""
  property string actionMessage: ""

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property int alertCount: (root.healthData && root.healthData.alerts) ? root.healthData.alerts.length : 0

  readonly property int refreshSec: Math.max(3, Number(root.setting("refreshSec", 5)) || 5)

  readonly property var mirroredProperties: ["bar", "settings", "healthData", "statsError", "actionMessage", "opened"]

  function injectPanel() {
    if (!panelLoader.item) return
    var target = panelLoader.item
    for (var i = 0; i < root.mirroredProperties.length; i++) {
      var k = root.mirroredProperties[i]
      if (k in target && k in root) target[k] = root[k]
    }
    target.hostWidget = root
    target.anchorItem = root
  }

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
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function toggle() {
    root.injectPanel()
    if (panelLoader.item) panelLoader.item.toggle()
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
          root.healthData = JSON.parse(statsProc.outText)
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

  IpcHandler {
    target: "leandro.task-health"
    function refresh(): void { root.refresh() }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function kill(pid: int): void { root.killPid(pid) }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: (root.alertCount > 0 ? "󰀦 " : "󰘚 ") + (root.healthData && root.healthData.mem ? Model.formatBytes(root.healthData.mem.used_kb) : "RAM")
    fontSize: Style.font.bodySmall
    active: root.alertCount > 0
    dimmed: false
    tooltipText: root.alertCount > 0
      ? (root.alertCount + " process alert" + (root.alertCount === 1 ? "" : "s") + " detected! Click to view.")
      : ("Memory: " + (root.healthData && root.healthData.mem ? (Model.formatBytes(root.healthData.mem.used_kb) + " / " + Model.formatBytes(root.healthData.mem.total_kb) + " (" + root.healthData.mem.used_pct + "%)") : "Checking…"))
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
