.pragma library

function capture(event) {
    var key = event.key
    var mods = []
    if (event.modifiers & Qt.MetaModifier) mods.push("Super")
    if (event.modifiers & Qt.ControlModifier) mods.push("Ctrl")
    if (event.modifiers & Qt.AltModifier) mods.push("Alt")
    if (event.modifiers & Qt.ShiftModifier) mods.push("Shift")
    if (!mods.length) return ""
    var keys = {32:"Space", 91:"bracketleft", 93:"bracketright", 44:"comma", 46:"period",47:"slash",45:"minus",61:"equal"}
    var special = ["Escape","Tab","Backtab","BackSpace","Return","Return","Insert","Delete"]
    var move = ["Home","End","Left","Up","Right","Down"]
    var name = keys[key]
    if ((key>=65 && key<=90) || (key>=48 && key<=57)) name = String.fromCharCode(key)
    if (key>=Qt.Key_F1 && key<=Qt.Key_F12) name="F"+(key-Qt.Key_F1+1)
    if (key>=Qt.Key_Escape && key<=Qt.Key_Delete) name=special[key-Qt.Key_Escape]
    if (key===Qt.Key_Backtab) name="Tab"
    if (key>=Qt.Key_Home && key<=Qt.Key_Down) name=move[key-Qt.Key_Home]
    return name ? mods.concat(name).join("+") : ""
}
