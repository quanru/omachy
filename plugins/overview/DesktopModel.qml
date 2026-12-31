import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Item {
    id: root
    visible: false
    required property var screen
    readonly property var monitor: Hyprland.monitorFor(screen) ?? Hyprland.focusedMonitor
    readonly property int activeId: monitor?.activeWorkspace?.id ?? Hyprland.focusedWorkspace?.id ?? 1
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/"
    FileView {
        id: blocks
        path: root.stateDir + "workspaces"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }
    readonly property int base: {
        const record = blocks.text().split("\n").map(line => line.split("\t"))
            .find(fields => fields.length >= 3 && fields[1] && fields[1] === root.monitor?.name)
        return record ? Number(record[0]) * 10 : Math.max(0, Math.floor((activeId - 1) / 10) * 10)
    }
    // Hyprland removes empty workspaces on leave. Remember only explicitly kept slots.
    FileView {
        id: saved
        path: root.stateDir + "overview-" + root.base + ".json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }
    function local(id) { return id > base && id <= base + 10 }
    readonly property var slotsKept: {
        try {
            const list = JSON.parse(saved.text())
            const valid = list.filter(id => Number.isInteger(id) && local(id))
            if (valid.length) return valid
        } catch (_) {}
        return [1,2,3,4].map(n => base+n)
    }
    readonly property var ids: {
        const own = new Set(slotsKept)
        const guests = new Set()
        for (const w of Hyprland.workspaces.values) {
            if (w.id <= 0) continue
            if (local(w.id)) own.add(w.id)
            else if (w.monitor?.name === monitor?.name) guests.add(w.id)
        }
        return Array.from(own).concat(Array.from(guests).sort((a,b) => a-b))
    }
    readonly property int nextId: {
        for (let i = base+1; i <= base+10; ++i)
            if (!ids.includes(i)) return i
        return 0
    }
    function label(id) { return String(local(id) ? ids.indexOf(id)+1 : id) }
    function reorder(id, destination) {
        const order = ids.filter(local)
        const from = order.indexOf(id), to = order.indexOf(destination)
        if (from < 0 || to < 0 || from === to) return
        order.splice(from, 1)
        order.splice(to, 0, id)
        saved.setText(JSON.stringify(order))
    }
    function keep(id) {
        if (local(id) && !slotsKept.includes(id))
            saved.setText(JSON.stringify(slotsKept.concat([id])))
    }
    function forget(id, neighbor) {
        const rest = slotsKept.filter(n => n !== id)
        if (!rest.includes(neighbor)) rest.push(neighbor)
        saved.setText(JSON.stringify(rest))
    }
}
