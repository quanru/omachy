import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "Calendar.js" as Calendar
import Quickshell.Hyprland
import Quickshell.Wayland
import "Icons.js" as Icons
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  DesktopLook { id: look }
  moduleName: "macdesk.notifications"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property var daemon: bar?.shell?.serviceFor(moduleName) ?? null
  readonly property var rows: daemon?.centerRows ?? []
  readonly property bool quiet: daemon?.doNotDisturb ?? false
  readonly property bool unread: rows.length > 0 && rows[0].ts > daemon.readThrough
  property string expandedApp: ""
  function sourceOf(row) { return row.app || row.source || "通知" }
  function grouped(entries, expanded) {
    const groups = new Map()
    for (const row of entries) {
      const app = sourceOf(row)
      if (!groups.has(app)) groups.set(app, [])
      groups.get(app).push(row)
    }
    const result = []
    groups.forEach((items, app) => {
      result.push({row: items[0], app: app, count: items.length})
      if (app === expanded)
        for (const row of items.slice(1)) result.push({row: row, app: app, count: 1})
    })
    return result
  }
  function removeOne(key) {
    if (!daemon) return
    if (daemon.rowIndexFor(key) >= 0) {
      daemon.closeToast(key, "dismissed", true)
      daemon.finishLeaving()
    }
    daemon.historyEntries = daemon.historyEntries.filter(row => row.key !== key)
    daemon.saveSoon("history")
  }
  property bool opened: false
  function close() { opened = false; expandedApp = ""; showAll = false; detailKey = "" }
  function open() {
    if (daemon) daemon.readCenter()
    now = new Date()
    opened = true
    list.contentY = 0
  }
  onUnreadChanged: if (opened && unread) Qt.callLater(function() {
    if (root.opened && root.daemon) root.daemon.readCenter()
  })

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.statusSlot
    text: root.quiet ? "󰂛" : "󰂚"
    tooltipText: root.quiet ? "通知中心 · 右键关闭勿扰" : "通知中心 · 右键开启勿扰"
    onPressed: function(b) {
      if (!root.daemon) return
      if (b === Qt.RightButton) root.daemon.setDoNotDisturb(!root.quiet)
      else if (b === Qt.LeftButton) root.opened ? root.close() : root.open()
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: look.nativeMode ? look.ink : Commons.Color.popups.text
    font.family: look.nativeMode ? look.family : "Noto Sans CJK SC"
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  property bool showAll: false
  property string detailKey: ""
  property date now: new Date()
  Timer { running: root.opened; interval: 30000; repeat: true; onTriggered: root.now = new Date() }
  readonly property var groups: opened ? grouped(rows, expandedApp) : []
  property var weather: null
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/settings/center-weather.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.weather = JSON.parse(text()) } catch (_) { root.weather = null }
    }
  }
  function stamp(ts) {
    const mins = Math.floor((now.getTime()/1000 - ts) / 60)
    if (mins < 60) return mins < 1 ? "现在" : mins + "分钟前"
    const d = new Date(ts * 1000)
    return Qt.formatDateTime(d, d.toDateString() === now.toDateString() ? "HH:mm" : "MM-dd HH:mm")
  }
  function iconFor(row) {
    for (const name of Icons.candidates(row).themed) {
      const url = Quickshell.iconPath(name, true)
      if (url) return url
    }
    return Quickshell.iconPath("preferences-desktop-notification")
  }
  component Glass: Rectangle {
    width: parent.width
    radius: look.nativeMode ? look.radius : 22
    color: look.nativeMode ? look.surface : Qt.alpha(Commons.Color.popups.background, 0.68)
    border.width: 1
    border.color: look.nativeMode ? look.edge : "#69ffffff"
    layer.enabled: !look.nativeMode
    layer.effect: MultiEffect {
      shadowEnabled: true
      shadowBlur: 0.48
      shadowVerticalOffset: 4
      shadowColor: "#30000000"
    }
  }
  component Cross: Rectangle {
    signal pressed()
    height: 22
    width: height
    radius: look.nativeMode ? look.radius : 11
    color: look.nativeMode ? (tap.containsMouse ? look.selection : look.surface) : tap.containsMouse ? "#ffffff" : "#e5eeeeee"
    border.color: "#25000000"
    Label { anchors.centerIn: parent; text: "×"; font.pixelSize: 16; color: look.nativeMode ? look.ink : "#626266" }
    MouseArea {
      id: tap
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: parent.pressed()
    }
  }
  PanelWindow {
    id: panel
    screen: root.QsWindow.window?.screen ?? null
    anchors { top: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    margins.top: root.barSize
    WlrLayershell.namespace: "macdesk-notification-center"
    WlrLayershell.layer: WlrLayer.Overlay
    color: "transparent"
    implicitWidth: 376
    implicitHeight: Math.min((screen?.height ?? 900) - root.barSize, list.contentHeight)
    visible: root.opened
    onVisibleChanged: {
      if (!root.bar) return
      if (visible) root.bar.requestPopout(root)
      else if (root.bar.activePopout === root) root.bar.releasePopout(root)
    }
    HyprlandFocusGrab {
      active: root.opened
      windows: [panel, root.QsWindow.window]
      onCleared: root.close()
    }
    Flickable {
      id: list
      anchors.fill: parent
      boundsBehavior: Flickable.StopAtBounds
      contentHeight: stack.height + 36
      contentWidth: width
      Column {
        id: stack
        x: 16
        y: 16
        width: 344
        spacing: look.nativeMode ? 7 : 14
        Glass {
          visible: root.rows.length > 0
          height: 36
          radius: look.nativeMode ? look.radius : 18
          Row {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: "通知中心"
              font.pixelSize: 14
              font.bold: true
            }
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: root.rows.length + " 条" + (root.quiet ? " · 勿扰中" : "")
              font.pixelSize: 12
              opacity: 0.68
            }
          }
          Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            width: clearLabel.implicitWidth + 18
            height: 26
            radius: look.nativeMode ? look.radius : 13
            color: clearMouse.containsMouse ? Qt.alpha(clearLabel.color, clearMouse.pressed ? 0.16 : 0.09) : "transparent"
            Label {
              id: clearLabel
              anchors.centerIn: parent
              text: "清除全部"
              font.pixelSize: 12
              opacity: clearMouse.containsMouse ? 1 : 0.76
            }
            MouseArea {
              id: clearMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.daemon.clearCenter()
                root.showAll = false
                root.expandedApp = ""
                root.detailKey = ""
              }
            }
          }
        }
        Glass {
          visible: !root.rows.length
          height: look.nativeMode ? 42 : 66
          Label { anchors.centerIn: parent; opacity: 0.68; text: "暂无通知" }
        }
        Repeater {
          model: root.showAll || root.expandedApp ? root.groups : root.groups.slice(0, 2)
          Item {
            id: card
            required property var modelData
            readonly property var entry: modelData.row
            readonly property bool folded: modelData.count > 1 && root.expandedApp !== modelData.app
            width: stack.width
            height: face.height + (folded && !look.nativeMode ? 14 : 0)
            Rectangle {
              visible: card.folded && !look.nativeMode
              x: 21; width: parent.width - 42; height: 40
              anchors.bottom: parent.bottom
              color: Qt.alpha(Commons.Color.popups.background, 0.9)
              radius: 19
            }
            Rectangle {
              visible: card.folded && !look.nativeMode
              x: 10; width: parent.width - 20; height: 42
              y: face.height - 35
              color: Qt.alpha(Commons.Color.popups.background, 0.97)
              radius: 20
            }
            Glass {
              id: face
              height: look.nativeMode ? Math.max(56, copy.height + 16) : Math.max(74, copy.height + 24)
              Image {
                anchors.verticalCenter: parent.verticalCenter
                x: 14; width: look.nativeMode ? 24 : 32; height: width
                sourceSize: Qt.size(64,64)
                source: root.iconFor(card.entry)
                fillMode: Image.PreserveAspectFit
              }
              Column {
                id: copy
                x: look.nativeMode ? 49 : 58; y: look.nativeMode ? 8 : 12; width: parent.width - x - 15
                spacing: 2
                Row {
                  width: parent.width
                  Label {
                    width: parent.width - timeLabel.width - 5
                    text: card.modelData.app + (look.nativeMode && card.folded ? "  ×" + card.modelData.count : "")
                    font.pixelSize: 13
                    font.bold: true
                  }
                  Label { id: timeLabel; text: root.stamp(card.entry.ts); font.pixelSize: 11; opacity: 0.56 }
                }
                Label {
                  width: parent.width
                  text: [card.entry.summary, card.entry.body].filter(Boolean).join("\n")
                  font.pixelSize: 13
                  wrapMode: Text.Wrap
                  maximumLineCount: root.detailKey === card.entry.key ? 1000 : 4
                }
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (card.modelData.count > 1) root.expandedApp = card.folded ? card.modelData.app : ""
                  root.detailKey = root.detailKey === card.entry.key ? "" : card.entry.key
                }
              }
            }
            HoverHandler { id: hover }
            Cross {
              x: -4; y: -4
              visible: hover.hovered
              onPressed: Qt.callLater(root.removeOne, card.entry.key)
            }
          }
        }
        Glass {
          visible: root.groups.length > 2 && !root.expandedApp
          anchors.horizontalCenter: parent.horizontalCenter
          height: 26; width: more.width + 22; radius: look.nativeMode ? look.radius : 13
          Label { id: more; anchors.centerIn: parent; font.pixelSize: 11; text: root.showAll ? "收起" : "还有 " + root.groups.slice(2).reduce((sum, item) => sum + item.count, 0) + " 个通知" }
          MouseArea { anchors.fill: parent; onClicked: root.showAll = !root.showAll }
        }
        Glass {
          id: sky
          visible: !!root.weather && root.now.getTime() - root.weather.ts < 7200000
          height: 164; radius: look.nativeMode ? look.radius : 28
          gradient: Gradient {
            GradientStop { position: 0; color: look.nativeMode ? look.surface : "#cf25598a" }
            GradientStop { position: 1; color: look.nativeMode ? look.surface : "#c4739dc8" }
          }
          Label { x: 18; y: 14; color: look.nativeMode ? look.ink : "white"; text: root.weather?.name ?? ""; font.bold: true }
          Label { x: 16; y: 32; color: look.nativeMode ? look.ink : "white"; text: (root.weather?.temperature ?? "") + "°"; font.pixelSize: 44; font.weight: Font.Light }
          Label { x: 292; y: 22; text: root.weather?.icon ?? ""; font.family: root.bar.fontFamily; font.pixelSize: 25; color: look.nativeMode ? look.accent : "#ffdc72" }
          Row {
            x: 12; y: 90
            Repeater {
              model: root.weather?.hours ?? []
              Column {
                required property var modelData
                width: 53; spacing: 4
                Label { anchors.horizontalCenter: parent.horizontalCenter; color: look.nativeMode ? look.ink : "white"; font.pixelSize: 11; text: modelData.hour + "时" }
                Label { anchors.horizontalCenter: parent.horizontalCenter; color: look.nativeMode ? look.ink : "white"; font.family: root.bar.fontFamily; text: modelData.icon }
                Label { anchors.horizontalCenter: parent.horizontalCenter; color: look.nativeMode ? look.ink : "white"; font.pixelSize: 11; text: modelData.temp + "°" }
              }
            }
          }
          MouseArea { anchors.fill: parent; onClicked: { root.close(); Quickshell.execDetached(["omarchy-shell","shell","summon","macdesk.weather","{}"]) } }
        }
        Glass {
          height: dates.height + 28; radius: look.nativeMode ? look.radius : 28
          Column {
            id: dates
            x: 18; y: 14; spacing: 8
            Repeater {
              model: Calendar.agenda(Qt.formatDate(root.now, "yyyy-MM-dd"))
              Column {
                required property var modelData
                width: 308
                spacing: 4
                Row {
                  spacing: 8
                  Label {
                    text: modelData.title
                    font.pixelSize: 12
                    font.bold: true
                    color: look.nativeMode ? (modelData.today ? look.accent : look.ink) : modelData.today ? "#ec504a" : Commons.Color.popups.text
                  }
                  Label { text: modelData.lunar; font.pixelSize: 12; opacity: 0.72 }
                  Label { text: modelData.badge; font.pixelSize: 12 }
                }
                Rectangle {
                  visible: !!modelData.label
                  width: parent.width; height: 21; radius: look.nativeMode ? look.radius : 6
                  color: look.nativeMode ? look.selection : Qt.alpha(modelData.today ? "#e2ae34" : "#eb676c", 0.15)
                  Rectangle {
                    x: 7; anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 4
                    color: look.nativeMode ? look.accent : modelData.today ? "#dea62a" : "#e5696f"
                  }
                  Label { x: 20; anchors.verticalCenter: parent.verticalCenter; text: modelData.label; font.pixelSize: 12 }
                  Label { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: "全天"; opacity: 0.66; font.pixelSize: 11 }
                }
              }
            }
          }
          MouseArea { anchors.fill: parent; onClicked: { root.close(); Quickshell.execDetached(["omarchy-shell","shell","summon","macdesk.calendar","{}"]) } }
        }
      }
    }
  }
}
