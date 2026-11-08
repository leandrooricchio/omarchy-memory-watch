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

  property var healthData: ({
    mem: { total_kb: 0, avail_kb: 0, free_kb: 0, cached_kb: 0, used_kb: 0, used_pct: 0 },
    zram: { data_kb: 0, compr_kb: 0, ratio: 1.0 },
    categories: [],
    alerts: [],
    topProcs: []
  })
  property string statsError: ""
  property string actionMessage: ""

  readonly property int alertCount: (root.healthData && root.healthData.alerts) ? root.healthData.alerts.length : 0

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
    contentWidth: panel.fittedContentWidth(Style.space(440))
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

      ScrollBar.vertical: ScrollBar {
        policy: scrollArea.contentHeight > scrollArea.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
      }

      Column {
        id: contentColumn
        width: parent.width - Style.spacing.panelPaddingX * 2
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.spacing.md
        topPadding: Style.spacing.panelPaddingY
        bottomPadding: Style.spacing.panelPaddingY

        // HERO HEADER
        PanelHero {
          title: "TASK HEALTH"
          meta: (root.healthData && root.healthData.mem)
            ? (Model.formatBytes(root.healthData.mem.used_kb) + " Used · " + Model.formatBytes(root.healthData.mem.avail_kb) + " Free")
            : "DIAGNOSTICS"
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
              width: parent.width * (root.healthData.mem ? (root.healthData.mem.used_pct / 100.0) : 0)
              height: parent.height
              radius: parent.radius
              color: (root.healthData.mem && root.healthData.mem.used_pct > 85) ? Color.urgent : Color.accent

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
              text: "Used: " + (root.healthData.mem ? Model.formatBytes(root.healthData.mem.used_kb) + " (" + root.healthData.mem.used_pct + "%)" : "0 B")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Text {
              anchors.right: parent.right
              text: "Available: " + (root.healthData.mem ? Model.formatBytes(root.healthData.mem.avail_kb) : "0 B")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }

          Text {
            visible: root.healthData.zram && root.healthData.zram.data_kb > 0
            text: "zRAM Swap: " + Model.formatBytes(root.healthData.zram.data_kb) + " compressed to " + Model.formatBytes(root.healthData.zram.compr_kb) + " (~" + root.healthData.zram.ratio + "x ratio)"
            color: root.faint
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        // STATUS OR ACTION MESSAGE BANNER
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
            model: root.healthData.alerts

            delegate: Rectangle {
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
                  width: parent.width - Style.space(90)
                  spacing: Style.spacing.xxs

                  Text {
                    text: modelData.title
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                    elide: Text.ElideRight
                    width: parent.width
                  }

                  Text {
                    text: modelData.detail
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
                  tooltipText: "Kill PID " + modelData.pid
                  foreground: Color.urgent
                  hoverColor: Color.urgent
                  fontFamily: root.fontFamily
                  onClicked: root.killPid(modelData.pid)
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
            model: root.healthData.categories

            delegate: CursorSurface {
              id: catSurface
              required property var modelData
              width: parent.width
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
                  text: modelData.icon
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
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.xxs

                  Text {
                    text: modelData.name
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }

                  Text {
                    text: modelData.procs + " processes"
                    color: root.faint
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }

                Text {
                  id: catMem
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  text: Model.formatBytes(modelData.rss_kb)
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
            model: root.healthData.topProcs

            delegate: CursorSurface {
              id: procSurface
              required property var modelData
              width: parent.width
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
                    text: modelData.comm + " (PID " + modelData.pid + ")"
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                    elide: Text.ElideRight
                    width: parent.width
                  }

                  Text {
                    text: "CPU " + modelData.cpu + "% · " + modelData.cmd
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
                    text: Model.formatBytes(modelData.rss_kb)
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                  }

                  PanelActionButton {
                    iconText: "󰆴"
                    tooltipText: "Kill PID " + modelData.pid
                    foreground: root.dim
                    hoverColor: Color.urgent
                    fontFamily: root.fontFamily
                    onClicked: root.killPid(modelData.pid)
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
