import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons

QtObject {
  readonly property WatchedFile preference: WatchedFile {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy-setup/desktop-style"
  }
  readonly property bool nativeMode: preference.text.trim() === "omarchy"
  readonly property color surface: Qt.alpha(Commons.Color.menu.background, 1)
  readonly property color ink: Commons.Color.menu.text
  readonly property color accent: Commons.Color.accent
  readonly property color selection: Qt.alpha(accent, 0.16)
  readonly property color edge: Qt.alpha(Commons.Color.menu.border, 0.68)
  readonly property int radius: Style.cornerRadius
  readonly property string family: Style.font.family
  readonly property string command: Quickshell.env("HOME") + "/.local/bin/omarchy-style"
  function toggle() { Quickshell.execDetached([command, "toggle"]) }
}
