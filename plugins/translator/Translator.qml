import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons
import qs.Ui

Item {
    id: root
    property bool opened: false
    property bool ocr: false
    property string notice: ""
    readonly property bool zh: Commons.I18n.language.startsWith("zh")
    readonly property bool light: Commons.Color.menu.background.hslLightness > 0.5
    readonly property color ink: light ? "#252527" : "#f5f5f7"
    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/selected-text-translate"
    function ping() { return "ok" }
    function open(payload) {
        if (reader.running || worker.running || opened) return
        let mode = JSON.parse(payload || "{}").mode
        ocr = mode === "ocr"
        notice = ""
        source.text = ""
        output.text = ""
        if (mode !== "selection" && !ocr) { reveal(); return }
        reader.command = [helper, ocr ? "--capture" : "--selection"]
        reader.running = true
    }
    function reveal() {
        opened = true
        Qt.callLater(() => source.forceActiveFocus())
    }
    function close() {
        opened = false
        worker.running = false
        source.text = ""
        output.text = ""
        notice = ""
    }
    function translate() {
        if (worker.running || !source.text.trim()) return
        if (Array.from(source.text.trim()).length > 16000) {
            notice = zh ? "请将文本分为每段 16000 字符以内" : "Limit each request to 16,000 characters"
            return
        }
        output.text = ""
        notice = zh ? "正在翻译…" : "Translating…"
        worker.running = true
    }
    function decode(data) {
        try { return JSON.parse(data) } catch (_) { return {failed: true} }
    }
    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                const response = root.decode(text)
                if (response.cancelled) return
                source.text = response.text || ""
                if (response.failed) root.notice = root.zh ? "读取失败，请重试" : "Unable to read text"
                else if (root.ocr) root.notice = !source.text ? (root.zh ? "未识别到文字" : "No text found")
                    : response.copied ? (root.zh ? "识别结果已复制" : "Recognized text copied")
                                      : (root.zh ? "请手动复制识别结果" : "Copy recognized text manually")
                root.reveal()
                if (!root.ocr && source.text) root.translate()
            }
        }
    }
    Process {
        id: worker
        command: [root.helper, "--translate"]
        stdinEnabled: true
        onStarted: worker.write(JSON.stringify(source.text) + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.opened) return
                const response = root.decode(text)
                output.text = response.text || ""
                root.notice = response.failed ? (root.zh ? "翻译失败，请检查网络与 DeepSeek 配置" : "Check network and DeepSeek settings") : ""
            }
        }
    }
    component Editor: Controls.TextArea {
        color: root.ink
        font.family: "Noto Sans"; font.pixelSize: 16
        wrapMode: TextEdit.Wrap
        selectByMouse: true
        textFormat: TextEdit.PlainText
        padding: 15
        background: null
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { root.close(); event.accepted = true }
            else if (event.key === Qt.Key_Return && (event.modifiers & Qt.ControlModifier)) {
                root.translate()
                event.accepted = true
            }
        }
    }
    OverlayWindow {
        id: panel
        shown: root.opened
        WlrLayershell.namespace: "macdesk-translator"
        MouseArea { anchors.fill: parent; onClicked: root.close() }
        SurfaceShadow { anchors.fill: card }
        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(750, panel.width - 28)
            height: Math.min(435, panel.height - 28)
            radius: 24
            color: root.light ? "#ffffff" : "#242426"
            MouseArea { anchors.fill: parent }
            Text {
                x: 22; y: 16
                text: root.ocr ? (root.zh ? "截图识字与翻译" : "OCR & Translation") : (root.zh ? "AI 翻译" : "Translation")
                color: root.ink; font.family: "Noto Sans"; font.pixelSize: 18; font.weight: Font.Medium
            }
            SuiteButton { anchors.right: parent.right; anchors.rightMargin: 12; y: 12; label: "✕"; onClicked: root.close() }
            Row {
                x: 14; y: 58; spacing: 12
                width: parent.width - 28; height: parent.height - 120
                Rectangle {
                    width: (parent.width - 12) / 2; height: parent.height; radius: 15
                    color: Qt.alpha(root.ink, 0.05)
                    Controls.ScrollView {
                        anchors.fill: parent; clip: true
                        Editor {
                            id: source
                            readOnly: worker.running
                            placeholderText: root.zh ? "输入或粘贴原文" : "Enter text"
                        }
                    }
                }
                Rectangle {
                    width: (parent.width - 12) / 2; height: parent.height; radius: 15
                    color: Qt.alpha(root.ink, 0.05)
                    Controls.ScrollView {
                        anchors.fill: parent; clip: true
                        Editor { id: output; readOnly: true; placeholderText: root.zh ? "译文" : "Translation" }
                    }
                }
            }
            Text {
                anchors.left: parent.left; anchors.leftMargin: 22
                anchors.right: controls.left; anchors.rightMargin: 10
                anchors.verticalCenter: controls.verticalCenter
                text: root.notice || "DeepSeek"; elide: Text.ElideRight
                font.pixelSize: 13; color: root.ink; opacity: 0.65
            }
            Row {
                id: controls
                anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 15
                spacing: 6
                SuiteButton {
                    label: root.zh ? "复制译文" : "Copy translation"
                    enabled: !!output.text
                    onClicked: { output.selectAll(); output.copy(); output.deselect() }
                }
                SuiteButton {
                    primary: true
                    label: root.zh ? "翻译   Ctrl ↵" : "Translate   Ctrl ↵"
                    enabled: !worker.running && !!source.text.trim()
                    onClicked: root.translate()
                }
            }
        }
    }
}
