import QtQuick
import BCShell

// Buscador de Envío cercano: ondas que salen de este equipo y los equipos encontrados alrededor. Al pulsar uno se le
// ofrece el envío; un anillo de su color va contando el progreso.
Item {
    id: np
    property var files: []
    property bool open: true
    signal closeRequested()
    readonly property var what: Nearby.describe(files)
    readonly property string st: Nearby.outgoing.state || ""
    readonly property bool sending: st === "esperando" || st === "enviando"
    function sizeText(b) { return b < 1000 ? b + " B" : b < 1e6 ? Math.round(b / 1e3) + " KB" : b < 1e9 ? (b / 1e6).toFixed(1).replace(".", ",") + " MB" : (b / 1e9).toFixed(2).replace(".", ",") + " GB" }
    Component.onCompleted: { card.t = 1; forceActiveFocus() }
    onOpenChanged: if (!open) card.t = 0
    Keys.onEscapePressed: close()
    function close() { if (sending) Nearby.cancelSend(); closeRequested() }
    // Hecho: se queda un momento y se cierra solo
    onStChanged: if (st === "hecho") { Sounds.play("notify"); bye.restart() }
    property var devs: Nearby.devices
    Keyed { id: kDev; list: np.devs.slice(0, 6); key: "id"; linger: Theme.tSlow }     // cada búsqueda trae la lista entera: solo se mueve lo que cambia
    Timer { id: bye; interval: 1700; onTriggered: np.closeRequested() }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.12 * card.t }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: np.close(); onWheel: (w) => w.accepted = true }
    Item {
        id: card
        property real t: 0
        Behavior on t { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? 280 : 200); easing: bh1.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        width: 460; height: 430; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round((parent.height - height) * 0.42 + (1 - t) * 14); opacity: t
        ShadowFrame { anchors.fill: parent; anchors.margins: -32 }
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: Theme.dialogRadius + 1; color: Qt.rgba(0, 0, 0, Theme.mix(0.5, 0.14)) }
        readonly property color base: Qt.rgba(Theme.popupFill.r, Theme.popupFill.g, Theme.popupFill.b, 1)      // opaca: el degradado de las ondas no deja escalón
        Rectangle { anchors.fill: parent; radius: Theme.dialogRadius; color: card.base; border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(1, 1, 1, 0.6)) }
        MouseArea { anchors.fill: parent }
        Text { x: 22; y: 18; text: qsTr("Envío cercano"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.Bold }
        Text { x: 22; y: 41; width: parent.width - 80; elide: Text.ElideMiddle; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
               text: (np.what.title ? "«" + np.what.title + "»" : np.what.count === 1 ? qsTr("1 archivo") : qsTr("%1 archivos").arg(np.what.count)) + " · " + np.sizeText(np.what.size) }
        Rectangle { anchors.right: parent.right; anchors.rightMargin: 18; y: 18; width: 28; height: 28; radius: 14; color: xm.pressed ? Theme.fillPressed : xm.containsMouse ? Theme.fillHover : Theme.fill; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: 14; color: Theme.textPrimary } MouseArea { id: xm; anchors.fill: parent; hoverEnabled: true; onClicked: np.close() } }

        // Ondas: tres anillos que crecen y se apagan desde el centro
        Item {
            id: radar
            x: 0; y: 70; width: parent.width; height: 300; clip: true
            readonly property real cx: width / 2
            readonly property real cy: 210
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    property real p: 0
                    readonly property real r: 34 + p * 210
                    x: radar.cx - r; y: radar.cy - r; width: 2 * r; height: 2 * r; radius: r; color: "transparent"; antialiasing: true
                    border.width: 1.5; border.color: Theme.accent; opacity: (1 - p) * 0.5
                    SequentialAnimation on p { running: np.open && !Theme.reduced && np.st !== "hecho"; loops: 1; PauseAnimation { duration: index * 850 } NumberAnimation { from: 0; to: 1; duration: 3400; loops: Animation.Infinite; easing.type: Easing.OutSine } }
                }
            }
            // Las ondas se pierden por abajo en vez de cortarse en una línea
            Rectangle { visible: card.t >= 1; x: 1; y: parent.height - height; width: parent.width - 2; height: 64      // en el fundido se notaría la doble capa
                        gradient: Gradient { GradientStop { position: 0; color: Theme.off(card.base) } GradientStop { position: 1; color: card.base } } }
            Rectangle { x: radar.cx - 32; y: radar.cy - 32; width: 64; height: 64; radius: 32; color: Theme.accent
                        Icon { anchors.centerIn: parent; name: "nearby-share-symbolic"; size: 34; color: "white" } }
            Text { x: 0; y: radar.cy + 42; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Nearby.alias; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            // Equipos en arco alrededor
            Repeater {
                model: kDev.model
                Item {
                    id: dv
                    required property string k
                    required property bool out
                    readonly property var modelData: kDev.map[k] || ({})
                    readonly property int n: Math.min(6, np.devs.length)
                    readonly property int slot: np.devs.findIndex(d => String(d.id) === k)
                    readonly property real span: n < 3 ? 0.40 : n === 3 ? 0.62 : 0.82
                    // Al llegar o irse otro equipo, se corre por el arco hasta su sitio nuevo
                    property real ang: Math.PI / 2
                    property bool settled: false
                    Binding on ang { when: dv.slot >= 0 && !dv.out; value: Math.PI * (dv.n < 2 ? 0.5 : 0.5 - dv.span / 2 + dv.span * dv.slot / (dv.n - 1)); restoreMode: Binding.RestoreNone }
                    Behavior on ang { enabled: dv.settled; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                    readonly property bool me: Nearby.outgoing.id === modelData.id
                    readonly property string s: me ? np.st : ""
                    readonly property real prog: me ? (Nearby.outgoing.progress || 0) : 0
                    width: 96; height: 92; x: radar.cx - Math.cos(ang) * 172 - 48; y: radar.cy - Math.sin(ang) * 158 - 34
                    opacity: out ? 0 : np.sending && !me ? 0.35 : 1
                    Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                    property real pop: 0
                    scale: out ? 0.6 : pop; Component.onCompleted: { pop = 1; Qt.callLater(() => { if (dv) dv.settled = true }) }
                    Behavior on scale { NumberAnimation { duration: Theme.tSlower; easing: Theme.springBouncy } }
                    Item {
                        id: bub; width: 58; height: 58; anchors.horizontalCenter: parent.horizontalCenter
                        Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 24; color: dv.s === "hecho" ? Theme.green : dm.pressed ? Theme.fillHover : Theme.tone("#48484C", "#D9DADF"); Behavior on color { ColorAnimation { duration: Theme.cBase } }
                                    IconFade { anchors.centerIn: parent; size: 26; color: dv.s === "hecho" ? "white" : Theme.textPrimary; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                           name: dv.s === "hecho" ? "object-select-symbolic" : dv.modelData.type === "mobile" ? "phone-fill-symbolic" : dv.modelData.type === "laptop" ? "laptop-fill-symbolic" : "computer-symbolic" } }
                        Canvas {
                            id: ring; anchors.fill: parent; opacity: dv.s === "enviando" || dv.s === "esperando" || dv.s === "hecho" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                            property real p: dv.s === "hecho" ? 1 : dv.prog; property real spin: 0
                            Behavior on p { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
                            NumberAnimation on spin { running: dv.s === "esperando"; from: 0; to: Math.PI * 2; duration: 1100; loops: Animation.Infinite }
                            onPChanged: requestPaint(); onSpinChanged: requestPaint(); onVisibleChanged: requestPaint()
                            onPaint: { const c = getContext("2d"); c.clearRect(0, 0, width, height); c.lineWidth = 3; c.lineCap = "round"; const m = width / 2, r = m - 1.6
                                       c.strokeStyle = Theme.dark ? "rgba(255,255,255,0.14)" : "rgba(0,0,0,0.10)"; c.beginPath(); c.arc(m, m, r, 0, Math.PI * 2); c.stroke()
                                       c.strokeStyle = dv.s === "hecho" ? Theme.green : Theme.accent; c.beginPath()
                                       if (dv.s === "esperando") c.arc(m, m, r, spin, spin + 1.3); else c.arc(m, m, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0.004, p)); c.stroke() }
                        }
                    }
                    Text { y: 60; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: dv.modelData.name; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                    Text { y: 75; width: parent.width + 30; x: -15; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 10
                           color: dv.s === "rechazado" || dv.s === "error" ? Theme.red : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                           text: dv.s === "esperando" ? qsTr("Esperando…") : dv.s === "enviando" ? qsTr("Enviando… %1 %").arg(Math.round(dv.prog * 100)) : dv.s === "hecho" ? qsTr("Enviado") : dv.s === "rechazado" || dv.s === "error" ? Nearby.outgoing.message : "" }
                    MouseArea { id: dm; anchors.fill: parent; enabled: !np.sending && np.st !== "hecho"; onClicked: Nearby.send(dv.modelData.id, np.files) }
                }
            }
        }
        component Foot: Text { property bool on; x: 40; width: parent.width - 80; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11
                               opacity: on ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
        Foot { on: np.devs.length === 0; text: qsTr("Buscando equipos… Activa la recepción en el otro equipo BC OS o abre LocalSend en el móvil.") }
        Foot { on: np.devs.length > 0; text: qsTr("Pulsa el equipo al que quieres enviarlo.") }
    }
}
