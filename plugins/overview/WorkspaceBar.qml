import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
    id: root
    moduleName: "macdesk.overview"
    readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)
    implicitWidth: grid.implicitWidth + trailingGap
    implicitHeight: grid.implicitHeight
    DesktopModel { id: spaces; screen: root.QsWindow.window?.screen ?? null }
    property string mode: "dwindle"
    readonly property string glyph: mode === "floating" ? "󰔶" : mode === "scrolling" ? "󰝥" : "󱓻"
    property bool queued: false
    function refresh() {
        if (readMode.running) { queued = true; return }
        readMode.workspaceId = spaces.activeId
        readMode.command = ["omarchy-hyprland-workspace-layout-current", String(spaces.activeId)]
        readMode.running = true
    }
    Component.onCompleted: refresh()
    Connections {
        target: spaces
        function onActiveIdChanged() { root.refresh() }
    }
    ShellIpc {
        target: "omarchy.workspaces"
        function refresh(): void { root.broadcast("refresh") }
    }
    Process {
        id: readMode
        property int workspaceId
        stdout: StdioCollector {
            onStreamFinished: if (readMode.workspaceId === spaces.activeId && text.trim()) root.mode = text.trim()
        }
        onExited: {
            if (!root.queued) return
            root.queued = false
            Qt.callLater(root.refresh)
        }
    }
    property real remainder: 0
    function focusDesktop(id) {
        if (id > 0) Hyprland.dispatch("hl.dsp.focus({ workspace = '" + id + "' })")
    }
    GridLayout {
        id: grid
        anchors.fill: parent
        anchors.rightMargin: root.trailingGap
        columns: root.vertical ? 1 : spaces.ids.length
        columnSpacing: root.vertical ? 0 : Style.space(1)
        rowSpacing: root.vertical ? Style.space(2) : 0
        Repeater {
            model: spaces.ids
            WidgetButton {
                required property int modelData
                required property int index
                readonly property bool selected: spaces.activeId === modelData
                readonly property var workspace: Hyprland.workspaces.values.find(w => w.id === modelData)
                bar: root.bar
                text: selected ? root.glyph : spaces.label(modelData)
                opacity: selected || (workspace?.toplevels.values.length ?? 0) > 0 ? 1 : 0.5
                horizontalMargin: 6
                verticalPadding: 6
                fixedWidth: root.vertical ? root.barSize : Style.space(20)
                fixedHeight: root.barSize
                onPressed: {
                    if (!selected) { root.focusDesktop(modelData); return }
                    const toggle = "omarchy-hyprland-workspace-layout-toggle"
                    if (spaces.monitor && !spaces.monitor.focused)
                        root.bar.run("hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({monitor='" + spaces.monitor.name + "'})") + " >/dev/null && " + toggle)
                    else root.bar.run(toggle)
                }
                onWheelMoved: function(delta) {
                    const wheel = Util.wheelSteps(root.remainder, delta)
                    root.remainder = wheel.remainder
                    const from = spaces.ids.indexOf(spaces.activeId)
                    if (from >= 0 && wheel.steps)
                        root.focusDesktop(spaces.ids[Util.clamp(from-wheel.steps, 0, spaces.ids.length-1)])
                }
            }
        }
    }
}
