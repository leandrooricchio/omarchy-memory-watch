import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "leandro.task-health"

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property var mem: ({ total_kb: 0, avail_kb: 0, free_kb: 0, cached_kb: 0, used_kb: 0, used_pct: 0 })
  property var zram: ({ data_kb: 0, compr_kb: 0, ratio: 1.0 })
  property var categories: []
  property var alerts: []
  property var topProcs: []
  property string statsError: ""
  property string actionMessage: ""

  readonly property int alertCount: root.alerts ? root.alerts.length : 0

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property color faint: Qt.darker(foreground, 1.7)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  function open() {
    root.controller.show()
    Qt.callLater(function() { if (root.opened) keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function refresh() {
    if (root.hostWidget) root.hostWidget.refresh()
  }

  function killPid(pid) {
    if (root.hostWidget) root.hostWidget.killPid(pid)
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(680))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()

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

          // HERO HEADER
          PanelHero {
            title: "Task Health"
            meta: (root.mem && root.mem.total_kb > 0)
              ? (Model.formatBytes(root.mem.used_kb) + " Used · " + Model.formatBytes(root.mem.avail_kb) + " Free")
              : "Diagnostics"
            foreground: root.foreground
            fontFamily: root.fontFamily

            iconComponent: Component {
              Text {
                text: root.alertCount > 0 ? "󰀦" : "󰘚"
                color: root.alertCount > 0 ? Color.urgent : Color.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }

            trailingControl: Component {
              PanelActionButton {
                iconText: "󰑐"
                tooltipText: "Refresh now"
                foreground: root.foreground
                hoverColor: Color.accent
                fontFamily: root.fontFamily
                onClicked: root.refresh()
              }
            }
          }

          // MEMORY GAUGE BAR
          Column {
            width: parent.width
            spacing: Style.spacing.xs

            Rectangle {
              width: parent.width
              height: Style.space(8)
              radius: Style.cornerRadius
              color: Util.alpha(root.foreground, 0.12)

              Rectangle {
                width: parent.width * (root.mem && root.mem.used_pct ? (root.mem.used_pct / 100.0) : 0)
                height: parent.height
                radius: parent.radius
                color: (root.mem && root.mem.used_pct > 85) ? Color.urgent : Color.accent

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
                anchors.left: parent.left
                text: "Used: " + (root.mem ? (Model.formatBytes(root.mem.used_kb) + " (" + root.mem.used_pct + "%)") : "0 B")
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                anchors.right: parent.right
                text: "Available: " + (root.mem ? Model.formatBytes(root.mem.avail_kb) : "0 B")
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Text {
              visible: root.zram && root.zram.data_kb > 0
              text: "zRAM Swap: " + Model.formatBytes(root.zram.data_kb) + " compressed to " + Model.formatBytes(root.zram.compr_kb) + " (~" + root.zram.ratio + "x ratio)"
              color: root.faint
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          // ACTION MESSAGE BANNER
          Text {
            visible: root.actionMessage !== ""
            text: root.actionMessage
            color: Color.accent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          // ACTIVE ANOMALY ALERTS
          Column {
            visible: root.alertCount > 0
            width: parent.width
            spacing: Style.spacing.sm

            PanelSeparator { foreground: root.foreground }

            PanelSectionHeader {
              text: "ACTIVE ALERTS (" + root.alertCount + ")"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: root.alerts

              delegate: Rectangle {
                id: alertCard
                required property var modelData
                width: parent.width
                implicitHeight: alertRow.implicitHeight + Style.spacing.md
                radius: Style.cornerRadius
                color: Util.alpha(Color.urgent, 0.12)
                border.color: Color.urgent
                border.width: 1

                Row {
                  id: alertRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.spacing.rowPaddingX
                  anchors.rightMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.sm

                  Text {
                    text: "󰀦"
                    color: Color.urgent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    anchors.verticalCenter: parent.verticalCenter
                  }

                  Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: alertRow.width - Style.space(90)
                    spacing: Style.spacing.xxs

                    Text {
                      text: alertCard.modelData.title
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                      width: parent.width
                    }

                    Text {
                      text: alertCard.modelData.detail
                      color: root.faint
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                      width: parent.width
                    }
                  }

                  PanelActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "󰆴"
                    tooltipText: "Kill PID " + alertCard.modelData.pid
                    foreground: Color.urgent
                    hoverColor: Color.urgent
                    fontFamily: root.fontFamily
                    onClicked: root.killPid(alertCard.modelData.pid)
                  }
                }
              }
            }
          }

          // CATEGORIZED MEMORY
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: "CATEGORIZED MEMORY"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Column {
            width: parent.width
            spacing: Style.spacing.xs

            Repeater {
              model: root.categories

              delegate: CursorSurface {
                id: catSurface
                required property var modelData
                width: parent ? parent.width : 0
                implicitHeight: catRow.implicitHeight + Style.spacing.md
                radius: Style.cornerRadius
                hasCursor: catMouse.containsMouse
                foreground: root.foreground
                accent: Color.accent

                MouseArea {
                  id: catMouse
                  anchors.fill: parent
                  hoverEnabled: true
                }

                Item {
                  id: catRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.spacing.rowPaddingX
                  anchors.rightMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: catLabels.implicitHeight

                  Text {
                    id: catIcon
                    text: catSurface.modelData.icon
                    color: Color.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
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
                      text: catSurface.modelData.name
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                      width: parent.width
                    }

                    Text {
                      text: catSurface.modelData.procs + " processes"
                      color: root.faint
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                  }

                  Text {
                    id: catMem
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: Model.formatBytes(catSurface.modelData.rss_kb)
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }
                }
              }
            }
          }

          // TOP 5 PROCESSES
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: "TOP 5 PROCESSES (RSS)"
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
                accent: Color.accent

                MouseArea {
                  id: procMouse
                  anchors.fill: parent
                  hoverEnabled: true
                }

                Item {
                  id: procRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.spacing.rowPaddingX
                  anchors.rightMargin: Style.spacing.rowPaddingX
                  anchors.verticalCenter: parent.verticalCenter
                  implicitHeight: procLabels.implicitHeight

                  Column {
                    id: procLabels
                    anchors.left: parent.left
                    anchors.right: procActions.left
                    anchors.rightMargin: Style.spacing.sm
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.spacing.xxs

                    Text {
                      text: procSurface.modelData.comm + " (PID " + procSurface.modelData.pid + ")"
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                      width: parent.width
                    }

                    Text {
                      text: "CPU " + procSurface.modelData.cpu + "% · " + procSurface.modelData.cmd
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
                      text: Model.formatBytes(procSurface.modelData.rss_kb)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      anchors.verticalCenter: parent.verticalCenter
                    }

                    PanelActionButton {
                      iconText: "󰆴"
                      tooltipText: "Kill PID " + procSurface.modelData.pid
                      foreground: root.dim
                      hoverColor: Color.urgent
                      fontFamily: root.fontFamily
                      onClicked: root.killPid(procSurface.modelData.pid)
                    }
                  }
                }
              }
            }
          }

          // FOOTER HINT
          Text {
            text: "Click alert to terminate · Esc to close"
            color: root.faint
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }
  }
}
