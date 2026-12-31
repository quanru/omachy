import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    readonly property bool opened: false
    function ping() { return "ok" }
    function open(payload) {}
    function close() {}
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            anchors { top: true; left: true; right: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            color: "transparent"
            visible: false
            WlrLayershell.namespace: "macdesk-mouse-trail"
            WlrLayershell.layer: WlrLayer.Overlay
            property var points: []
            Connections {
                target: Hyprland
                function onRawEvent(event) {
                    if (event.name !== "custom" || !event.data.startsWith("macdesk-trail ")) return
                    const [,kind,x,y] = event.data.split(" ")
                    if (kind === "end") { panel.visible = false; panel.points = []; return }
                    if (kind === "begin") {
                        panel.visible = false
                        panel.points = [Qt.point(Number(x)-panel.screen.x, Number(y)-panel.screen.y)]
                        return
                    }
                    if (!panel.points.length) return
                    if (kind === "point")
                        panel.points = panel.points.concat([Qt.point(Number(x)-panel.screen.x, Number(y)-panel.screen.y)])
                    else if (kind === "show") panel.visible = true
                }
            }
            // AppKit systemIndigo and systemPink in the Mac's Aqua sRGB palette.
            // Draw in logical units so Qt rasterizes edges at the output scale.
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(97/255, 85/255, 245/255, 0.85)
                    strokeWidth: 5
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    PathPolyline { path: panel.points }
                }
            }
            Rectangle {
                visible: panel.points.length > 0
                x: visible ? panel.points[0].x - 4 : 0
                y: visible ? panel.points[0].y - 4 : 0
                width: 8
                height: 8
                radius: 4
                antialiasing: true
                color: "#ff2d55"
            }
        }
    }
}
