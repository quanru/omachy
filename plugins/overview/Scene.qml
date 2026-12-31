import QtQuick
import "Glass.js" as Glass
import QtQuick.Effects
import qs.Commons as Commons
import Quickshell.Widgets
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    signal finished()
    id: root
  DesktopLook { id: look }
    readonly property bool light: Commons.Color.menu.background.hslLightness > 0.5
    AuroraIcons { id: icons }
    FileView {
        id: language
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/language"
        printErrors: false
    }
    readonly property bool chinese: (language.text().trim() || Qt.locale().name).startsWith("zh")
    property var windows: []
    // Keep live screencopy delegates alive when only workspace assignments change.
    property var placements: ({})
    function updateClients(next) {
        const byAddress = {}
        for (const w of next) byAddress[w.address] = w
        placements = byAddress
        if (!move.running) pendingAddress = ""
        if (windows.length !== next.length || windows.some(w => !byAddress[w.address]))
            windows = next
    }
    property int targetDesktop: 0
    DesktopModel { id: modelState; screen: panel.screen }
    readonly property var monitor: modelState.monitor
    readonly property int activeId: modelState.activeId
    readonly property var desktops: modelState.ids.map(id => ({id, name: modelState.label(id)}))
    readonly property var localIds: modelState.ids.filter(id => modelState.local(id))
    function closeSpace(id) {
        const i = localIds.indexOf(id)
        if (i < 0 || localIds.length < 2 || move.running || remove.running || closing || dragged) return
        const dest = localIds[i === 0 ? 1 : i-1]
        remove.sourceId = id
        remove.destinationId = dest
        // Re-read the compositor's windows at click time. Never close a client.
        remove.command = ["hyprctl", "repl",
            "local src,dst=" + id + "," + dest + "; " +
            "local current=hl.get_active_workspace(); " +
            "if current and current.id==src then hl.dispatch(hl.dsp.focus({workspace=tostring(dst)})) end; " +
            "for _,w in ipairs(hl.get_windows({mapped=true})) do " +
            "if w.workspace and w.workspace.id==src then " +
            "hl.dispatch(hl.dsp.window.move({window=w,workspace=tostring(dst),follow=false})) end end; " +
            "return 'moved'"]
        remove.running = true
    }
    Process {
        id: remove
        property int sourceId
        property int destinationId
        stdout: StdioCollector { id: result }
        onExited: function(code) {
            if (code === 0 && result.text.trim() === "moved")
                modelState.forget(sourceId, destinationId)
            Hyprland.refreshWorkspaces()
            refresh.restart()
        }
    }
    readonly property var currentWindows: windows.filter(w => {
        const placement = placements[w.address] ?? w
        return (placement.workspace.id === activeId && w.address !== pendingAddress) || placement.pinned
    })
    readonly property int extraId: modelState.nextId
    property var dragged: null
    property int dropId: 0
    property string pendingAddress: ""
    function track(card, x, y, origin) {
        if (!dragged) {
            if (landing.running || pendingAddress) return
            const preview = card.preview
            const start = preview.mapToItem(panel.contentItem, 0, 0)
            ghost.start = start
            ghost.width = preview.width
            ghost.height = preview.height
            ghost.grab = Qt.point(origin.x - start.x, origin.y - start.y)
            ghost.progress = 0
            ghost.factor = 1
            ghost.dropping = false
            dragged = card
            snapshot.scheduleUpdate()
        }
        ghost.pointer = Qt.point(x, y)
        // Include half the gap so the preview doesn't grow between thumbnails.
        let hit = 0
        if (y >= 0 && y < spaces.height) {
            if (addSpace.visible && x >= addSpace.x) hit = extraId
            else for (let i = 0; i < targets.count; ++i) {
                const target = targets.itemAt(i)
                if (!target) continue
                const pt = target.mapFromItem(panel.contentItem, x, y)
                if (pt.x >= -14 && pt.x < target.width + 14) {
                    hit = target.modelData.id
                    break
                }
            }
        }
        dropId = hit
        const compact = Math.min(0.72, 184 / ghost.width, 110 / ghost.height)
        const approach = Math.max(0, Math.min(1, (spaces.height + 110 - y) / 110))
        ghost.factor = 0.72 + (compact - 0.72) * approach
    }
    function endDrag(commit) {
        if (!dragged || landing.running) return
        const win = placements[dragged.modelData.address]
        const id = dropId
        const valid = commit && win && id > 0 && id !== win.workspace.id && !closing
            && !move.running && !remove.running && /^0x[0-9a-f]+$/i.test(win.address) && Number.isInteger(id)
        ghost.dropping = !!valid
        ghost.from = Qt.point(ghost.x, ghost.y)
        ghost.fromScale = ghost.scale
        landing.start()
        if (!valid) return
        pendingAddress = win.address
        if (id === extraId) modelState.keep(id)
        move.command = ["hyprctl", "eval",
            "local w=hl.get_window('address:" + win.address + "'); " +
            "if w and w.workspace and w.workspace.id==" + win.workspace.id +
            " then hl.dispatch(hl.dsp.window.move({window=w,workspace='" + id + "',follow=false})) end"]
        move.running = true
    }
    Process {
        id: move
        onExited: {
            Hyprland.refreshWorkspaces()
            refresh.restart()
        }
    }
    Timer { id: refresh; interval: 25; onTriggered: clients.running = true }
    function iconFor(app) {
        const id = app === "chromium-browser" ? "browseros-neo" : app
        const entry = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id)
        const icon = entry?.icon || id
        return icons.resolve(id, icon)
    }
    property real reveal: 0
    property bool closing: false
    property string destination: ""
    function dismiss(address) {
        if (closing) return
        closing = true
        destination = address
        enter.stop()
        leave.start()
    }
    function finish() {
        panel.visible = false
        const address = destination
        if (targetDesktop > 0)
            Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({workspace='" + targetDesktop + "'}))"])
        if (address) {
            Quickshell.execDetached(["hyprctl", "eval",
                "local w = hl.get_window('address:" + address + "'); " +
                "if w and w.workspace then " +
                "if not w.workspace.special then hl.dispatch(hl.dsp.focus({workspace=tostring(w.workspace.id)})) end; " +
                "hl.dispatch(hl.dsp.focus({window=w})); " +
                "if w.floating then hl.dispatch(hl.dsp.window.bring_to_top()) end end"])
        }
        root.finished()
    }
    NumberAnimation {
        id: enter
        target: root; property: "reveal"; to: 1; duration: 165
        easing.type: Easing.OutCubic
    }
    SequentialAnimation {
        id: leave
        NumberAnimation { target: root; property: "reveal"; to: 0; duration: 125; easing.type: Easing.InQuad }
        ScriptAction { script: root.finish() }
    }
    Process {
        id: clients
        running: true
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            // The pinned Typeless recorder is a transparent overlay on every desktop.
            onStreamFinished: root.updateClients(JSON.parse(text).filter(w =>
                w.mapped && !(w.class === "Typeless" && w.title === "Status")))
        }
    }
    PanelWindow {
        id: panel
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "corner-window-overview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "transparent"
        Component.onCompleted: enter.start()
        // Tint the blurred desktop with a soft wallpaper so the active window
        // does not compete with its preview. Thumbnails load their own sharp copy.
        Image {
            id: wallpaper
            anchors.fill: parent
            source: "file://" + (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/current/background"
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: look.nativeMode ? 1440 : 480
            smooth: true
            opacity: (look.nativeMode ? 1 : 0.87) * root.reveal
        }
        Rectangle {
            anchors.fill: parent
            color: root.light ? "#26364c" : "#101421"
            opacity: (wallpaper.status === Image.Ready ? 0.16 : 0.42) * root.reveal
        }
        MouseArea { anchors.fill: parent; onClicked: root.dismiss("") }
        Rectangle {
            id: spaces
            width: parent.width
            height: Math.min(170, parent.height * 0.16)
            color: (look.nativeMode ? look.surface : Glass.shelf(root.light))
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: (look.nativeMode ? look.edge : Glass.rim(root.light)) }
            Item {
                id: addSpace
                visible: root.extraId > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(90, parent.width * 0.075); height: parent.height
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 8; height: width * 0.68
                    radius: 8
                    color: root.dropId === root.extraId ? "#773499ff" : "#33ffffff"
                    opacity: root.dragged || plusMouse.containsMouse ? 1 : 0
                }
                Text { anchors.centerIn: parent; text: "+"; color: root.light ? "#262931" : "#f2f4fa"; font.pixelSize: 36 }
                MouseArea {
                    id: plusMouse; anchors.fill: parent; hoverEnabled: true
                    onClicked: if (!remove.running && !move.running) modelState.keep(root.extraId)
                }
            }
            opacity: root.reveal
            y: -height * (1 - root.reveal)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                spacing: 28
                Repeater {
                    id: targets
                    model: root.desktops
                    delegate: Item {
                        id: desktop
                        required property var modelData
                        readonly property bool selected: root.activeId === modelData.id
                        readonly property bool targeted: root.dropId === modelData.id && !selected
                        z: pick.moving ? 5 : 0
                        transform: Translate { x: pick.moving ? pick.offset : 0 }
                        scale: pick.moving ? 1.04 : targeted ? 1.055 : 1
                        Behavior on scale { NumberAnimation { duration: 115; easing.type: Easing.OutCubic } }
                        width: Math.max(10, Math.min(160, (spaces.height-47)*1.77,(spaces.width-2*addSpace.width)/root.desktops.length-28))
                        height: width * 0.5625 + 26
                        Rectangle {
                            anchors.fill: miniature; anchors.margins: -4
                            radius: 10; color: "transparent"
                            border.width: 3
                            border.color: desktop.targeted ? "#097dff" : desktop.selected ? (look.nativeMode ? look.accent : "#338aff") : (pick.containsMouse ? "white" : "transparent")
                        }
                        ClippingRectangle {
                            id: miniature
                            width: parent.width; height: width * 0.5625
                            radius: 7; color: "#444856"
                            Image { anchors.fill: parent; source: wallpaper.source; fillMode: Image.PreserveAspectCrop; sourceSize.width: 380 }
                            Repeater {
                                model: root.windows
                                delegate: ShaderEffectSource {
                                    required property var modelData
                                    required property int index
                                    readonly property var placement: root.placements[modelData.address] ?? modelData
                                    visible: placement.workspace.id === desktop.modelData.id || placement.pinned
                                    sourceItem: visible && cards.count > index ? cards.itemAt(index)?.preview ?? null : null
                                    live: true
                                    onSourceItemChanged: scheduleUpdate()
                                    width: miniature.width * placement.size[0] / panel.width
                                    height: miniature.height * placement.size[1] / panel.height
                                    x: miniature.width * (placement.at[0] - (root.monitor?.x ?? 0)) / panel.width
                                    y: miniature.height * (placement.at[1] - (root.monitor?.y ?? 0)) / panel.height
                                    z: 10000-placement.focusHistoryID
                                    textureSize: Qt.size(320,180)
                                }
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
                            text: (root.chinese ? "桌面 " : "Desktop ") + desktop.modelData.name
                            font.family: look.nativeMode ? look.family : Qt.application.font.family; color: look.nativeMode ? look.ink : root.light ? "#111822" : "#fafafa"; font.pixelSize: 13; font.weight: Font.Medium
                        }
                        MouseArea {
                            id: pick; anchors.fill: parent; hoverEnabled: true
                            property real startX
                            property real offset: 0
                            property bool moving: false
                            preventStealing: true
                            onPressed: event => {
                                startX = mapToItem(spaces, event.x, event.y).x
                                offset = 0
                            }
                            onPositionChanged: event => {
                                if (!pressed || !modelState.local(desktop.modelData.id) || remove.running || move.running) return
                                offset = mapToItem(spaces, event.x, event.y).x - startX
                                if (Math.abs(offset) >= 7) moving = true
                            }
                            onCanceled: moving = false
                            onReleased: event => {
                                const wasMoving = moving
                                moving = false
                                if (!wasMoving) {
                                    if (containsMouse) { root.targetDesktop = desktop.modelData.id; root.dismiss("") }
                                    return
                                }
                                const i = root.localIds.indexOf(desktop.modelData.id)
                                const to = Math.max(0, Math.min(root.localIds.length-1, i + Math.round(offset / (desktop.width + 28))))
                                modelState.reorder(desktop.modelData.id, root.localIds[to])
                            }
                        }
                        HoverHandler { id: hover }
                        Rectangle {
                            visible: !root.dragged && modelState.local(desktop.modelData.id) && root.localIds.length > 1
                            opacity: hover.hovered || pick.containsMouse || closeMouse.containsMouse ? 1 : 0.72
                            Behavior on opacity { NumberAnimation { duration: 90 } }
                            x: -8; y: -8; width: 22; height: 22; radius: 11
                            color: closeMouse.containsMouse ? "#444850" : "#727780"
                            Text { anchors.centerIn: parent; text: "×"; color: "white"; font.pixelSize: 17 }
                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.closeSpace(desktop.modelData.id)
                            }
                        }
                    }
                }
            }
        }
        Item {
            id: grid
            opacity: root.reveal
            scale: 0.97 + 0.03 * root.reveal
            anchors.horizontalCenter: parent.horizontalCenter
            y: spaces.height + (parent.height - spaces.height - height)/2
            width: parent.width * 0.90
            height: (parent.height - spaces.height) * 0.91
            readonly property int columns: Math.max(1, Math.ceil(Math.sqrt(root.currentWindows.length * width / Math.max(1, height) / 1.82) - 0.16))
            readonly property int rows: Math.max(1, Math.ceil(root.currentWindows.length / columns))
            readonly property real gap: Math.min(26, width / columns * 0.08, height / rows * 0.1)
            // Fit the widest row, then use one image height across all rows.
            readonly property var layout: {
                const ratios = root.currentWindows.map(w => {
                    const size = root.placements[w.address]?.size ?? w.size
                    return Math.max(1, size[0]) / Math.max(1, size[1])
                })
                let common = Math.max(1, slotHeight - gap - 48)
                const groups = []
                for (let start = 0; start < ratios.length; start += columns) {
                    const row = ratios.slice(start, start + columns)
                    const available = width - (row.length - 1) * gap - row.length * 8
                    const sum = row.reduce((a,b) => a + b, 0)
                    common = Math.min(common, Math.max(1, available / sum))
                    groups.push({row, sum})
                }
                const slots = []
                for (const group of groups) {
                    let left = (width - group.sum * common - group.row.length * 8 - (group.row.length - 1) * gap) / 2
                    for (const ratio of group.row) {
                        const span = ratio * common + 8
                        slots.push({left, span})
                        left += span + gap
                    }
                }
                return {common, slots}
            }
            readonly property real slotHeight: (height + gap) / rows
            focus: true
            Keys.onEscapePressed: { if (root.dragged) root.endDrag(false); else root.dismiss("") }
            Repeater {
                id: cards
                model: root.windows
                Item {
                    id: card
                    readonly property int position: root.currentWindows.findIndex(w => w.address === modelData.address)
                    visible: position >= 0
                    opacity: root.dragged === card ? 0 : 1
                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    readonly property alias preview: liveView
                    required property var modelData
                    required property int index
                    readonly property int row: Math.floor(position / grid.columns)
                    readonly property var slot: grid.layout.slots[position]
                    width: slot ? slot.span : Math.min(480, modelData.size[0])
                    height: grid.slotHeight - grid.gap
                    x: slot ? slot.left : 0
                    y: row * grid.slotHeight
                    readonly property real previewHeight: Math.max(1, height - 48)
                    SurfaceShadow {
                        anchors.fill: frame; radius: look.nativeMode ? look.radius : 12; blur: 26
                        offset: Qt.vector2d(0, 9); color: "#550d1423"
                    }
                    Rectangle {
                        id: frame
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: (card.previewHeight - height) / 2 + 4
                        readonly property real ratio: liveView.sourceSize.height > 0 && liveView.sourceSize.width > 0
                            ? liveView.sourceSize.width / liveView.sourceSize.height
                            : card.modelData.size[0] / Math.max(1, card.modelData.size[1])
                        width: Math.max(1, Math.min(card.width, (height - 8) * ratio + 8))
                        height: card.visible ? grid.layout.common + 8 : card.width / Math.max(0.1, ratio)
                        Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        radius: look.nativeMode ? look.radius : 12
                        color: "#30212a3a"
                        border.color: look.nativeMode ? (pointer.containsMouse ? look.accent : look.edge) : pointer.containsMouse ? "#3497ff" : "#60ffffff"
                        border.width: pointer.containsMouse ? 4 : 1
                        ClippingRectangle {
                            anchors.fill: parent; anchors.margins: 4; radius: look.nativeMode ? look.radius : 8; color: "transparent"
                            ScreencopyView {
                            id: liveView
                            anchors.centerIn: parent
                            captureSource: {
                                // Match the compositor handle, including identical Electron windows.
                                const address = card.modelData.address.replace(/^0x/i, "").toLowerCase()
                                return ToplevelManager.toplevels.values.find(t =>
                                    t.HyprlandToplevel.address.toLowerCase() === address) ?? null
                            }
                            paintCursor: false
                            readonly property real fit: Math.min((frame.width - 8) / Math.max(1,sourceSize.width), (frame.height - 8) / Math.max(1,sourceSize.height))
                            width: Math.max(1, sourceSize.width * fit)
                            height: Math.max(1, sourceSize.height * fit)
                        }
                        }
                    }
                    RoundedAppIcon {
                        id: emblem
                        anchors.centerIn: frame
                        anchors.verticalCenterOffset: frame.height/2
                        width: Math.min(52, card.width * 0.4, frame.height * 0.45)
                        height: width; mipmap: true; fillMode: Image.PreserveAspectFit
                        source: root.iconFor(card.modelData.class)
                    }
                    Rectangle {
                        id: caption
                        anchors.centerIn: frame
                        width: Math.min(card.width, label.implicitWidth + 28)
                        height: label.implicitHeight + 12
                        radius: look.nativeMode ? look.radius : height / 2; color: look.nativeMode ? look.surface : "#e6ffffff"
                        opacity: pointer.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 95 } }
                        Text {
                            id: label
                            anchors.centerIn: parent
                            width: Math.max(1, parent.width - 24)
                            textFormat: Text.PlainText
                            text: card.modelData.title || card.modelData.class
                            color: look.nativeMode ? look.ink : "#172235"; font.family: look.nativeMode ? look.family : "Noto Sans"; font.pixelSize: 14; font.weight: Font.Medium
                            elide: Text.ElideMiddle
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                    MouseArea {
                        id: pointer
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: frame.y
                        width: Math.max(frame.width, caption.width)
                        height: frame.height + emblem.height/2
                        hoverEnabled: true
                        property point origin
                        property bool moved: false
                        preventStealing: true
                        onPressed: event => {
                            origin = mapToItem(panel.contentItem, event.x, event.y)
                            moved = false
                        }
                        onPositionChanged: event => {
                            if (!pressed || root.closing || move.running || remove.running || landing.running || root.pendingAddress) return
                            const pt = mapToItem(panel.contentItem, event.x, event.y)
                            if (!moved && Math.hypot(pt.x-origin.x, pt.y-origin.y) < 5) return
                            if (moved && !root.dragged) return
                            moved = true
                            root.track(card, pt.x, pt.y, origin)
                        }
                        onCanceled: root.endDrag(false)
                        onReleased: event => {
                            if (!moved || root.dragged !== card || landing.running) return
                            const pt = mapToItem(panel.contentItem, event.x, event.y)
                            root.track(card, pt.x, pt.y, origin)
                            root.endDrag(true)
                        }
                        onClicked: {
                            if (moved) return
                            const address = card.modelData.address
                            if (!/^0x[0-9a-f]+$/i.test(address)) return
                            root.dismiss(address)
                        }
                    }
                }
            }
        }
        // Reuse one texture for the entire drag. Only scale is eased, never the pointer.
        Item {
            id: ghost
            visible: !!root.dragged
            transformOrigin: Item.TopLeft
            property point start
            property point grab
            property point pointer
            property point from
            property real fromScale: 1
            property real factor: 1
            property real progress: 0
            property bool dropping: false
            Behavior on factor {
                enabled: ghost.visible && !landing.running
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
            readonly property var target: root.desktops.findIndex(d => d.id === root.dropId)
            readonly property var tile: target >= 0 && target < targets.count ? targets.itemAt(target) : null
            readonly property real finalScale: !dropping ? 1 : tile
                ? Math.min(tile.width / width, tile.width * 0.5625 / height) : Math.min(1, 72 / width)
            readonly property point destination: {
                if (!dropping) return start
                const center = tile ? tile.mapToItem(panel.contentItem, tile.width / 2, tile.width * 0.28125)
                    : Qt.point(addSpace.x + addSpace.width / 2, spaces.height / 2)
                return Qt.point(center.x - width * finalScale / 2, center.y - height * finalScale / 2)
            }
            scale: landing.running ? fromScale + (finalScale - fromScale) * progress : factor
            x: landing.running ? from.x + (destination.x - from.x) * progress : pointer.x - grab.x * scale
            y: landing.running ? from.y + (destination.y - from.y) * progress : pointer.y - grab.y * scale
            opacity: dropping ? 1 - Math.pow(progress, 5) : 1
            SurfaceShadow {
                anchors.fill: parent; radius: 10; blur: 25
                offset: Qt.vector2d(0, 8); color: "#65081120"
            }
            ShaderEffectSource {
                id: snapshot
                anchors.fill: parent
                sourceItem: root.dragged?.preview ?? null
                live: false
                smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(ghost.width)), Math.max(1, Math.round(ghost.height)))
            }
            NumberAnimation {
                id: landing
                target: ghost; property: "progress"; to: 1
                duration: ghost.dropping ? 185 : 225
                easing.type: Easing.OutCubic
                onFinished: {
                    root.dragged = null
                    root.dropId = 0
                    ghost.dropping = false
                }
            }
        }
        Text { anchors.centerIn: parent; opacity: root.reveal; visible: root.currentWindows.length === 0; text: root.chinese ? "没有打开的窗口" : "No open windows"; color: "white" }
    }
}
