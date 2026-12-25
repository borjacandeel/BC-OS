import QtQuick
import BCShell

// Lista de apps con casillas y buscador (Tiempo de uso): por categorías que se abren (withCats) o todas seguidas.
//   AppChecklist { width: …; height: …; withCats: true; apps: [ids]; cats: [ids]; onEdited: … }
Item {
    id: c
    property bool withCats: false
    property var apps: []
    property var cats: []
    signal edited()
    property var open: ({})
    readonly property bool finding: q.text.trim() !== ""
    function reset() { q.text = ""; open = {}; lv.toStart() }
    function uid(id) { return id.replace(/\.desktop$/, "") }
    readonly property var all: { Apps.count; const seen = {}, o = []; for (const a of Apps.search("")) { const id = uid(a.id); if (id === "bc-settings" || id === "bc-installer" || seen[a.name]) continue; seen[a.name] = 1; o.push({ id: id, name: a.name, cat: a.category || "utilidades" }) }
                                 return o.sort((a, b) => a.name.localeCompare(b.name)) }
    function norm(x) { return x.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    readonly property var list: {
        const o = [], s = norm(q.text.trim())
        if (s !== "" || !withCats) { for (const a of all) if (s === "" || norm(a.name).indexOf(s) >= 0) o.push({ k: a.id, app: a, deep: 0 }); return o }
        o.push({ k: "·todas", cat: "todas", n: all.length })
        for (const t of Usage.cats()) { const l = all.filter(a => a.cat === t); if (!l.length) continue; o.push({ k: "·" + t, cat: t, n: l.length }); if (open[t]) for (const a of l) o.push({ k: a.id, app: a, deep: 1 }) }
        return o
    }
    readonly property bool every: cats.indexOf("todas") >= 0
    function has(r) { return r.cat ? every || cats.indexOf(r.cat) >= 0 : every || cats.indexOf(r.app.cat) >= 0 || apps.indexOf(r.app.id) >= 0 }
    function some(r) { return !!r.cat && !has(r) && (r.cat === "todas" ? cats.length + apps.length > 0 : all.some(a => a.cat === r.cat && apps.indexOf(a.id) >= 0)) }
    // Quitar una app de una categoría entera deja elegidas las demás, una a una
    function toggle(r) {
        const on = has(r); let ca = cats.slice(), ap = apps.slice()
        if (r.cat === "todas") { ca = on ? [] : ["todas"]; ap = [] }
        else {
            if (every) ca = Usage.cats().filter(t => all.some(a => a.cat === t))
            if (r.cat) { const mine = all.filter(a => a.cat === r.cat).map(a => a.id); ca = ca.filter(t => t !== r.cat); ap = ap.filter(a => mine.indexOf(a) < 0); if (!on) ca.push(r.cat) }
            else if (on) { if (ca.indexOf(r.app.cat) >= 0) { ca = ca.filter(t => t !== r.app.cat); for (const a of all) if (a.cat === r.app.cat) ap.push(a.id) } ap = ap.filter(a => a !== r.app.id) }
            else ap.push(r.app.id)
        }
        cats = ca; apps = ap; edited()
    }
    SheetField { id: q; width: parent.width; hint: qsTr("Buscar") }
    Rectangle {
        y: 38; width: parent.width; height: parent.height - y; radius: 10; color: Theme.tileFill; border.width: 1; border.color: Theme.hairline; clip: true
        FluidList {
            id: lv
            anchors.fill: parent; anchors.margins: 1; topMargin: 4; bottomMargin: 4; clip: true; boundsBehavior: Flickable.StopAtBounds; list: c.list; key: "k"; scope: () => q.text
            delegate: Item {
                id: r
                required property string k
                readonly property var md: ListView.view.map[k] || ({})
                readonly property bool on: c.has(md)
                width: ListView.view.width; height: 30
                Rectangle { anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; radius: 7; color: rm.pressed ? Theme.fillPressed : rm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: c.toggle(r.md) }
                Rectangle {
                    id: bx
                    readonly property bool mid: c.some(r.md)
                    x: r.md.deep ? 46 : 14; anchors.verticalCenter: parent.verticalCenter; width: 15; height: 15; radius: 4; color: r.on || mid ? Theme.accent : Theme.off(Theme.accent); border.width: 1; border.color: r.on || mid ? Theme.accent : Theme.textSecondary; Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Icon { anchors.centerIn: parent; name: "object-select-symbolic"; size: 11; color: "white"; opacity: r.on ? 1 : 0; scale: r.on ? 1 : 0.5; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSnappy } } }
                    Rectangle { anchors.centerIn: parent; width: 7; height: 1.5; radius: 1; color: "white"; opacity: bx.mid ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    KeyFocus { role: Accessible.CheckBox; on: r.on; name: r.md.cat ? Usage.catName(r.md.cat) : r.md.app ? r.md.app.name : ""; onPress: c.toggle(r.md) }
                }
                Loader { id: ic; anchors.left: bx.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; sourceComponent: r.md.cat ? glyph : pic
                         Component { id: glyph; Icon { name: Icons.usage(r.md.cat || ""); size: 16; color: Theme.textPrimary } } Component { id: pic; UsageIcon { app: r.k; size: 20 } } }
                Text { anchors.left: ic.right; anchors.leftMargin: 9; anchors.right: nn.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: r.md.cat ? Usage.catName(r.md.cat) : r.md.app ? r.md.app.name : ""
                       color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: r.md.cat ? Font.Medium : Font.Normal }
                Text { id: nn; anchors.right: parent.right; anchors.rightMargin: 36; anchors.verticalCenter: parent.verticalCenter; text: r.md.cat ? r.md.n : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Item { visible: !!r.md.cat && r.md.cat !== "todas"; anchors.right: parent.right; anchors.rightMargin: 6; width: 28; height: parent.height
                       Icon { anchors.centerIn: parent; name: "pan-end-symbolic"; size: 14; color: Theme.textSecondary; rotation: c.open[r.md.cat] ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } }
                       MouseArea { anchors.fill: parent; onClicked: { const o = Object.assign({}, c.open); o[r.md.cat] = !o[r.md.cat]; c.open = o } }
                       KeyFocus { radius: 7; name: qsTr("Ver las apps"); onPress: { const o = Object.assign({}, c.open); o[r.md.cat] = !o[r.md.cat]; c.open = o } } }
            }
        }
        OverlayScroll { flick: lv }
        Text { anchors.centerIn: parent; opacity: c.list.length ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } text: qsTr("Sin resultados"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
    }
}
