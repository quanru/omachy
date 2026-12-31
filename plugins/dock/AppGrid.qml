import QtQuick
import QtQuick.Controls as Controls
import "Glass.js" as Glass
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Every app on one grid. Type to narrow it, arrows to move, Enter to launch.
Item {
  id: root
  DesktopLook {
    id: look
    Component.onCompleted: if (!preference.text.trim()) Quickshell.execDetached([command, "init"])
  }

  property var appLibrary: null
  property var dock: null

  property bool opened: false
  // While an app is dragged out toward the dock, the grid steps aside so the
  // dock shows through, and the app's icon follows the pointer. The grid keeps
  // the pointer for as long as the button is held, and tells the dock where it
  // is.
  property bool dragging: false
  property var dragEntry: null
  property point dragPoint
  // The app waiting on the user to confirm uninstalling it.
  property var uninstallEntry: null
  // The app whose menu is open, and where it opened.
  property var menuEntry: null
  property point menuPoint
  property string filterText: ""
  onFilterTextChanged: if (searchInput.text !== filterText) searchInput.text = filterText
  property int selectedIndex: 0
  property var apps: []

  readonly property int iconSize: look.nativeMode ? 52 : 64
  readonly property int cellGutter: 3
  readonly property int cellPadding: 10
  readonly property int cellHeight: look.nativeMode ? 100 : 112
  readonly property int headerHeight: 112
  readonly property int headerSpacing: 0
  readonly property int cardWidth: Math.min(898, panel.width - 40)
  readonly property int cardHeight: Math.min(headerHeight + 4 * cellHeight + 30, panel.height - 40)
  readonly property int columns: Math.max(1, Math.min(7, Math.floor((cardWidth - 40) / 105)))
  readonly property int cellWidth: Math.floor((cardWidth - 44) / columns)
  readonly property int gridWidth: columns * cellWidth
  readonly property bool light: Commons.Color.menu.background.hslLightness > 0.5
  readonly property color ink: look.nativeMode ? look.ink : light ? "#27272a" : "#fafafa"
  readonly property color line: Util.alpha(ink, 0.11)
  readonly property var groups: [
    ["全部", ""], ["效率", "Office|Productivity"], ["工具", "Utility|System|Settings"],
    ["社交", "Chat|InstantMessaging|Email"], ["创意", "Graphics|Photography"],
    ["娱乐", "Game|AudioVideo|Audio|Video"], ["开发", "Development|IDE"],
    ["网络", "Network|WebBrowser"], ["教育", "Education|Science"], ["其他", "Other"]
  ]
  property int category: 0
  property bool alphabetical: false
  readonly property bool suggestions: !category && !filterText && !alphabetical && apps.length > columns
  function matches(entry, n) {
    const desktop = DesktopEntries.byId(entry.id)
    const cats = Array.from(desktop?.categories || [])
    if (n === groups.length - 1)
      return !groups.slice(1, -1).some(group => group[1].split("|").some(k => cats.includes(k)))
    return groups[n][1].split("|").some(k => cats.includes(k))
  }

  function open() {
    root.selectedIndex = 0
    if (root.appLibrary) root.appLibrary.refreshIcons()
    root.category = 0
    root.filterText = ""
    root.rebuild()
    root.opened = true
    Qt.callLater(function() { searchInput.forceActiveFocus() })
  }

  function close() {
    if (root.dragging && root.dock) root.dock.endExternalDrag()
    sortMenu.visible = false
    root.opened = false
    root.uninstallEntry = null
    root.dragging = false
    root.dragEntry = null
    root.menuEntry = null
  }

  function dragTo(entry, point) {
    if (!root.dragging) {
      root.menuEntry = null
      root.dragEntry = entry
      root.dragging = true
    }
    root.dragPoint = point
    if (root.dock) root.dock.moveExternalDrag(panel.screen, point.x, point.y)
  }

  function dropDrag() {
    var entry = root.dragEntry
    if (entry && root.dock) root.dock.dropExternalDrag(panel.screen, root.dragPoint.x, root.dragPoint.y, String(entry.id || ""))
    root.close()
  }

  function requestUninstall(entry) {
    if (!entry) return
    root.menuEntry = null
    uninstallConfirm.selectedIndex = 1
    root.uninstallEntry = entry
  }

  function cancelUninstall() {
    root.uninstallEntry = null
    Qt.callLater(function() { searchInput.forceActiveFocus() })
  }

  function confirmUninstall() {
    var entry = root.uninstallEntry
    root.uninstallEntry = null
    // The grid stays open: the app drops out of it once it is gone, and only
    // an uninstall that needs a terminal closes it.
    Qt.callLater(function() { searchInput.forceActiveFocus() })
    if (entry && root.appLibrary) root.appLibrary.remove(entry.id, root.appLibrary.entryName(entry))
  }

  function openMenu(entry, point) {
    root.menuEntry = entry
    root.menuPoint = point
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function rebuild() {
    root.appsStale = false
    var rows = root.appLibrary ? root.appLibrary.sortedEntries(root.filterText) : []
    let entries = rows.map(row => row.entry)
    if (category) entries = entries.filter(entry => matches(entry, category))
    if (!category && !filterText && !alphabetical && dock) {
      const ids = dock.items.filter(item => item.windows.length).map(item => item.key).concat(dock.pinnedKeys)
      const top = Array.from(new Set(ids)).map(id => entries.find(e => e.id === id))
                       .filter(Boolean).slice(0, columns)
      entries = top.concat(entries.filter(e => !top.includes(e)))
    }
    root.apps = entries
    root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, root.apps.length - 1))
    grid.positionViewAtBeginning()
  }

  // Apps came or went while the grid is open: keep the user where they were.
  function refresh() {
    var position = grid.contentY
    root.rebuild()
    grid.forceLayout()
    grid.contentY = Math.max(0, Math.min(position, grid.contentHeight - grid.height))
  }

  function setFilter(text) {
    root.filterText = text
    root.selectedIndex = 0
    root.rebuild()
  }

  function select(delta) {
    if (root.apps.length === 0) return
    root.selectedIndex = Math.max(0, Math.min(root.apps.length - 1, root.selectedIndex + delta))
    grid.positionViewAtIndex(root.selectedIndex, GridView.Contain)
    if (root.selectedIndex >= root.apps.length - root.columns) grid.positionViewAtEnd()
  }

  function launch(index) {
    var entry = root.apps[index]
    if (!entry || !root.appLibrary) return
    root.close()
    if (root.dock) root.dock.launchEntry(entry)
    else root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
  }

  // Apps installed or removed while the grid is closed are picked up when it
  // next opens.
  property bool appsStale: false

  Connections {
    target: root.appLibrary
    function onAppsChanged() {
      if (root.opened) root.refresh()
      else root.appsStale = true
    }
    function onRemovalNeedsTerminal() {
      if (root.opened) root.close()
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: look.nativeMode ? "omarchy-apps-solid" : "omarchy-dock-apps"
    Rectangle {
      anchors.fill: parent
      color: (look.nativeMode ? Commons.Color.menu.scrim : Glass.scrim(root.light))
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        id: scrimFade
        NumberAnimation { duration: Style.duration(scrimFade.targetValue > 0 ? 150 : 100); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: {
        if (root.menuEntry) root.menuEntry = null
        else root.close()
      }
    }

    SurfaceShadow {
      anchors.fill: card
      radius: card.radius; blur: 42; offset: Qt.vector2d(0, 14)
      color: Glass.shadow(root.light); opacity: card.opacity
    }
    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      anchors.centerIn: parent
      radius: look.nativeMode ? look.radius : 28
      color: (look.nativeMode ? look.surface : Glass.palette(root.light))
      borderSpec: Border.flat((look.nativeMode ? look.edge : Glass.rim(root.light)), 1)
      padding: 0
      clip: true
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        id: cardFade
        NumberAnimation { duration: Style.duration(cardFade.targetValue > 0 ? 150 : 100); easing.type: Easing.OutCubic }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.menuEntry = null
      }

      ConfirmDialog {
        id: uninstallConfirm

        anchors.fill: parent
        opened: !!root.uninstallEntry
        z: 10
        message: Commons.I18n.t("common.uninstallConfirm").arg(root.uninstallEntry && root.appLibrary ? root.appLibrary.entryName(root.uninstallEntry) : "")
        confirmText: Commons.I18n.t("common.uninstall")
        background: Commons.Color.menu.background
        foreground: Commons.Color.menu.text
        scrim: Commons.Color.menu.scrim
        selectedBackground: Commons.Color.menu.selectedBackground
        selectedText: Commons.Color.menu.selectedText
        fontFamily: Style.font.menuFamily
        cornerRadius: Style.cornerRadius
        onCanceled: root.cancelUninstall()
        onConfirmed: root.confirmUninstall()
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (sortMenu.visible) { sortMenu.visible = false; event.accepted = true; return }
          if (root.uninstallEntry) {
            if (uninstallConfirm.handleKey(event)) event.accepted = true
            return
          }
          if (event.key === Qt.Key_Delete) {
            root.requestUninstall(root.apps[root.selectedIndex])
          } else if (event.key === Qt.Key_Escape) {
            if (root.menuEntry) root.menuEntry = null
            else if (root.filterText) root.setFilter("")
            else root.close()
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
          } else if (Util.readingKey(event) === Qt.Key_Left) {
            root.select(-1)
          } else if (Util.readingKey(event) === Qt.Key_Right) {
            root.select(1)
          } else if (event.key === Qt.Key_Up) {
            root.select(-root.columns)
          } else if (event.key === Qt.Key_Down) {
            root.select(root.columns)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.launch(root.selectedIndex)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        width: root.gridWidth
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: card.contentTopInset
        anchors.bottomMargin: card.contentBottomInset
        spacing: root.headerSpacing

        Item {
          width: parent.width; height: root.headerHeight
          Rectangle {
            id: searchBox
            x: 0; y: 12; width: styleButton.x - 8; height: 42; radius: look.nativeMode ? look.radius : 14
            color: root.light ? "#75ffffff" : "#19ffffff"
            border.color: (look.nativeMode ? look.edge : Glass.rim(root.light))
            Rectangle {
              x: 15; y: 12; width: 15; height: 15; radius: 8
              color: "transparent"; border.width: 2; border.color: Util.alpha(root.ink,0.56)
            }
            Rectangle {
              x: 26; y: 27; width: 8; height: 2; radius: 1; rotation: 45
              color: Util.alpha(root.ink,0.56)
            }
          }
          SuiteSearch {
            id: searchInput
            x: 44; y: 12; height: 42; width: searchBox.width - x - 13
            keyHandler: keyCatcher
            readOnly: !!root.uninstallEntry
            verticalAlignment: TextInput.AlignVCenter
            color: root.ink
            font.family: look.nativeMode ? look.family : "Noto Sans"; font.pixelSize: 16; font.weight: Font.Normal
            onTextChanged: if (text !== root.filterText) root.setFilter(text)
          }
          Text {
            anchors.fill: searchInput
            visible: !searchInput.text && !searchInput.preeditText
            verticalAlignment: Text.AlignVCenter
            text: "搜索应用"
            color: root.ink; opacity: 0.58
            font: searchInput.font
          }
          Rectangle {
            id: styleButton
            anchors.right: parent.right; anchors.rightMargin: 38; y: 16
            width: 34; height: 34; radius: 17
            color: switchMouse.containsMouse ? root.line : "transparent"
            readonly property string hint: look.nativeMode ? "切换到 macOS 风格" : "切换到 Omarchy 风格"
            Accessible.role: Accessible.Button
            Accessible.name: hint
            Accessible.onPressAction: look.toggle()
            Controls.ToolTip.visible: switchMouse.containsMouse && root.opened
            Controls.ToolTip.delay: 450
            Controls.ToolTip.text: hint
            Rectangle {
              anchors.centerIn: parent
              width: 16; height: 16; radius: 8
              antialiasing: true
              opacity: switchMouse.containsMouse ? 0.9 : 0.65
              border.color: root.ink; border.width: 1.5
              gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.499; color: root.ink }
                GradientStop { position: 0.501; color: "transparent" }
              }
            }
            MouseArea {
              id: switchMouse; anchors.fill: parent; hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: look.toggle()
            }
          }
          Rectangle {
            anchors.right: parent.right; y: 16; width: 34; height: 34; radius: 17
            color: options.containsMouse ? root.line : "transparent"
            Text { anchors.centerIn: parent; text: "•••"; font.pixelSize: 12; color: root.ink; opacity: 0.65 }
            MouseArea { id: options; anchors.fill: parent; hoverEnabled: true
              onClicked: sortMenu.visible = !sortMenu.visible }
          }
          Flickable {
            y: 61; height: 40; width: parent.width; clip: true
            contentWidth: categories.width; boundsBehavior: Flickable.StopAtBounds
            Row {
              id: categories
              spacing: Math.max(4, (parent.parent.width - root.groups.length * 58) / (root.groups.length - 1))
              Repeater {
                model: root.groups
                Rectangle {
                  required property int index
                  required property var modelData
                  width: 58; height: 30; y: 5; radius: look.nativeMode ? look.radius : 15
                  color: index === root.category ? look.nativeMode ? look.selection : (root.light ? "#baffffff" : "#35ffffff") : groupMouse.containsMouse ? Util.alpha(root.ink,0.06) : "transparent"
                  Text { anchors.centerIn: parent; text: parent.modelData[0]; color: root.ink
                    opacity: root.category === parent.index ? 1 : 0.72; font.family: look.nativeMode ? look.family : "Noto Sans"; font.pixelSize: 14 }
                  MouseArea { id: groupMouse; anchors.fill: parent; hoverEnabled: true
                    onClicked: { root.category = parent.index; root.setFilter("") } }
                }
              }
            }
          }
        }

        Item {
          width: parent.width
          height: parent.height - root.headerHeight - parent.spacing

          GridView {
            id: grid
            objectName: "appGrid"
            anchors.fill: parent
            anchors.bottomMargin: root.suggestions ? 14 : 28
            footer: Item { width: 1; height: 24 }
            model: root.apps
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds

            Rectangle {
              parent: grid.contentItem
              visible: root.suggestions
              y: grid.originY + root.cellHeight + 4
              width: grid.width; height: 1; color: root.line
            }
            // Mouse wheels keep the grid's own scrolling.
            WheelHandler {
              acceptedDevices: PointerDevice.TouchPad
              target: null
              onWheel: function(event) {
                var bottom = grid.originY + Math.max(0, grid.contentHeight - grid.height)
                grid.contentY = Math.max(grid.originY, Math.min(bottom, grid.contentY - event.pixelDelta.y * Style.touchpadScrollFactor))
              }
            }

            delegate: Item {
              id: cell

              required property int index
              required property var modelData
              readonly property bool selected: index === root.selectedIndex
              property point pressPoint
              // A press that wanders is a drag in the making, not a click.
              property bool moved: false

              width: root.cellWidth
              height: root.cellHeight

              SurfaceShadow {
                anchors.fill: icon; radius: 14; blur: 10
                color: "#22000000"; offset: Qt.vector2d(0, 3)
              }
              RoundedAppIcon {
                id: icon
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.cellPadding + (root.suggestions && cell.index >= root.columns ? 14 : 0)
                width: root.iconSize
                height: root.iconSize
                sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                source: root.appLibrary ? root.dock.launcherIcon(cell.modelData.id, [cell.modelData.icon]) : ""
                fillMode: Image.PreserveAspectFit
                // Loaded with the cell, from Qt's image cache after the first
                // open, so icons do not pop in after the grid has appeared.
                asynchronous: false
                smooth: true
                mipmap: true
              }

              // The selection marks the app's name, not the whole cell.
              Rectangle {
                anchors.centerIn: label
                width: Math.min(cell.width - root.cellGutter * 2, label.contentWidth + Style.spacing.md * 2)
                height: label.contentHeight + Style.spacing.xs * 2
                radius: height / 2
                color: cell.selected && (root.filterText || cell.index > 0) ? root.line : "transparent"
              }

              Text {
                id: label
                fontSizeMode: text === "Activity Monitor" ? Text.HorizontalFit : Text.FixedSize
                minimumPixelSize: 11
                anchors.top: icon.bottom
                anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 6
                textFormat: Text.PlainText
                text: root.appLibrary ? root.appLibrary.entryName(cell.modelData) : ""
                color: root.ink
                font.family: look.nativeMode ? look.family : "Noto Sans"
                font.pixelSize: 13; font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                // The grid would otherwise take a dragging press for a scroll.
                preventStealing: true
                onContainsMouseChanged: if (containsMouse && !root.dragging && !root.menuEntry) root.selectedIndex = cell.index
                onPressed: function(event) {
                  cell.moved = false
                  cell.pressPoint = Qt.point(event.x, event.y)
                }
                onPositionChanged: function(event) {
                  if (!(pressedButtons & Qt.LeftButton)) return
                  if (!cell.moved && Math.hypot(event.x - cell.pressPoint.x, event.y - cell.pressPoint.y) > Style.space(4)) cell.moved = true
                  if (cell.moved) root.dragTo(cell.modelData, cell.mapToItem(panel.contentItem, event.x, event.y))
                }
                onReleased: function(event) {
                  if (root.dragging && event.button === Qt.LeftButton) root.dropDrag()
                }
                onCanceled: if (root.dragging) root.close()
                onClicked: function(event) {
                  if (cell.moved) return
                  root.selectedIndex = cell.index
                  if (event.button === Qt.RightButton) {
                    root.openMenu(cell.modelData, cell.mapToItem(panel.contentItem, event.x, event.y))
                    return
                  }
                  if (root.menuEntry) {
                    root.menuEntry = null
                    return
                  }
                  root.launch(cell.index)
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            textFormat: Text.PlainText
            text: Commons.I18n.t("dock.noAppsMatch").arg(root.filterText)
            color: Commons.Color.menu.text
            opacity: 0.7
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.title
          }
        }
      }
    }
    Rectangle {
      visible: grid.contentHeight > grid.height && !root.dragging && !root.uninstallEntry
      x: card.x + card.width - 13; y: card.y + root.headerHeight + 12
      height: grid.height - 28; width: 4; radius: 2; color: "transparent"
      Rectangle {
        width: parent.width; radius: 2; color: Util.alpha(root.ink,0.26)
        height: Math.max(30, grid.visibleArea.heightRatio * parent.height)
        y: grid.visibleArea.yPosition * parent.height
      }
    }
    MouseArea {
      anchors.fill: parent; visible: sortMenu.visible
      onClicked: sortMenu.visible = false
    }
    Rectangle {
      id: sortMenu; visible: false; radius: 12; width: 164; height: 84
      x: card.x + card.width - width - 18; y: card.y + 49
      color: root.light ? "#f4f4f6" : "#353539"
      Column {
        anchors.centerIn: parent
        Repeater {
          model: ["优先显示常用应用", "按名称排序"]
          Rectangle {
            required property int index
            required property string modelData
            width: 152; height: 36; radius: 8
            color: modeMouse.containsMouse ? root.line : "transparent"
            Text { anchors.centerIn: parent; color: root.ink; font.pixelSize: 14
              text: (Number(root.alphabetical) === parent.index ? "✓  " : "    ") + parent.modelData }
            MouseArea { id: modeMouse; anchors.fill: parent; hoverEnabled: true
              onClicked: { root.alphabetical = parent.index === 1; sortMenu.visible = false; root.category = 0; root.setFilter("") } }
          }
        }
      }
    }
    // The dragged app's icon, under the pointer.
    RoundedAppIcon {
      visible: root.dragging && !!root.dragEntry
      x: root.dragPoint.x - width / 2
      y: root.dragPoint.y - height / 2
      width: root.iconSize
      height: root.iconSize
      sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
      source: root.dragEntry && root.appLibrary ? root.dock.launcherIcon(root.dragEntry.id, [root.dragEntry.icon]) : ""
      fillMode: Image.PreserveAspectFit
      smooth: true
      mipmap: true
    }

    // Right-click on an app: open it, or keep it in the dock or take it out.
    BorderSurface {
      id: menu
      objectName: "appGridMenu"

      readonly property var entry: root.menuEntry
      readonly property bool pinned: !!entry && !!root.dock && root.dock.isPinned(String(entry.id || ""))

      visible: !!entry && !root.dragging
      width: Math.max(Style.space(160), menuColumn.implicitWidth) + padding * 2
      height: menuColumn.implicitHeight + padding * 2
      // Opens along the reading direction from the pointer.
      x: LayoutMirroring.enabled
        ? Math.max(Style.gapsOut, root.menuPoint.x - width)
        : Math.min(root.menuPoint.x, panel.width - width - Style.gapsOut)
      y: Math.min(root.menuPoint.y, panel.height - height - Style.gapsOut)
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.spacing.sm

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
      }

      Column {
        id: menuColumn
        x: menu.contentLeftInset
        y: menu.contentTopInset
        width: menu.width - menu.contentLeftInset - menu.contentRightInset

        MenuRow {
          text: Commons.I18n.t("dock.open")
          onTriggered: {
            var entry = menu.entry
            root.close()
            if (entry && root.dock) root.dock.launchEntry(entry)
            else if (entry && root.appLibrary) root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
          }
        }

        MenuRow {
          visible: !!root.dock
          text: menu.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
          onTriggered: {
            if (root.dock && menu.entry) root.dock.setPinned(String(menu.entry.id || ""), !menu.pinned)
            root.menuEntry = null
          }
        }

        MenuRow {
          text: Commons.I18n.t("dock.uninstall")
          onTriggered: root.requestUninstall(menu.entry)
        }
      }
    }
  }

  component MenuRow: Rectangle {
    id: row

    property string text: ""
    signal triggered()

    width: parent ? parent.width : 0
    height: visible ? Style.spacing.popupRowHeight : 0
    radius: Style.cornerRadius
    color: rowMouse.containsMouse ? Style.hoverFill : "transparent"

    Text {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX
      textFormat: Text.PlainText
      text: row.text
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.triggered()
    }
  }
}
