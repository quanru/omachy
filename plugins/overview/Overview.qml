import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Loader {
    id: host
    active: false
    property DesktopModel model: DesktopModel {
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    }
    property IpcHandler navigation: IpcHandler {
        target: "macdesk.spaces"
        function order(): string { return host.model.ids.join(",") }
        function step(delta: int): void {
            const ids = host.model.ids
            const i = ids.indexOf(host.model.activeId)
            if (i >= 0 && ids[i+delta]) Hyprland.dispatch("hl.dsp.focus({workspace='" + ids[i+delta] + "'})")
        }
    }
    readonly property bool opened: active
    function ping() { return "ok" }
    function open(payload) { active = true }
    function close() { if (item && !item.dragged) item.dismiss("") }
    // Destroy screencopy streams and stale workspace IDs on every dismissal.
    sourceComponent: Component {
        Scene { onFinished: host.active = false }
    }
}
