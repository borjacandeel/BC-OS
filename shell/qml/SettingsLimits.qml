import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Límites de uso
Column {
    id: liP
    spacing: 10
    Component.onCompleted: if (AppConfig.demo === "uso-limite") Qt.callLater(() => win.useSheet.limit(Usage.limits[1]))
    function names(l) { const o = l.cats.map((c) => Usage.catName(c)).concat(l.apps.map((a) => Apps.infoFor(a).name || a)); return o.length < 3 ? o.join(qsTr(" y ")) : qsTr("%1 y %2 más").arg(o[0]).arg(o.length - 1) }
    function when(l) { const m = l.min, d = (new Date().getDay() + 6) % 7; return m.every((x) => x === m[0]) ? qsTr("%1 al día").arg(Usage.span(m[0] * 60)) : qsTr("Hoy, %1; cada día el suyo").arg(Usage.span(m[d] * 60)) }
    SettingsApp.HeaderCard { m: win.subs.find((x) => x.idx === 32); text: qsTr("Pon un tope diario a las apps o a categorías enteras. Al llegar, la app se tapa; siempre puedes pedir un poco más. Se pone a cero a medianoche.") }
    Keyed { id: liK; list: Usage.limits; key: "id"; linger: Theme.tSlow }
    Desplegable { open: Usage.limits.length > 0
        SettingsApp.Group {
            Repeater {
                model: liK.model
                SettingsApp.Row2 {
                    id: lr2
                    required property string k
                    required property bool out
                    readonly property var l: liK.map[k] || ({ apps: [], cats: [], min: [60], on: false })
                    readonly property int cap: l.min[l.min.length === 7 ? (new Date().getDay() + 6) % 7 : 0] * 60
                    readonly property int used: { Usage.rev; return Usage.usedToday(l) }
                    arrive: !liK.quiet; shown: !out; rowH: 62; label: ""
                    Item { x: 12; width: 34; height: parent.height
                           Icon { visible: lr2.l.cats.length > 0; anchors.centerIn: parent; name: Icons.usage(lr2.l.cats[0] || ""); size: 22; color: Theme.textPrimary }
                           Repeater { model: lr2.l.cats.length ? [] : lr2.l.apps.slice(0, 2); UsageIcon { required property string modelData; required property int index; readonly property bool two: lr2.l.apps.length > 1; app: modelData; size: two ? 22 : 30; x: two ? index * 11 : 2; y: (parent.height - height) / 2 + (two ? index * 8 - 4 : 0) } } }
                    SettingsApp.Label { x: 58; y: 9; width: parent.width - 130; elide: Text.ElideRight; text: liP.names(lr2.l); font.weight: Font.Medium }
                    Text { x: 58; y: 26; width: parent.width - 130; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.textSecondary; text: liP.when(lr2.l) + "  ·  " + (lr2.used >= lr2.cap ? qsTr("se ha acabado por hoy") : qsTr("quedan %1").arg(Usage.span(lr2.cap - lr2.used))) }
                    Rectangle { x: 58; y: 46; width: parent.width - 130; height: 5; radius: 2.5; color: Theme.tileFill; opacity: lr2.l.on ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                Rectangle { width: Math.max(5, parent.width * Math.min(1, lr2.used / Math.max(1, lr2.cap))); height: 5; radius: 2.5; color: lr2.used >= lr2.cap ? Theme.red : lr2.used >= lr2.cap * 0.8 ? Theme.orange : Theme.accent; Behavior on width { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on color { ColorAnimation { duration: Theme.cBase } } } }
                    MouseArea { anchors.fill: parent; anchors.rightMargin: 64; onClicked: win.useSheet.guard(() => win.useSheet.limit(lr2.l)) }
                    KeyFocus { name: liP.names(lr2.l); onPress: win.useSheet.guard(() => win.useSheet.limit(lr2.l)) }
                    Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: lr2.l.on; onToggled: (v) => win.useSheet.guard(() => Usage.setLimit(Object.assign({}, lr2.l, { on: v }))) }
                }
            }
        }
    }
    Item { width: parent.width; height: 26; SettingsApp.SmallBtn { anchors.right: parent.right; text: qsTr("Añadir límite…"); onClicked: win.useSheet.guard(() => win.useSheet.limit({})) } }
    SettingsApp.Hint { visible: !Usage.on; width: parent.width; text: qsTr("Los límites funcionan con Tiempo de uso activado.") }
}
