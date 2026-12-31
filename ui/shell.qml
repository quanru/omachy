import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "Labels.js" as Labels

ShellRoot {
    id: root
    readonly property string setup: Quickshell.env("OMARCHY_SETUP_ROOT") + "/setup"
    property bool zh: Qt.locale().name.startsWith("zh")
    function t(en, cn) { return zh ? cn : en }
    function label(key) {
        const row = dataSet.labels[key]
        return row ? row[zh ? 1 : 0] : key
    }
    property var dataSet: ({labels:{},groups:{},values:{},defaults:{},owners:{},colors:{},modules:[],keys:[],corners:[],gestures:[]})
    property var edits: ({})
    property var health: null
    property var preview: null
    property string message: ""
    property string job: ""
    property int page: 0
    property string query: ""
    property string editing: ""
    readonly property var groups: Object.keys(dataSet.groups)
    readonly property string group: groups[page-3] || ""
    readonly property var pages: [t("Overview","概览"), t("Modules","功能模块"), t("Shortcuts","快捷键")].concat(groups.map(k=>label(k)))
    readonly property color bg: dataSet.colors.background || "#eff1f5"
    readonly property color side: dataSet.colors.dark_background || "#e3e4e8"
    readonly property color ink: dataSet.colors.foreground || "#34394e"
    readonly property color accent: dataSet.colors.accent || "#245dea"
    readonly property color danger: dataSet.colors.red || "#c13342"
    readonly property bool light: bg.hslLightness > 0.5
    readonly property color surface: light ? "#ffffff" : Qt.lighter(bg, 1.22)
    readonly property color muted: Qt.alpha(ink, 0.78)
    readonly property color edge: Qt.alpha(ink, 0.15)
    readonly property int count: Object.keys(edits).length
    readonly property int active: dataSet.modules.filter(k=>value(k)).length
    function value(k) { return edits[k] !== undefined ? edits[k] : dataSet.values[k] }
    function display(v) { return typeof v === "boolean" ? (v ? t("On","开启") : t("Off","关闭")) : (dataSet.labels[v] && !v.includes("+") ? label(v) : v) }
    function change(k,v) {
        const next = Object.assign({},edits)
        if (dataSet.values[k] === v) delete next[k]
        else next[k] = v
        edits = next
        message = ""
    }
    function reset(k) {
        const all = dataSet.defaults
        for (const id of Object.keys(all))
            if (id===k || dataSet.owners[id]===k) change(id,all[id])
    }
    function call(kind) {
        if (task.running) return
        job = kind
        let args = [setup]
        if (kind==="load") args.push("--settings")
        else if (kind==="health") args.push("--doctor","--json")
        else {
            if (kind==="rollback" || (kind==="apply" && preview.rollback)) args.push("--rollback")
            else args.push("--configure",JSON.stringify(edits),"--base",dataSet.base)
            if (kind==="apply") args.push("--apply",preview.review)
        }
        task.command = args
        task.running = true
    }
    function result(text) {
        const kind = job
        job = ""
        let r
        try { r=JSON.parse(text) } catch(e) { message=t("Could not read setup output.","无法读取配置结果。"); return }
        if (kind==="health") { health=r; return }
        if (!r.ok) {
            message=r.error || "Error"
            if (zh && message.includes(" is reserved for ")) message=message.split(" ")[0]+" 已保留给 "+message.split(" is reserved for ")[1]
            if (zh && message.includes(" is already bound")) message=message.split(" ")[0]+" 已被系统占用"
            return
        }
        if (kind==="load") {
            dataSet = r
            Qt.callLater(()=>call("health"))
        } else if (kind==="preview" || kind==="rollback") {
            preview = r
            sheet.open()
        } else {
            edits = {}
            message = (r.rollback ? t("Restored ","已恢复 ") : t("Saved. Backup ","已保存。备份 ")) + r.backup.split("/").pop()
            Qt.callLater(()=>call("load"))
        }
    }
    function filtered() {
        const list = page===1 ? dataSet.modules : page===2 ? dataSet.keys : dataSet.groups[group] || []
        const q=query.toLowerCase().replace(/\s/g,"")
        if (!q) return list
        return list.filter(k => [k,label(k),value(k),label(dataSet.owners[k] || "")].join(" ").toLowerCase().replace(/\s/g,"").includes(q))
    }
    Process {
        id: task
        stdout: StdioCollector { id: output }
        onExited: root.result(output.text)
    }
    Component.onCompleted: call("load")

    component Txt: Text {
        color: root.ink
        font.pixelSize: 14
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Btn: Button {
        id: control
        property bool primary: false
        implicitHeight: 35
        implicitWidth: Math.max(54, contentItem.implicitWidth+26)
        opacity: enabled ? 1 : 0.46
        contentItem: Txt {
            text: control.text
            horizontalAlignment: Text.AlignHCenter
            color: control.primary ? (root.accent.hslLightness > 0.65 ? "#141622" : "white") : root.ink
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        background: Rectangle {
            radius: 8
            color: control.primary ? (control.down ? Qt.darker(root.accent) : root.accent) :
                    control.hovered ? Qt.alpha(root.accent,0.12) : root.surface
            border.color: control.activeFocus || control.primary ? root.accent : root.edge
        }
    }
    component Toggle: AbstractButton {
        id: toggle
        implicitWidth: 44
        implicitHeight: 26
        background: Rectangle {
            radius: height/2
            color: toggle.checked ? root.accent : Qt.alpha(root.ink,0.28)
            border.color: toggle.activeFocus ? root.ink : "transparent"
            Rectangle {
                width: 20; height: 20; radius: 10
                x: toggle.checked ? 21 : 3; y: 3
                color: "white"
                Behavior on x { NumberAnimation { duration: 115 } }
            }
        }
    }
    component Field: TextField {
        color: root.ink
        placeholderTextColor: root.muted
        selectionColor: root.accent
        font.pixelSize: 14
        implicitHeight: 40
        leftPadding: 14
        background: Rectangle { color:root.surface; radius:9; border.color:parent.activeFocus ? root.accent : root.edge }
    }
    Window {
        id: win
        title: "Omachy"
        visible: true
        width: 970; height: 700
        minimumWidth: 820; minimumHeight: 600
        color: root.bg
        onClosing: event => {
            if (root.job==="apply") event.accepted = false
            else if (root.count) { event.accepted=false; discard.open() }
            else Qt.quit()
        }
        palette.window: root.surface
        palette.windowText: root.ink
        palette.text: root.ink
        palette.base: root.surface
        palette.button: root.surface
        palette.buttonText: root.ink
        palette.highlight: root.accent
        palette.highlightedText: root.light ? "white" : "#141622"
        Rectangle {
            id: sidebar
            width: 212; height: parent.height; color: root.side
            ColumnLayout {
                anchors.fill: parent; anchors.margins: 15; spacing: 5
                RowLayout {
                    Layout.topMargin: 14; Layout.bottomMargin: 23; Layout.leftMargin: 7; spacing: 11
                    Rectangle {
                        width: 38; height:38; radius: 11; color: root.accent
                        Txt { anchors.centerIn: parent; text: "⌘"; font.pixelSize: 25; color:root.light?"white":"#141622" }
                    }
                    Column {
                        Txt { text:"Omachy"; font.pixelSize:18; font.bold:true }
                        Txt { text:root.t("Desktop settings","桌面设置"); color:root.muted; font.pixelSize:12 }
                    }
                }
                Repeater {
                    model: root.pages
                    delegate: Rectangle {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true; implicitHeight: 43; radius: 9
                        color: root.page===index ? Qt.alpha(root.accent,0.14) : nav.containsMouse ? root.edge : "transparent"
                        Row {
                            anchors.left:parent.left; anchors.leftMargin:13; anchors.verticalCenter:parent.verticalCenter; spacing:10
                            Txt { width:24; text:["◫","☷","⌨"][index] || "◇"; font.pixelSize:19; color:root.page===index ? root.accent : root.ink }
                            Txt { text:modelData; height:24; font.weight:root.page===index?Font.DemiBold:Font.Normal; color:root.page===index ? root.accent : root.ink }
                        }
                        MouseArea { id:nav; anchors.fill:parent; hoverEnabled:true; cursorShape: Qt.PointingHandCursor; onClicked:{ root.page=index; search.clear(); rows.positionViewAtBeginning() } }
                    }
                }
                Item { Layout.fillHeight: true }
                Btn { text:root.zh?"English":"简体中文"; Layout.fillWidth:true; onClicked:root.zh=!root.zh }
            }
        }
        ColumnLayout {
            enabled: root.job!=="apply" && root.job!=="preview"
            anchors { left: sidebar.right; right: parent.right; top:parent.top; bottom:parent.bottom; margins:26 }
            spacing:14
            RowLayout {
                Layout.fillWidth:true
                Txt { text:root.pages[root.page]; font.pixelSize:27; font.weight:Font.DemiBold; Layout.fillWidth:true }
                Btn {
                    text:root.t("Refresh","刷新")
                    enabled: !root.job && !root.count
                    onClicked: { root.message=""; root.call("load") }
                }
            }
            ColumnLayout {
                visible:root.page===0
                Layout.fillWidth:true; Layout.fillHeight:true; spacing:16
                RowLayout {
                    spacing:12
                    Repeater {
                        model:[root.t("Active modules","已启用模块"),root.t("Shortcuts","快捷键"),root.t("Pending files","待应用文件")]
                        delegate: Rectangle {
                            required property string modelData
                            required property int index
                            Layout.fillWidth:true; implicitHeight:104; color:root.surface; radius:13; border.color:root.edge
                            Column {
                                anchors.left:parent.left; anchors.leftMargin:19; anchors.verticalCenter:parent.verticalCenter; spacing:6
                                Txt { text:modelData; color:root.muted; font.pixelSize:13 }
                                Txt { text:[root.active+" / "+root.dataSet.modules.length,root.dataSet.keys.length,root.health?.drift?.length ?? "…"][index]; font.pixelSize:28; font.weight:Font.DemiBold; color:root.accent }
                            }
                        }
                    }
                }
                Txt { text:root.t("Desktop health","桌面状态"); font.pixelSize:17; font.bold:true; Layout.topMargin:7 }
                Rectangle {
                    Layout.fillWidth:true; Layout.fillHeight:true; color:root.surface; radius:12; border.color:root.edge
                    ScrollView {
                        anchors.fill:parent; anchors.margins:18; clip:true; contentWidth: availableWidth
                        Column {
                            width: parent.width; spacing: 13
                            Repeater {
                                model:["missing","conflicts","unbound","vim_issues","errors","drift"]
                                delegate:Column {
                                    required property string modelData
                                    required property int index
                                    width:parent.width; spacing:5
                                    property var items:root.health?.[modelData]
                                    RowLayout {
                                        width:parent.width
                                        Txt { Layout.fillWidth:true; font.weight:Font.Medium; text:[root.t("Dependencies","依赖"),root.t("Shortcut conflicts","快捷键冲突"),root.t("Missing shortcuts","未绑定按键"),root.t("Vim navigation","Vim 导航"),root.t("Session checks","会话检查"),root.t("File changes","配置差异")][index] }
                                        Txt { text:!items ? "—": items.length ? String(items.length) : "✓"; color:items?.length?root.danger:root.accent; font.bold:true }
                                    }
                                    Txt {
                                        visible:!!text; width:parent.width; wrapMode:Text.WrapAnywhere; elide:Text.ElideNone; font.pixelSize:12; color:root.muted
                                        text: (items||[]).map(x=>x.shortcut|| (x.dependency ? x.feature+" · "+x.dependency+" — "+x.fix : x)).join("\n")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Field {
                id:search; visible:root.page>0; Layout.fillWidth:true
                placeholderText:root.page===1 ? root.t("Search modules","搜索功能模块") : root.t("Search actions or keys","搜索动作或按键")
                onTextChanged:root.query=text
            }
            RowLayout {
                visible: root.page>2
                Layout.fillWidth:true
                property string group:root.group
                Txt { Layout.fillWidth:true; color:root.muted; text:root.label(root.group) + " · " + (root.dataSet.groups[root.group] || []).length }
                Btn { text:root.t("Reset module","模块重置"); onClicked:root.reset(parent.group) }
                Toggle { checked:!!root.value(parent.group); onClicked:root.change(parent.group,!checked) }
            }
            ListView {
                id:rows
                visible:root.page!==0
                Layout.fillHeight:true; Layout.fillWidth:true
                clip:true; spacing:6; boundsBehavior:Flickable.StopAtBounds
                model:root.filtered()
                ScrollBar.vertical:ScrollBar {}
                Txt { anchors.centerIn:parent; visible:rows.count===0; text:root.t("No results","没有匹配结果"); color:root.muted }
                delegate:Rectangle {
                    id: row
                    required property string modelData
                    property string owner:root.dataSet.owners[modelData] || modelData
                    width:rows.width-10; height:56
                    radius:10; color:root.surface; border.color:root.edits[modelData]!==undefined?root.accent:root.edge
                    RowLayout {
                        anchors.fill:parent; anchors.leftMargin:16; anchors.rightMargin:14; spacing:10
                        ColumnLayout {
                            Layout.fillWidth:true; spacing:1
                            Txt { text:root.label(row.modelData); font.weight:Font.Medium; Layout.fillWidth:true }
                            Txt {
                                visible:root.page<=2; font.pixelSize:11; color:root.muted; Layout.fillWidth:true
                                text:root.page===1 ? row.modelData : root.label(row.owner)+(root.value(row.owner)?"":" · "+root.t("Off","关闭"))
                            }
                        }
                        Btn {
                            visible:root.page===1 || root.value(row.modelData)!==root.dataSet.defaults[row.modelData]
                            text:root.t("Reset","重置")
                            onClicked:root.reset(row.modelData)
                        }
                        Toggle { visible:root.page===1; checked:root.value(row.modelData)===true; onClicked:root.change(row.modelData,!checked) }
                        Btn {
                            visible:root.page===2; enabled:row.owner!=="vim-navigation"
                            text:String(root.value(row.modelData) || "").replace(/\+/g," + ")
                            onClicked:{ root.editing=row.modelData; entry.text=root.value(row.modelData); editor.open(); entry.forceActiveFocus(); entry.selectAll() }
                        }
                        ComboBox {
                            id: chooser; visible:root.page>2; Layout.preferredWidth:215
                            property var choices:root.dataSet.options?.[row.owner]||[]
                            model:choices
                            displayText:root.label(String(root.value(row.modelData)))
                            delegate: ItemDelegate {
                                required property int index
                                required property string modelData
                                width: chooser.width
                                contentItem: Txt { text:root.label(parent.modelData); color:root.ink }
                                background: Rectangle { color:parent.hovered || parent.index===chooser.highlightedIndex ? Qt.alpha(root.accent,0.14) : root.surface }
                            }
                            currentIndex:choices.indexOf(root.value(row.modelData))
                            onActivated: index=>root.change(row.modelData, choices[index])
                        }
                    }
                }
            }
            Txt { visible:!!root.message; text:root.message; color:root.ink; Layout.fillWidth:true; wrapMode:Text.Wrap; elide:Text.ElideNone }
            RowLayout {
                Layout.fillWidth:true
                Txt { Layout.fillWidth:true; font.pixelSize:13; color:root.muted; text:root.job?root.t("Checking…","处理中…"):root.count?root.count+root.t(" unsaved changes"," 项未保存"):root.t("No unsaved changes","无未保存修改") }
                Btn { text:root.t("Restore latest","恢复上次备份"); visible:root.page===0; enabled:!root.count && !root.job; onClicked:root.call("rollback") }
                Btn { text:root.t("Discard","放弃"); enabled:root.count>0 && !root.job; onClicked:{root.edits={};root.message=""} }
                Btn { text:root.t("Review changes","预览变更"); primary:true; enabled:!!(root.count || root.health?.drift?.length) && !root.job; onClicked:{root.message="";root.call("preview")} }
            }
        }
        component ModalBox: Popup {
            anchors.centerIn: parent
            modal:true; focus:true; padding:24; width:520
            closePolicy: Popup.CloseOnEscape
            background: Rectangle { radius:16; color:root.surface; border.color:root.edge }
            Overlay.modal:Rectangle { color:"#660b1424" }
        }
        ModalBox {
            id:editor
            contentItem:ColumnLayout {
                spacing:14
                Txt { text:root.label(root.editing); font.pixelSize:20; font.bold:true }
                Txt { Layout.fillWidth:true; wrapMode:Text.Wrap; elide:Text.ElideNone; text:root.t("Press a shortcut or type it, such as Alt+F9. Super is Command. If the desktop intercepts the keys, type them instead.","按下组合键，或输入 Alt+F9 这样的键名。Super 对应 Command。系统占用的组合键请手动输入。") }
                Field {
                    id:entry; Layout.fillWidth:true
                    Keys.onPressed:event=>{
                        const v=Labels.capture(event)
                        if(v && (event.modifiers & (Qt.ControlModifier|Qt.AltModifier|Qt.MetaModifier))) { event.accepted=true; text=v }
                    }
                    onAccepted: accept.click()
                }
                RowLayout {
                    Item {Layout.fillWidth:true}
                    Btn {text:root.t("Cancel","取消"); onClicked:editor.close()}
                    Btn {id:accept; text:root.t("Set shortcut","设置快捷键");primary:true;enabled:!!entry.text.trim();onClicked:{root.change(root.editing,entry.text.trim());editor.close()}}
                }
            }
        }
        ModalBox {
            id:sheet
            contentItem:ColumnLayout {
                spacing:15
                Txt { text:root.preview?.rollback ? root.t("Restore latest","恢复上次备份") : root.t("Review changes","预览变更"); font.pixelSize:20; font.bold:true }
                Txt { text:root.preview?.rollback ? root.preview.backup.split("/").pop() : root.t("Apply creates a backup and reloads Hyprland and Fcitx5.","应用前会备份，并重载 Hyprland 与 Fcitx5。"); font.pixelSize:13; color:root.muted }
                ScrollView {
                    Layout.fillWidth:true; Layout.preferredHeight:275; clip:true; contentWidth:availableWidth
                    Txt {
                        wrapMode:Text.WrapAnywhere; elide:Text.ElideNone; lineHeight:1.4
                        text:root.preview ? Object.keys(root.preview.changes).map(k=>root.label(k)+"    "+root.display(root.dataSet.values[k])+"  →  "+root.display(root.preview.changes[k])).join("\n")+"\n\n"+root.t("Files","文件")+"\n"+root.preview.files.join("\n") : ""
                    }
                }
                RowLayout {
                    Item {Layout.fillWidth:true}
                    Btn {text:root.t("Back","返回"); onClicked:sheet.close()}
                    Btn {text:root.t("Apply","应用");primary:true;onClicked:{sheet.close();root.call("apply")}}
                }
            }
        }
        ModalBox {
            id:discard
            contentItem:RowLayout {
                Txt { text:root.t("Discard unsaved edits?","放弃未保存的修改？"); Layout.fillWidth:true }
                Btn {text:root.t("Cancel","取消");onClicked:discard.close()}
                Btn {text:root.t("Discard","放弃");onClicked:Qt.quit()}
            }
        }
    }
}
