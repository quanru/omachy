import QtQuick
import "Glass.js" as Glass
import QtQuick.Effects
import qs.Commons as Commons
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
Item {
    readonly property bool opened: shown
    function ping() { return "ok" }
    function open(payload) {}
    function close() { shown = false; selected = -1 }
    id: root
    DesktopLook { id: look }
    readonly property color accent: "#b45b43"
    readonly property bool light: Commons.Color.menu.background.hslLightness > 0.5
    AuroraIcons { id: icons }
    property var apps: []
    property string lastEntries: ""
    property int selected: -1
    property string lastUpdate: ""
    property bool shown: false
    // The submap changes synchronously with the binding. IPC may arrive
    // after release, especially on the first invocation after login.
    property bool switching: false
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "submap") return
            root.switching = event.data === "app-initials"
            if (!root.switching) root.close()
        }
    }
    IpcHandler {
        target: "macdesk.switcher"
        function indexOfApp(app: string): int { return root.selected < 0 ? -1 : root.apps.findIndex(row => row.split("\t")[0] === app) }
        function status(): string { return root.selected + "/" + (root.selected < 0 ? 0 : root.apps.length) }
        function update(sequence: string, position: int, entries: string): void {
            if (sequence <= root.lastUpdate) return
            root.lastUpdate = sequence
            if (!position || !root.switching) {
                root.close()
                return
            }
            root.selected = position - 1
            if (entries !== root.lastEntries) {
                root.lastEntries = entries
                root.apps = entries.split("\n")
            }
            strip.forceLayout()
            strip.revealSelection()
            root.shown = true
        }
    }
    PanelWindow {
        id: panel
        visible: root.shown
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "mac-app-switcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        readonly property int frameWidth: Math.min((screen?.width ?? 1200) - 80, root.apps.length * 112 + (look.nativeMode ? 24 : 40))
        implicitWidth: frameWidth + 48
        implicitHeight: look.nativeMode ? 188 : 204
        color: "transparent"
        mask: Region { item: glass }
        SurfaceShadow { anchors.fill: glass; radius: look.nativeMode ? look.radius : Glass.radius; color: look.nativeMode ? Glass.shadow(root.light) : "#35000000" }
        Rectangle {
            id: glass
            anchors.centerIn: parent
            width: panel.frameWidth; height: look.nativeMode ? 140 : 156; radius: (look.nativeMode ? look.radius : Glass.radius)
            color: look.nativeMode ? look.surface : "#d9f2f1ef"
            antialiasing: true
            border.color: (look.nativeMode ? look.edge : "#f6f5f4")
            border.width: 1
            ListView {
                id: strip
                anchors.fill: parent
                anchors.leftMargin: look.nativeMode ? 12 : 16; anchors.rightMargin: anchors.leftMargin
                anchors.topMargin: look.nativeMode ? 12 : 18; anchors.bottomMargin: 12
                orientation: ListView.Horizontal; clip: true
                model: root.apps
                currentIndex: -1
                highlightMoveDuration: 0
                highlightResizeDuration: 0
                function revealSelection() {
                    currentIndex = root.selected
                    if (currentIndex < 0 || currentIndex >= count) return
                    positionViewAtIndex(currentIndex, ListView.Center)
                }
                onWidthChanged: Qt.callLater(revealSelection)
                delegate: Rectangle {
                    id: tile
                    required property string modelData
                    required property int index
                    readonly property var fields: modelData.split("\t")
                    readonly property string appId: fields[0]
                    property var entry: (appId === "chromium-browser" && appName === "BrowserOS neo" ? DesktopEntries.byId("browseros-neo") : null)
                                        || DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId)
                                        || DesktopEntries.heuristicLookup(appId.replace(/-desktop$/i, ""))
                    property string appName: fields[1] || appId
                    property string icon: appId === "local.omarchy.TextTranslator" ? "/usr/share/icons/breeze/mimetypes/64/text-x-gettext-translation.svg"
                                        : (entry?.icon || appId)
                    width: 112; height: look.nativeMode ? 116 : 126; radius: look.nativeMode ? look.radius : 10; antialiasing: true
                    readonly property bool chosen: index === root.selected
                    color: chosen ? look.nativeMode ? look.selection : Qt.alpha(root.accent, 0.20) : "transparent"
                    border.color: chosen && look.nativeMode ? look.accent : "transparent"
                    Rectangle {
                        visible: !!badge.text
                        x: look.nativeMode ? 78 : (parent.width - width) / 2
                        y: look.nativeMode ? 6 : 73; height: look.nativeMode ? 22 : 28
                        width: look.nativeMode ? Math.max(22, badge.implicitWidth + 10) : badge.implicitWidth + 20
                        radius: look.nativeMode ? 7 : 8; z: 1
                        color: look.nativeMode ? (tile.chosen ? look.accent : look.surface) : Qt.alpha(root.accent, 0.88)
                        border.color: look.nativeMode ? "#52ffffff" : "#99ffffff"
                        Text {
                            id: badge; anchors.centerIn: parent
                            text: tile.fields[2] || (look.nativeMode ? "" : "—")
                            color: look.nativeMode ? (tile.chosen ? Commons.Color.background : look.ink) : "white"
                            font.family: look.nativeMode ? look.family : Qt.application.font.family
                            font.pixelSize: look.nativeMode ? 12 : 18; font.weight: look.nativeMode ? Font.DemiBold : Font.Medium
                        }
                    }
                    TapHandler {
                        onTapped: Quickshell.execDetached(["hyprctl", "eval",
                            "require('hypr.app-switcher').pick(" + (index + 1) + ",'" + root.lastUpdate + "')"])
                    }
                    RoundedAppIcon {
                        id: artwork
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: look.nativeMode ? 12 : 8; width: look.nativeMode ? 70 : 80; height: width
                        source: icons.resolve(tile.appId, tile.icon)
                        Text {
                            anchors.centerIn: parent
                            visible: artwork.status === Image.Error || artwork.status === Image.Null
                            text: tile.appName.slice(0, 2).toUpperCase()
                            color: look.nativeMode ? "#fafafa" : "#432e27"; font.pixelSize: 26
                        }
                    }
                    Text {
                        anchors { left: parent.left; right: parent.right; margins: 5 }
                        y: look.nativeMode ? 87 : 105; height: look.nativeMode ? 21 : 13
                        text: parent.appName; color: look.nativeMode ? look.ink : "#201d1c"; elide: Text.ElideMiddle
                        font.family: look.nativeMode ? look.family : Qt.application.font.family
                        font.pixelSize: look.nativeMode ? 12 : 11; font.weight: Font.Medium
                        opacity: tile.chosen ? 1 : look.nativeMode ? 0.8 : 0.6
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }
}
