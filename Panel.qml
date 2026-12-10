import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Every Text here sets textFormat: Text.PlainText. Process names and command
// lines are chosen by whoever started the process, so they are untrusted: a
// process named `<img src=…>` must be shown as those characters, never
// rendered.
Panel {
  id: root
  moduleName: "io.github.leandrooricchio.memory-watch"

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var mem: hostWidget ? hostWidget.mem : ({ total_kb: 0, avail_kb: 0, used_kb: 0, used_pct: 0, swap_total_kb: 0, swap_used_kb: 0 })
  readonly property var psi: hostWidget ? hostWidget.psi : ({ some10: -1, full10: -1 })
  readonly property var categories: hostWidget ? hostWidget.categories : []
  readonly property var alerts: hostWidget ? hostWidget.alerts : []
  readonly property var topProcs: hostWidget ? hostWidget.topProcs : []
  readonly property bool hasScan: hostWidget ? hostWidget.hasScan : false
  readonly property string statsError: hostWidget ? hostWidget.statsError : ""
  readonly property string actionMessage: hostWidget ? hostWidget.actionMessage : ""
  readonly property bool actionOk: hostWidget ? hostWidget.actionOk : true
  readonly property string pressure: hostWidget ? hostWidget.pressure : "unknown"

  readonly property int alertCount: root.alerts ? root.alerts.length : 0

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var num: hostWidget ? hostWidget.fmt.num : undefined

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color faint: Qt.darker(foreground, 1.7)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // The process the confirm dialog is asking about.
  property bool confirmOpened: false
  property int confirmPid: 0
  property string confirmStart: ""
  property string confirmName: ""
  property string confirmCmd: ""

  function open() {
    root.controller.show()
    Qt.callLater(function() { if (root.opened) keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.cancelKill()
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function refresh() {
    if (root.hostWidget) root.hostWidget.refresh()
  }

  function askKill(proc) {
    if (!proc || !proc.killable) return
    root.confirmPid = proc.pid
    root.confirmStart = String(proc.starttime)
    root.confirmName = Model.plain(proc.comm, 40)
    root.confirmCmd = Model.plain(proc.cmd, 70)
    root.confirmOpened = true
  }

  function cancelKill() {
    root.confirmOpened = false
    root.confirmPid = 0
    root.confirmStart = ""
    root.confirmName = ""
    root.confirmCmd = ""
  }

  function confirmKill() {
    var pid = root.confirmPid
    var start = root.confirmStart
    root.cancelKill()
    if (pid > 1 && root.hostWidget) root.hostWidget.killProcess(pid, start)
  }

  onConfirmOpenedChanged: {
    if (root.confirmOpened) Qt.callLater(function() { if (root.confirmOpened) confirmKeys.forceActiveFocus() })
    else Qt.callLater(function() { if (root.opened) keyCatcher.forceActiveFocus() })
  }

  function pressureText() {
    if (!root.psi || root.psi.some10 < 0) return ""
    var pct = Model.formatPercent(root.psi.some10, root.num)
    if (root.pressure === "severe") return strings.t("panel.pressureSevere", "Memory pressure: severe. Tasks stalled %1 of the last 10 s").arg(pct)
    if (root.pressure === "elevated") return strings.t("panel.pressureElevated", "Memory pressure: elevated. Tasks stalled %1 of the last 10 s").arg(pct)
    return strings.t("panel.pressureNone", "Memory pressure: none (%1)").arg(pct)
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(440))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(680))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.confirmOpened
      onCloseRequested: root.close()
      onTextKey: function(text, modifiers) {
        if (text === "r") root.refresh()
      }

      Flickable {
        id: scrollArea
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: contentColumn
          width: scrollArea.width
          spacing: Style.spacing.panelGap

          PanelHero {
            title: "Memory Watch"
            meta: (root.mem && root.mem.total_kb > 0)
              ? strings.t("panel.meta", "%1 used · %2 available").arg(Model.formatBytes(root.mem.used_kb, root.num)).arg(Model.formatBytes(root.mem.avail_kb, root.num))
              : strings.t("panel.reading", "Reading memory…")
            foreground: root.foreground
            fontFamily: root.fontFamily

            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: root.hostWidget && root.hostWidget.unhealthy ? "󰀦" : "󰘚"
                color: root.hostWidget && root.hostWidget.unhealthy ? Commons.Color.urgent : Commons.Color.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }

            trailingControl: Component {
              PanelActionButton {
                iconText: "󰑐"
                tooltipText: strings.t("panel.refresh", "Refresh now (r)")
                foreground: root.foreground
                hoverColor: Commons.Color.accent
                fontFamily: root.fontFamily
                onClicked: root.refresh()
              }
            }
          }

          // MEMORY GAUGE
          Column {
            width: parent.width
            spacing: Style.spacing.xs

            Rectangle {
              width: parent.width
              height: Style.space(8)
              radius: Style.cornerRadius
              color: Util.alpha(root.foreground, 0.12)

              Rectangle {
                width: parent.width * Model.clamp((root.mem && root.mem.used_pct ? root.mem.used_pct : 0) / 100.0, 0, 1)
                height: parent.height
                radius: parent.radius
                color: (root.mem && root.mem.used_pct > 85) ? Commons.Color.urgent : Commons.Color.accent

                Behavior on width {
                  NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic }
                }
              }
            }

            Item {
              width: parent.width
              implicitHeight: usedText.implicitHeight

              Text {
                id: usedText
                textFormat: Text.PlainText
                anchors.left: parent.left
                text: strings.t("panel.used", "Used %1 (%2)").arg(Model.formatBytes(root.mem ? root.mem.used_kb : 0, root.num)).arg(Model.formatPercent(root.mem ? root.mem.used_pct : 0, root.num))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                textFormat: Text.PlainText
                anchors.right: parent.right
                text: strings.t("panel.total", "Total %1").arg(Model.formatBytes(root.mem ? root.mem.total_kb : 0, root.num))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: root.mem && root.mem.swap_total_kb > 0
              text: strings.t("panel.swap", "Swap %1 of %2").arg(Model.formatBytes(root.mem ? root.mem.swap_used_kb : 0, root.num)).arg(Model.formatBytes(root.mem ? root.mem.swap_total_kb : 0, root.num))
              color: root.faint
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              text: root.pressureText()
              color: root.pressure === "severe" || root.pressure === "elevated" ? Commons.Color.urgent : root.faint
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: root.pressure === "severe"
              width: parent.width
              wrapMode: Text.WordWrap
            }
          }

          // STATUS LINE (action result or scan error)
          Text {
            textFormat: Text.PlainText
            visible: text !== ""
            text: root.actionMessage !== "" ? root.actionMessage
              : (root.statsError !== "" ? strings.t("panel.scanFailed", root.statsError) : "")
            color: root.actionMessage !== "" && root.actionOk ? Commons.Color.accent : Commons.Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            width: parent.width
            wrapMode: Text.WordWrap
          }

          // ALERTS
          Column {
            visible: root.alertCount > 0
            width: parent.width
            spacing: Style.spacing.sm

            PanelSeparator { foreground: root.foreground }

            PanelSectionHeader {
              text: strings.t("panel.alerts", "ALERTS (%1)").arg(I18n.formatNumber(root.alertCount, 0))
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: root.alerts

              delegate: Rectangle {
                id: alertCard
                required property var modelData
                width: parent ? parent.width : 0
                implicitHeight: alertRow.implicitHeight + Style.spacing.md
                radius: Style.cornerRadius
                color: Util.alpha(Commons.Color.urgent, 0.12)
                border.color: Commons.Color.urgent
                border.width: 1

                Item {
                  id: alertRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.spacing.rowPaddingX
                  anchors.rightMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: Math.max(alertLabels.implicitHeight, alertKill.height)

                  Text {
                    id: alertIcon
                    textFormat: Text.PlainText
                    text: "󰀦"
                    color: Commons.Color.urgent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                  }

                  Column {
                    id: alertLabels
                    anchors.left: alertIcon.right
                    anchors.leftMargin: Style.spacing.sm
                    anchors.right: alertKill.visible ? alertKill.left : parent.right
                    anchors.rightMargin: Style.spacing.sm
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.spacing.xxs

                    Text {
                      textFormat: Text.PlainText
                      text: alertCard.modelData.type === "high-cpu"
                        ? Model.fill(strings.t("panel.highCpu", "High CPU (%1): %2"), Model.cpuPercent(alertCard.modelData.cpu, root.num), alertCard.modelData.comm)
                        : Model.fill(strings.t("panel.highMemory", "High memory (%1): %2"), Model.formatBytes(alertCard.modelData.private_kb, root.num), alertCard.modelData.comm)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                      width: parent.width
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: "PID " + alertCard.modelData.pid + (alertCard.modelData.cmd ? " · " + alertCard.modelData.cmd : "")
                      color: root.faint
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                      width: parent.width
                    }
                  }

                  PanelActionButton {
                    id: alertKill
                    visible: alertCard.modelData.killable === true
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰆴"
                    tooltipText: strings.t("panel.terminatePid", "Terminate PID %1").arg(alertCard.modelData.pid)
                    foreground: Commons.Color.urgent
                    hoverColor: Commons.Color.urgent
                    fontFamily: root.fontFamily
                    onClicked: root.askKill(alertCard.modelData)
                  }
                }
              }
            }
          }

          // MEMORY BY CATEGORY
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: strings.t("panel.categories", "MEMORY BY CATEGORY")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            textFormat: Text.PlainText
            visible: !root.hasScan
            text: root.statsError !== "" ? strings.t("panel.scanFailed", root.statsError) : strings.t("panel.scanning", "Scanning processes…")
            color: root.faint
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          Column {
            width: parent.width
            spacing: Style.spacing.xs

            Repeater {
              model: root.categories

              delegate: Item {
                id: catItem
                required property var modelData
                width: parent ? parent.width : 0
                implicitHeight: catLabels.implicitHeight + Style.spacing.sm

                Text {
                  id: catIcon
                  textFormat: Text.PlainText
                  text: catItem.modelData.icon
                  color: Commons.Color.accent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                  anchors.left: parent.left
                  anchors.leftMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(24)
                }

                Column {
                  id: catLabels
                  anchors.left: catIcon.right
                  anchors.leftMargin: Style.spacing.xs
                  anchors.right: catMem.left
                  anchors.rightMargin: Style.spacing.sm
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.xxs

                  Text {
                    textFormat: Text.PlainText
                    text: strings.t("category." + catItem.modelData.key, catItem.modelData.name)
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                    elide: Text.ElideRight
                    width: parent.width
                  }

                  Text {
                    textFormat: Text.PlainText
                    text: strings.tn("panel.processes", catItem.modelData.procs, "%1 processes").arg(I18n.formatNumber(catItem.modelData.procs, 0))
                    color: root.faint
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }

                Text {
                  id: catMem
                  textFormat: Text.PlainText
                  anchors.right: parent.right
                  anchors.rightMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  text: Model.formatBytes(catItem.modelData.private_kb, root.num)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }
              }
            }
          }

          // TOP PROCESSES
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: strings.t("panel.topProcesses", "TOP PROCESSES BY MEMORY")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Column {
            width: parent.width
            spacing: Style.spacing.xs

            Repeater {
              model: root.topProcs

              delegate: CursorSurface {
                id: procSurface
                required property var modelData
                width: parent ? parent.width : 0
                implicitHeight: procRow.implicitHeight + Style.spacing.md
                radius: Style.cornerRadius
                hasCursor: procMouse.containsMouse
                foreground: root.foreground
                accent: Commons.Color.accent

                MouseArea {
                  id: procMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.NoButton
                }

                Item {
                  id: procRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.spacing.rowPaddingX
                  anchors.rightMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: Math.max(procLabels.implicitHeight, procActions.implicitHeight)

                  Column {
                    id: procLabels
                    anchors.left: parent.left
                    anchors.right: procActions.left
                    anchors.rightMargin: Style.spacing.sm
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.spacing.xxs

                    Text {
                      textFormat: Text.PlainText
                      text: procSurface.modelData.comm + "  ·  PID " + procSurface.modelData.pid
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                      width: parent.width
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: Model.cpuLabel(procSurface.modelData.cpu, root.num) + (procSurface.modelData.cmd ? " · " + procSurface.modelData.cmd : "")
                      color: root.faint
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                      width: parent.width
                    }
                  }

                  Row {
                    id: procActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.spacing.xs

                    Text {
                      textFormat: Text.PlainText
                      text: Model.formatBytes(procSurface.modelData.private_kb, root.num)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    PanelActionButton {
                      // Desktop-session processes and other users' processes
                      // get no button at all; the helper refuses them anyway.
                      opacity: procSurface.modelData.killable === true ? 1 : 0
                      enabled: procSurface.modelData.killable === true
                      iconText: "󰆴"
                      tooltipText: strings.t("panel.terminatePid", "Terminate PID %1").arg(procSurface.modelData.pid)
                      foreground: root.dim
                      hoverColor: Commons.Color.urgent
                      fontFamily: root.fontFamily
                      onClicked: root.askKill(procSurface.modelData)
                    }
                  }
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            text: strings.t("panel.footer", "Memory is private (anonymous) memory, so shared pages are not counted twice. Right-click the bar icon or press r to refresh · Esc closes")
            color: root.faint
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            width: parent.width
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }

    ConfirmDialog {
      id: killConfirm
      anchors.fill: parent
      opened: root.confirmOpened
      // Starts on Cancel: a stray Enter must never be what ends a process.
      selectedIndex: 0
      // Names the command too, so the dialog says exactly which process this
      // is when two alerts look alike.
      message: Model.fill(strings.t("confirm.message", "Terminate %1 (PID %2)?"), root.confirmName, root.confirmPid) + "\n"
        + (root.confirmCmd !== "" ? root.confirmCmd + "\n" : "")
        + strings.t("confirm.warning", "It is sent SIGTERM and may lose unsaved work.")
      cancelText: strings.t("confirm.cancel", "Cancel")
      confirmText: strings.t("confirm.terminate", "Terminate")
      foreground: root.foreground
      fontFamily: root.fontFamily
      onCanceled: root.cancelKill()
      onConfirmed: root.confirmKill()
    }

    Item {
      id: confirmKeys
      anchors.fill: parent
      visible: root.confirmOpened
      focus: root.confirmOpened
      Keys.onPressed: function(event) { if (killConfirm.handleKey(event)) event.accepted = true }
    }
  }
}
