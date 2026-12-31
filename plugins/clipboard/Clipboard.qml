import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "Glass.js" as Glass
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ClipboardHistory.js" as ClipboardHistory

Item {
  id: root
  DesktopLook { id: look }

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property bool opened: false
  property string filterText: ""
  property int selectedIndex: 0
  property bool cursorActive: false
  property bool clearConfirmOpen: false
  property var history: []
  property bool historyReady: false
  property bool historyLoaded: false
  property var pendingEntries: []
  property var persistableEntry: null
  property string expectingPersistedKey: ""
  property bool textWatcherEmpty: false
  property bool imageWatcherEmpty: false

  property string historyPath: Quickshell.env("HOME") + "/.local/state/omarchy/clipboard-history.json"
  readonly property string imageDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/clipboard-images"
  property string captureScript: root.omarchyPath + "/shell/plugins/clipboard/capture.sh"
  property string persistScript: root.omarchyPath + "/shell/plugins/clipboard/persist.sh"
  property string sweepScript: root.omarchyPath + "/shell/plugins/clipboard/sweep.sh"
  readonly property bool zh: Commons.I18n.language.startsWith("zh")
  readonly property bool light: Commons.Color.menu.background.hslLightness > 0.5
  property color background: (look.nativeMode ? look.surface : Glass.palette(light))
  property color foreground: look.nativeMode ? look.ink : light ? "#252527" : "#f1f1f2"
  property var borderSpec: Border.flat((look.nativeMode ? look.edge : Glass.rim(light)), 1)
  property color scrim: "transparent"
  property color selectedBackground: look.nativeMode ? look.selection : Util.alpha(foreground, light ? 0.08 : 0.13)
  property color selectedText: foreground
  readonly property int cornerRadius: look.nativeMode ? look.radius : Glass.radius
  property string fontFamily: look.nativeMode ? look.family : "Noto Sans"
  property int contentMargin: 9
  property int headerHeight: 38
  property int contentSpacing: 4
  property int cardWidth: Math.min(750, panel.width - 24)
  property int cardHeight: Math.min(475, panel.height - 24)
  property int rowHeight: 38
  property int kind: 0
  property string popup: ""
  property int menuIndex: 0
  readonly property bool pickingType: popup === "type"
  readonly property var commands: zh ? ["粘贴", "复制", "打开", "删除此条"] : ["Paste", "Copy", "Open", "Delete item"]
  readonly property var choices: pickingType ? captions : commands

  function showPopup(name) {
    if (clearConfirmOpen || (name === "actions" && !displayModel.count)) return
    popup = name
    menuIndex = pickingType ? kind : 0
    search.forceActiveFocus()
  }

  function choose(index) {
    const menu = popup
    popup = ""
    if (menu === "type") {
      kind = index
      setFilter(filterText)
    } else if (menu === "actions" && displayModel.count) {
      if (index === 0) activateIndex(selectedIndex)
      else if (index === 1) copyIndex(selectedIndex)
      else if (index === 2) openIndex(selectedIndex)
      else if (index === 3) removeDisplayIndex(selectedIndex)
    }
    if (opened) search.forceActiveFocus()
  }

  function handlePopup(event) {
    // OMacKey forwards Super+P/K as Ctrl+P/K. Accept either form in this field only.
    const shortcut = event.modifiers === Qt.MetaModifier || event.modifiers === Qt.ControlModifier
    if (shortcut && (event.key === Qt.Key_P || event.key === Qt.Key_K)) {
      if (event.isAutoRepeat) return true
      if (event.key === Qt.Key_P && pickingType) menuIndex = (menuIndex + 1) % captions.length
      else if (event.key === Qt.Key_K && popup === "actions") popup = ""
      else showPopup(event.key === Qt.Key_P ? "type" : "actions")
      return true
    }
    if (!popup) return false
    const count = choices.length
    if (event.key === Qt.Key_Escape) popup = ""
    else if (event.key === Qt.Key_Up) menuIndex = (menuIndex + count - 1) % count
    else if (event.key === Qt.Key_Down) menuIndex = (menuIndex + 1) % count
    else if (event.key === Qt.Key_Home) menuIndex = 0
    else if (event.key === Qt.Key_End) menuIndex = count - 1
    else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat)
      choose(menuIndex)
    return true
  }

  readonly property var types: ["", "text", "image", "file"]
  readonly property var captions: zh ? ["所有类型", "文本", "图像", "文件"] : ["All types", "Text", "Images", "Files"]
  onFilterTextChanged: if (search.text !== filterText) search.text = filterText
  function ping() { return "ok" }
  property int historyLimit: 500

  function open(payloadJson) {
    root.kind = 0
    root.popup = ""
    root.opened = true
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = true
    root.disarmPointer()
    root.rebuildDisplay()
    Qt.callLater(function() { search.forceActiveFocus() })
  }

  function close() {
    root.cancelClearHistory()
    root.opened = false
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open("{}")
  }

  function normalizeEntry(value) {
    return ClipboardHistory.normalizeEntry(value)
  }

  function entryKey(entry) {
    return ClipboardHistory.entryKey(entry)
  }

  function pruneRemovedImages(previousHistory, nextHistory) {
    var removed = ClipboardHistory.removedImageEntries(previousHistory, nextHistory, root.imageDir)
    if (removed.length === 0) return

    var args = []
    for (var i = 0; i < removed.length; i++)
      args.push(removed[i].path, removed[i].inode)

    // Serialize with capture.sh on the same lock and check the recorded inode
    // so a delayed prune can never unlink a freshly re-captured copy of the
    // same image hash.
    Quickshell.execDetached([
      "bash", "-c",
      "dir=$1; shift\n" +
      "[[ -d $dir ]] || exit 0\n" +
      "(\n" +
      "  flock 9 || exit 0\n" +
      "  while (( $# >= 2 )); do\n" +
      "    path=$1; expected_inode=$2; shift 2\n" +
      "    [[ -f $path && ! -L $path ]] || continue\n" +
      "    if [[ -n $expected_inode && $(stat -c '%i' -- \"$path\" 2>/dev/null) == \"$expected_inode\" ]]; then\n" +
      "      rm -f -- \"$path\"\n" +
      "    fi\n" +
      "  done\n" +
      ") 9>\"$dir/.lock\"\n",
      "omarchy-clipboard-prune",
      root.imageDir
    ].concat(args))
  }

  function loadHistory(raw) {
    if (root.historyLoaded) return
    root.historyLoaded = true

    var loaded = ClipboardHistory.parseHistory(raw)
    var pending = root.pendingEntries
    root.pendingEntries = []

    var next = loaded
    for (var i = 0; i < pending.length; i++)
      next = ClipboardHistory.addEntry(next, pending[i], root.historyLimit)

    root.history = next
    if (pending.length > 0) {
      root.pruneRemovedImages(loaded, next)
      root.saveHistory()
    }
    if (root.opened) root.rebuildDisplay()
  }

  function saveHistory() {
    if (!root.historyLoaded) return
    historyFile.setText(JSON.stringify(root.history.slice(0, root.historyLimit), null, 2) + "\n")
  }

  function addClipboardEntry(entry) {
    var normalized = ClipboardHistory.normalizeEntry(entry)
    if (!normalized) return

    if (!root.historyLoaded) {
      root.pendingEntries = root.pendingEntries.concat([normalized])
      return
    }

    var previous = root.history
    var next = ClipboardHistory.addEntry(previous, normalized, root.historyLimit)
    root.history = next
    root.pruneRemovedImages(previous, next)
    root.saveHistory()
    if (root.opened) root.rebuildDisplay()
  }

  function inHistory(key) {
    return root.history.some(function(entry) { return ClipboardHistory.entryKey(entry) === key })
  }

  // Text goes over stdin as JSON so it stays out of argv and keeps its NUL bytes.
  function persistEntry(entry) {
    var isText = entry.type === "text"
    root.expectingPersistedKey = ClipboardHistory.entryKey(entry)
    persistProc.payload = isText ? JSON.stringify(entry.text) : ""
    persistProc.stdinEnabled = isText
    persistProc.command = isText ? [root.persistScript, "text"] : [root.persistScript, "image", entry.mime, entry.path]
    persistProc.running = true
  }

  function handleWatcherEmpty(source) {
    if (source === "text") root.textWatcherEmpty = true
    else if (source === "image") root.imageWatcherEmpty = true
    else return

    if ((textWatchProc.running && !root.textWatcherEmpty) ||
        (imageWatchProc.running && !root.imageWatcherEmpty)) {
      return
    }

    root.textWatcherEmpty = false
    root.imageWatcherEmpty = false

    // An entry deleted since it was copied is not brought back by its app closing,
    // and a restore cannot start while one is running, so it must not expect an echo.
    var entry = root.persistableEntry
    root.persistableEntry = null
    if (entry && !persistProc.running && root.inHistory(ClipboardHistory.entryKey(entry))) root.persistEntry(entry)
  }

  function addClipboardJson(line) {
    var raw = String(line || "").trim()
    if (!raw) return

    var parsed
    try { parsed = JSON.parse(raw) } catch (e) { return }
    if (!parsed || typeof parsed !== "object") return

    if (parsed.type === "empty") {
      root.handleWatcherEmpty(parsed.source)
      return
    }

    // A sensitive, blank or failed copy is not an entry, and leaves nothing to restore.
    var normalized = ClipboardHistory.normalizeEntry(parsed)
    if (!normalized) {
      root.persistableEntry = null
      return
    }

    var key = ClipboardHistory.entryKey(normalized)
    if (normalized.type === "text") root.textWatcherEmpty = false
    else if (normalized.type === "image") root.imageWatcherEmpty = false

    // Our own wl-copy comes back through the watchers: it must not re-arm, and an
    // entry deleted while its restore was in flight must not come back into history.
    var isPersistedEcho = key === root.expectingPersistedKey
    root.expectingPersistedKey = ""

    if (!isPersistedEcho) {
      root.persistableEntry = normalized
    } else if (!root.inHistory(key)) {
      root.pruneRemovedImages([normalized], root.history)
      return
    }

    root.addClipboardEntry(normalized)
  }

  function requestClearHistory() {
    if (root.history.length === 0) return
    clearConfirm.selectedIndex = 1
    root.clearConfirmOpen = true
  }

  function cancelClearHistory() {
    root.clearConfirmOpen = false
    root.disarmPointer()
    Qt.callLater(function() { search.forceActiveFocus() })
  }

  function confirmClearHistory() {
    var previous = root.history
    root.history = ClipboardHistory.clearHistory()
    root.pruneRemovedImages(previous, root.history)
    root.saveHistory()
    root.selectedIndex = 0
    root.cursorActive = false
    root.disarmPointer()
    root.clearConfirmOpen = false
    root.rebuildDisplay()
    Qt.callLater(function() { search.forceActiveFocus() })
  }

  function removeDisplayIndex(index) {
    if (index < 0 || index >= displayModel.count) return

    var row = displayModel.get(index)
    var previous = root.history
    root.history = ClipboardHistory.removeEntryAt(previous, row.historyIndex)
    root.pruneRemovedImages(previous, root.history)
    root.saveHistory()

    if (displayModel.count <= 1) {
      root.selectedIndex = 0
      root.cursorActive = false
    } else if (root.selectedIndex >= displayModel.count - 1) {
      root.selectedIndex = displayModel.count - 2
    }

    root.disarmPointer()
    root.rebuildDisplay(true)
  }

  function rebuildDisplay(preserveScroll) {
    var savedY = resultList.contentY
    var rows = ClipboardHistory.displayRows(root.history, root.filterText, root.kind ? root.historyLimit : 50, Commons.I18n.t, Commons.I18n.tn, Commons.I18n.formatNumber)

    displayModel.clear()
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (root.kind && row.entryType !== root.types[root.kind]) continue
      if (displayModel.count >= 50) break
      displayModel.append({
        entryType: row.entryType,
        fullText: row.fullText,
        previewText: row.previewText,
        previewImage: row.previewImage ? Util.fileUrl(row.previewImage) : "",
        path: row.path,
        mime: row.mime,
        historyIndex: row.index
      })
    }

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count === 0) return
      if (preserveScroll) Util.clampContentY(resultList, savedY)
      resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    })
  }

  // Preview text is composed imperatively, so rebuild it when the
  // language (and with it the string catalog) changes under an open panel.
  Connections {
    target: Commons.I18n
    function onStringsChanged() { if (root.opened) root.rebuildDisplay() }
  }

  function select(delta) {
    if (displayModel.count === 0) return
    root.disarmPointer()
    if (!cursorActive) {
      cursorActive = true
      selectedIndex = delta < 0 ? displayModel.count - 1 : 0
    } else {
      selectedIndex = (selectedIndex + delta + displayModel.count) % displayModel.count
    }
    resultList.positionViewAtIndex(selectedIndex, ListView.Contain)
  }

  function selectAbsolute(index) {
    if (displayModel.count === 0) return
    root.disarmPointer()
    root.cursorActive = true
    root.selectedIndex = Math.max(0, Math.min(index, displayModel.count - 1))
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  function setFilter(nextFilter) {
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.cursorActive = true
    root.disarmPointer()
    root.rebuildDisplay()
  }

  function disarmPointer() {
    pointerGate.reset()
  }

  function selectFromPointer(index, item, mouse) {
    if (!pointerGate.moved(item, mouse)) return
    root.cursorActive = true
    root.selectedIndex = index
  }

  function activateIndex(index) {
    if (index < 0 || index >= displayModel.count) return
    var row = displayModel.get(index)
    root.applySelected(row)
  }

  function copyIndex(index) {
    if (index < 0 || index >= displayModel.count) return
    var row = displayModel.get(index)
    root.copySelected(row)
  }

  function openIndex(index) {
    if (index < 0 || index >= displayModel.count) return
    var row = displayModel.get(index)
    root.openSelected(row)
  }

  function applySelected(row) {
    if (!row) return
    root.opened = false
    if (row.entryType === "image") {
      Quickshell.execDetached([Quickshell.env("HOME") + "/.config/omarchy/plugins/macdesk.clipboard/paste-selected", "image", row.mime, row.path])
    } else if (row.fullText) {
      Quickshell.execDetached([Quickshell.env("HOME") + "/.config/omarchy/plugins/macdesk.clipboard/paste-selected", "text", String(row.historyIndex)])
    }
  }

  function copySelected(row) {
    if (!row) return
    root.opened = false
    if (row.entryType === "image") {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-paste-file", "--copy-only", row.mime, row.path])
    } else if (row.fullText) {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-paste-text", "--copy-only", "--history-index", String(row.historyIndex)])
    }
  }

  function openSelected(row) {
    if (!row) return
    root.opened = false
    Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-open", "--history-index", String(row.historyIndex)])
  }

  Component.onCompleted: initProc.running = true

  ListModel { id: displayModel }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  // Sole writer: atomicWrites preserves the 0600 mode prepared by initProc,
  // and omitting watchChanges avoids re-reading and re-parsing history on our
  // own writes or unrelated changes under ~/.local/state/omarchy.
  FileView {
    id: historyFile
    path: root.historyReady ? root.historyPath : ""
    atomicWrites: true
    printErrors: false
    onLoaded: if (root.historyReady) root.loadHistory(text())
    onLoadFailed: if (root.historyReady) root.loadHistory("[]")
  }

  // Prepare the private history file at 0600, reap watchers left behind by a
  // previous shell instance, then load history and start our own watchers.
  // The pdeathsig on the watchers makes the kernel kill them whenever the
  // shell exits, however it exits, so no further lifecycle management.
  Process {
    id: initProc
    command: ["bash", "-c",
      "umask 077\n" +
      "file=$1; dir=$2; sweep=$3\n" +
      "mkdir -p -- \"$(dirname -- \"$file\")\" || true\n" +
      "if [[ -L $file ]]; then rm -f -- \"$file\"; fi\n" +
      "had_history=0\n" +
      "if [[ -f $file ]]; then chmod 600 -- \"$file\"; had_history=1; elif [[ ! -e $file ]]; then printf '[]\\n' >\"$file\"; fi\n" +
      "pkill -f 'wl-paste .*--watch .*/shell/plugins/clipboard/capture\\.sh' || true\n" +
      "if (( had_history )) && [[ -d $dir ]]; then \"$sweep\" \"$file\" \"$dir\" || true; fi\n",
      "omarchy-clipboard-init", root.historyPath, root.imageDir, root.sweepScript]
    onExited: {
      root.historyReady = true
      currentProc.running = true
      textWatchProc.running = true
      imageWatchProc.running = true
    }
  }

  Process {
    id: currentProc
    command: [root.captureScript]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.addClipboardJson(text)
    }
  }

  Process {
    id: textWatchProc
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--type", "text", "--watch", root.captureScript, "text"]
    onExited: {
      root.textWatcherEmpty = false
      watchRestartTimer.restart()
    }
    stdout: SplitParser {
      onRead: function(data) { root.addClipboardJson(data) }
    }
  }

  Process {
    id: imageWatchProc
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--type", "image/png", "--watch", root.captureScript, "image/png"]
    onExited: {
      root.imageWatcherEmpty = false
      watchRestartTimer.restart()
    }
    stdout: SplitParser {
      onRead: function(data) { root.addClipboardJson(data) }
    }
  }

  // Re-offers the dropped selection via persist.sh after the source app exits,
  // only when the live Wayland clipboard is still empty. A restore that was
  // skipped or failed has no echo to wait for.
  Process {
    id: persistProc
    property string payload: ""
    onStarted: {
      if (stdinEnabled) {
        write(payload)
        payload = ""
        stdinEnabled = false
      }
    }
    onExited: function(exitCode) { if (exitCode !== 0) root.expectingPersistedKey = "" }
  }

  // A watcher that dies takes clipboard history with it, silently: copying still
  // works, the picker still opens, and the old entries are all still there, so
  // nothing recorded until the next shell reload. Bring it back instead.
  Timer {
    id: watchRestartTimer
    interval: 1000
    repeat: false
    onTriggered: {
      if (!textWatchProc.running) textWatchProc.running = true
      if (!imageWatchProc.running) imageWatchProc.running = true
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-clipboard"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.close()
    }

    SurfaceShadow { anchors.fill: card; radius: root.cornerRadius; blur: 26; offset: Qt.vector2d(0, 5); color: Glass.shadow(root.light) }
    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      radius: root.cornerRadius
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.min(Math.round(panel.height * 0.202), panel.height - height - 12)
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        z: root.clearConfirmOpen ? 20 : 0


        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (!root.clearConfirmOpen && root.handlePopup(event)) { event.accepted = true; return }
          if (root.clearConfirmOpen) {
            if (clearConfirm.handleKey(event)) event.accepted = true
            return
          }

          if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.close()
            event.accepted = true
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
            event.accepted = true
          } else if (event.key === Qt.Key_Delete) {
            if (event.modifiers & Qt.ShiftModifier) root.requestClearHistory()
            else root.removeDisplayIndex(root.selectedIndex)
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            root.select(-1)
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            root.select(1)
            event.accepted = true
          } else if (event.key === Qt.Key_PageUp) {
            root.select(-6)
            event.accepted = true
          } else if (event.key === Qt.Key_PageDown) {
            root.select(6)
            event.accepted = true
          } else if (event.key === Qt.Key_Home) {
            root.selectAbsolute(0)
            event.accepted = true
          } else if (event.key === Qt.Key_End) {
            root.selectAbsolute(displayModel.count - 1)
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.cursorActive && (event.modifiers & Qt.AltModifier)) root.openIndex(root.selectedIndex)
            else if (root.cursorActive && (event.modifiers & Qt.ShiftModifier)) root.copyIndex(root.selectedIndex)
            else if (root.cursorActive) root.activateIndex(root.selectedIndex)
            else if (displayModel.count > 0) root.cursorActive = true
            event.accepted = true
          }
        }

        ConfirmDialog {
          id: clearConfirm

          anchors.fill: parent
          opened: root.clearConfirmOpen
          z: 10
          message: Commons.I18n.t("clipboard.deleteHistory")
          confirmText: Commons.I18n.t("common.delete")
          background: root.background
          foreground: root.foreground
          scrim: root.scrim
          selectedBackground: root.selectedBackground
          selectedText: root.selectedText
          fontFamily: root.fontFamily
          cornerRadius: root.cornerRadius
          onCanceled: root.cancelClearHistory()
          onConfirmed: root.confirmClearHistory()
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        Rectangle {
          width: parent.width
          height: root.headerHeight
          radius: root.cornerRadius
          color: "transparent"

          PanelActionButton {
            id: back
            anchors.verticalCenter: parent.verticalCenter
            size: 34; radius: 17; fontSize: 20
            tooltipText: Commons.I18n.t("common.back")
            iconSource: "data:image/svg+xml," + encodeURIComponent(
              '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><path d="M15 5L8 12L15 19" fill="none" stroke="' + root.foreground + '" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>')
            opacity: 0.7
            onClicked: root.close()
          }
          SuiteSearch {
            id: search
            anchors.left: back.right; anchors.leftMargin: 6
            anchors.right: typeButton.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            font.family: root.fontFamily; font.pixelSize: 20
            color: root.foreground
            keyHandler: keyCatcher
            readOnly: root.clearConfirmOpen || !!root.popup
            onTextChanged: if (text !== root.filterText) root.setFilter(text)
          }
          Text {
            anchors.fill: search; font: search.font
            text: root.zh ? "输入以筛选条目…" : "Filter clipboard history…"
            visible: !search.text && !search.preeditText
            color: root.foreground; opacity: 0.46; elide: Text.ElideRight
          }
          SuiteButton {
            id: typeButton
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            label: "☷  " + root.captions[root.kind] + "   ⌘P  ⌄"
            opacity: 0.78
            onClicked: root.showPopup("type")
          }
        }

        Item {
          width: parent.width
          height: parent.height - root.headerHeight - root.contentSpacing - 43

          Row {
            anchors.fill: parent
            spacing: 0

            Item {
              width: Math.round(parent.width * 0.385)
              height: parent.height
              clip: true

              ListView {
                id: resultList
                anchors.fill: parent
                anchors.rightMargin: root.contentMargin
                header: Text {
                  height: 22; leftPadding: 8
                  text: root.filterText ? (root.zh ? "搜索结果" : "Results") : (root.zh ? "最近" : "Recent")
                  visible: displayModel.count > 0
                  font.family: root.fontFamily; font.pixelSize: 11
                  color: root.foreground; opacity: 0.55
                }
                model: displayModel
                clip: true
                spacing: 0
                boundsBehavior: Flickable.StopAtBounds

                WheelHandler {
                  acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                  target: null
                  onWheel: function(event) { Util.wheelScroll(resultList, event, root.rowHeight * 3) }
                }

                delegate: Rectangle {
                  id: row
                  required property int index
                  required property string entryType
                  required property string previewText
                  required property string fullText
                  required property string previewImage

                  readonly property bool hasCursor: root.cursorActive && index === root.selectedIndex

                  width: ListView.view.width
                  height: root.rowHeight
                  radius: 10
                  color: hasCursor ? root.selectedBackground : "transparent"

                  HoverHandler { id: rowHover }

                  Row {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(12)
                    anchors.rightMargin: deleteButton.width + Style.space(14)
                    anchors.topMargin: Style.space(8)
                    anchors.bottomMargin: Style.space(8)
                    spacing: Style.space(10)

                    Rectangle {
                      visible: !row.previewImage
                      width: 22; height: 22; radius: 6
                      color: root.selectedBackground
                      Text {
                        anchors.centerIn: parent
                        font.pixelSize: 15
                        text: row.entryType === "file" ? "󰉋" : "󰈙"
                        color: root.foreground; opacity: 0.72
                      }
                    }
                    SizedImage {
                      visible: parent.parent.previewImage.length > 0
                      width: visible ? parent.height : 0
                      height: parent.height
                      url: parent.parent.previewImage
                      asynchronous: true
                      smooth: true
                    }

                    Text {
                      textFormat: Text.PlainText
                      width: parent.width - parent.height - parent.spacing
                      height: parent.height
                      text: parent.parent.previewText
                      color: parent.parent.hasCursor ? root.selectedText : root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: 14
                      opacity: parent.parent.entryType === "image" || parent.parent.entryType === "file" ? 0.72 : 1.0
                      elide: Text.ElideRight
                      wrapMode: Text.NoWrap
                      verticalAlignment: Text.AlignVCenter
                    }
                  }

                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: function(mouse) {
                      root.selectFromPointer(row.index, row, mouse)
                    }
                    onClicked: {
                      root.cursorActive = true
                      root.selectedIndex = row.index
                      root.activateIndex(row.index)
                    }
                  }

                  PanelActionButton {
                    id: deleteButton
                    visible: row.hasCursor && rowHover.hovered && !root.clearConfirmOpen
                    anchors.right: parent.right
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    iconText: "✕"
                    tooltipText: Commons.I18n.t("common.delete")
                    foreground: Util.alpha(root.selectedText, 0.55)
                    hoverColor: Commons.Color.urgent
                    fontFamily: root.fontFamily
                    fontSize: Style.font.body
                    onClicked: root.removeDisplayIndex(row.index)
                  }
                }
              }
            }

            Item {
              id: previewPane
              width: parent.width - Math.round(parent.width * 0.385)
              height: parent.height
              clip: true

              property var activeRow: displayModel.count > 0 && root.selectedIndex >= 0 && root.selectedIndex < displayModel.count ? displayModel.get(root.selectedIndex) : null
              readonly property bool hasPreviewImage: activeRow !== null && activeRow.previewImage.length > 0

              Rectangle {
                visible: displayModel.count > 0
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1 / Screen.devicePixelRatio
                color: Util.alpha(root.foreground, 0.20)
              }

              Flickable {
                id: previewFlick
                visible: previewPane.activeRow !== null && !previewPane.hasPreviewImage
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: info.top
                anchors.leftMargin: 14
                anchors.rightMargin: 6
                anchors.bottomMargin: Style.spacing.md
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: previewTextItem.implicitHeight

                WheelHandler {
                  acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                  target: null
                  onWheel: function(event) { Util.wheelScroll(previewFlick, event, Style.font.title * 4) }
                }

                Text {
                  id: previewTextItem
                  textFormat: Text.PlainText
                  width: previewFlick.width
                  text: previewPane.activeRow ? previewPane.activeRow.fullText : ""
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: 13
                  wrapMode: Text.WrapAnywhere
                  onTextChanged: previewFlick.contentY = 0
                }
              }

              SizedImage {
                visible: previewPane.hasPreviewImage
                anchors.fill: previewFlick
                url: previewPane.activeRow ? previewPane.activeRow.previewImage : ""
                verticalAlignment: Image.AlignTop
                asynchronous: true
                smooth: true
              }

              Column {
                id: info
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.right: parent.right; anchors.rightMargin: 5
                anchors.bottom: parent.bottom
                visible: previewPane.activeRow !== null && parent.height > 210
                height: visible ? implicitHeight : 0
                readonly property var entry: previewPane.activeRow
                readonly property string value: entry ? entry.fullText : ""
                readonly property var details: {
                  if (!entry) return []
                  let data = [[root.zh ? "种类" : "Type", root.captions[root.types.indexOf(entry.entryType)]]]
                  if (entry.entryType === "image") data.push(["MIME", entry.mime])
                  else {
                    data.push([root.zh ? "字符" : "Characters", Array.from(value).length])
                    data.push([root.zh ? "行数" : "Lines", value.split("\n").length])
                  }
                  return data
                }
                Text {
                  height: 24; text: root.zh ? "信息" : "Information"
                  font.family: root.fontFamily; font.pixelSize: 11
                  color: root.foreground; opacity: 0.6
                }
                Repeater {
                  model: info.details
                  delegate: Item {
                    required property var modelData
                    required property int index
                    width: info.width; height: 28
                    Rectangle { visible: index > 0; width: parent.width; height: 1 / Screen.devicePixelRatio; color: Util.alpha(root.foreground, 0.17) }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[0]; color: root.foreground; opacity: 0.56; font.pixelSize: 12 }
                    Text { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; text: modelData[1]; color: root.foreground; font.pixelSize: 12 }
                  }
                }
              }
            }
          }

          Column {
            anchors.centerIn: parent
            width: parent.width - 2 * root.contentMargin
            spacing: Style.space(8)
            visible: displayModel.count === 0

            Text {
              text: "󰅌"
              color: root.selectedText
              opacity: 0.8
              font.family: root.fontFamily
              font.pixelSize: Style.font.displayLarge
              horizontalAlignment: Text.AlignHCenter
              anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
              textFormat: Text.PlainText
              text: root.history.length === 0 ? Commons.I18n.t("clipboard.empty") : Commons.I18n.t("common.noMatchesFor").arg(root.filterText)
              color: root.foreground
              opacity: 0.7
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              horizontalAlignment: Text.AlignHCenter
              width: parent.width
              elide: Text.ElideRight
            }
          }
        }
      }
      PanelActionButton {
        anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 9
        size: 34; radius: 17; iconText: "󰆴"; fontSize: 16
        visible: root.history.length > 0
        tooltipText: Commons.I18n.t("clipboard.clearHistory")
        foreground: Util.alpha(root.foreground, 0.55)
        hoverColor: Commons.Color.urgent
        onClicked: root.requestClearHistory()
      }
      Rectangle {
        visible: displayModel.count > 0
        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 9
        width: actions.width + 6; height: 36; radius: look.nativeMode ? look.radius : 18
        color: Util.alpha(root.foreground, 0.035)
        Row {
          id: actions; anchors.centerIn: parent
          SuiteButton { label: (root.zh ? "粘贴" : "Paste") + "  ↵"; onClicked: root.activateIndex(root.selectedIndex) }
          SuiteButton { label: (root.zh ? "操作" : "Actions") + "  ⌘K"; onClicked: root.showPopup("actions") }
        }
      }
      MouseArea {
        anchors.fill: parent; visible: !!root.popup; z: 5
        onClicked: root.popup = ""
        onWheel: function(wheel) { wheel.accepted = true }
        SurfaceShadow { anchors.fill: menuCard; radius: look.nativeMode ? look.radius : 15; blur: 16 }
        Rectangle {
          id: menuCard
          anchors.right: parent.right; anchors.rightMargin: 10
          y: root.pickingType ? 47 : parent.height - height - 50
          width: 188; height: 140; radius: look.nativeMode ? look.radius : 15
          color: look.nativeMode ? look.surface : root.light ? "white" : "#39393b"
          border.width: 1; border.color: Util.alpha(root.foreground, 0.08)
          Column {
            anchors.centerIn: parent
            Repeater {
              model: root.choices
              delegate: Rectangle {
                required property int index
                required property string modelData
                width: 176; height: 32; radius: look.nativeMode ? look.radius : 9
                color: root.menuIndex === index ? root.selectedBackground : "transparent"
                Text {
                  anchors.left: parent.left; anchors.leftMargin: 12
                  anchors.verticalCenter: parent.verticalCenter
                  font.family: root.fontFamily; font.pixelSize: 13
                  color: !root.pickingType && index === 3 ? Commons.Color.urgent : root.foreground
                  text: modelData
                }
                Text {
                  anchors.right: parent.right; anchors.rightMargin: 12
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.foreground; opacity: 0.65; font.pixelSize: 13
                  text: root.pickingType ? (root.kind === index ? "✓" : "") : ["↵", "⇧↵", "⌥↵", "Del"][index]
                }
                MouseArea {
                  anchors.fill: parent; hoverEnabled: true
                  onPositionChanged: root.menuIndex = index
                  onClicked: root.choose(index)
                }
              }
            }
          }
        }
      }
    }
  }
}
