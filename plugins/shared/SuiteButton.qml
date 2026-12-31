import QtQuick
import qs.Commons as Commons

Rectangle {
    id: control
    property alias label: caption.text
    property bool primary: false
    readonly property bool light: Commons.Color.menu.background.hslLightness > 0.5
    signal clicked()
    width: caption.implicitWidth + 22
    height: 32
    radius: height / 2
    opacity: !enabled ? 0.45 : tap.pressed ? 0.7 : 1
    color: primary ? (tap.containsMouse ? "#0064db" : "#007aff")
                   : tap.containsMouse ? (light ? "#14000000" : "#21ffffff") : "transparent"
    Behavior on color { ColorAnimation { duration: 80 } }
    Text {
        id: caption
        anchors.centerIn: parent
        font.family: "Noto Sans"; font.pixelSize: 13
        color: control.primary || !control.light ? "white" : "#252527"
    }
    MouseArea { id: tap; anchors.fill: parent; hoverEnabled: true; onClicked: control.clicked() }
}
