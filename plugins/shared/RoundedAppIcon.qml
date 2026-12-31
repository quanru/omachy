import QtQuick
import Quickshell.Widgets

// The outer mask is independent of the artwork and its original aspect ratio.
Item {
    id: tile
    property alias source: art.source
    property alias sourceSize: art.sourceSize
    property alias asynchronous: art.asynchronous
    property alias mipmap: art.mipmap
    property alias fillMode: art.fillMode
    readonly property int status: art.status
    readonly property real corner: Math.min(width, height) * 0.225
    readonly property bool themed: /\/(current\/icons|hicolor\/scalable\/apps)\//.test(String(source))
    // Keep freestanding symbols clear of the mask. Full-bleed tiles fill it.
    readonly property string name: String(source).split("/").pop().split("?")[0].replace(/\.(png|svg)$/i, "")
    // Continue the circular backgrounds of the installed icons out to the tile corners.
    readonly property bool discordTile: name === "discord"
    readonly property bool telegramTile: ["org.telegram.desktop", "telegramdesktop", "telegram-desktop", "telegram"].includes(name.toLowerCase())
    readonly property real artworkScale: {
        if (["fantasi", "signed", "com.github.PintaProject.Pinta", "qv4l2",
             "utilities-system-monitor", "office-chart-area"].includes(name)) return 0.78
        if (!themed && name === "omarchy-agent") return 1.24
        if (!themed && ["hype", "qvidcap"].includes(name)) return 0.78
        if (name === "browseros-neo") return 1.16
        return themed ? 1.08 : 1
    }
    ClippingRectangle {
        anchors.fill: parent
        radius: tile.corner
        color: tile.status === Image.Ready ? (tile.discordTile ? "#5662f6" : "#fafafd") : "transparent"
        Loader {
            anchors.fill: parent
            active: tile.telegramTile && tile.status === Image.Ready
            sourceComponent: Component {
                Rectangle {
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#34abe8" }
                        GradientStop { position: 1; color: "#047ab5" }
                    }
                }
            }
        }
        // Clip Telegram's baked-in circular shadow without enlarging the plane.
        Loader {
            id: telegramMask
            anchors.centerIn: parent
            width: parent.width * 0.84; height: width
            active: tile.telegramTile
            sourceComponent: Component {
                ClippingRectangle { radius: width / 2; color: "transparent" }
            }
        }
        Image {
            id: art
            parent: telegramMask.item?.contentItem ?? telegramMask.parent
            anchors.centerIn: parent
            width: tile.width * tile.artworkScale
            height: tile.height * tile.artworkScale
            sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
        Component {
            id: discordSheen
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#38ffffff" }
                    GradientStop { position: 0.35; color: "transparent" }
                    GradientStop { position: 0.7; color: "transparent" }
                    GradientStop { position: 1; color: "#320d0069" }
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: tile.discordTile && tile.status === Image.Ready
            sourceComponent: discordSheen
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        radius: tile.corner
        border.width: 1
        border.color: "#17000000"
        visible: tile.status === Image.Ready
    }
}
