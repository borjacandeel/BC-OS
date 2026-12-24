import QtQuick
import BCShell

// «Renombrar ítems» del Finder: reemplazar texto, añadir texto o dar formato (nombre con número), con un ejemplo vivo.
FileSheet {
    id: s
    property var paths: []
    property string mode: "cambiar"        // cambiar | anadir | formato
    property bool before: false            // el texto o el número van delante del nombre
    signal done(var names)
    title: qsTr("Renombrar %1 ítems").arg(paths.length)
    okText: qsTr("Renombrar")
    sheetW: 460
    function split(p) { const n = p.substring(p.lastIndexOf("/") + 1), d = n.lastIndexOf("."); return d > 0 && !Files.infoForPath(p).isDir ? [n.substring(0, d), n.substring(d)] : [n, ""] }
    readonly property var parts: paths.map(split)
    function newName(part, i) {
        if (mode === "cambiar") return a.text === "" ? part[0] + part[1] : part[0].split(a.text).join(b.text) + part[1]
        if (mode === "anadir") return (before ? a.text + part[0] : part[0] + a.text) + part[1]
        const start = parseInt(b.text), num = String((isNaN(start) ? 1 : start) + i)
        return (before ? num + a.text : a.text + num) + part[1]
    }
    readonly property var names: { mode; before; a.text; b.text; return parts.map((p, i) => newName(p, i)) }
    okEnabled: a.text !== "" && names.some((n, i) => n !== parts[i][0] + parts[i][1])
    function begin(list) { paths = list; setMode(mode); open = true; a.input.forceActiveFocus() }
    function setMode(m) { mode = m; a.text = m === "formato" ? qsTr("Archivo") : ""; b.text = m === "formato" ? "1" : ""; a.input.forceActiveFocus(); a.input.selectAll() }
    onAccepted: if (okEnabled) done(names)
    Segmented { current: s.mode; onPicked: (k) => s.setMode(k)
                options: [{ k: "cambiar", t: qsTr("Reemplazar texto") }, { k: "anadir", t: qsTr("Añadir texto") }, { k: "formato", t: qsTr("Formato") }] }
    SheetField { id: a; labelW: 128; label: s.mode === "cambiar" ? qsTr("Buscar:") : s.mode === "anadir" ? qsTr("Añadir:") : qsTr("Nombre:")
                 onAccepted: s.accepted(); onRejected: s.rejected() }
    SheetField { id: b; visible: s.mode !== "anadir"; labelW: 128; label: s.mode === "cambiar" ? qsTr("Reemplazar por:") : qsTr("Empezar en:")
                 onAccepted: s.accepted(); onRejected: s.rejected() }
    Item {
        visible: s.mode !== "cambiar"; width: parent.width; height: Theme.toolH
        Text { width: 120; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: qsTr("Dónde:"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        Segmented { x: 128; current: s.before ? "antes" : "despues"; onPicked: (k) => s.before = k === "antes"
                    options: [{ k: "despues", t: qsTr("Después del nombre") }, { k: "antes", t: qsTr("Antes del nombre") }] }
    }
    Text { width: parent.width; elide: Text.ElideMiddle; text: qsTr("Ejemplo: %1").arg(s.names.length ? s.names[0] : ""); textFormat: Text.PlainText
           color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
}
