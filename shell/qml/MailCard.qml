import QtQuick
import BCShell

// Un mensaje dentro de una conversación: quién, para quién, cuándo, el texto y sus adjuntos. Plegado solo enseña una línea.
Rectangle {
    id: c
    property double mid: 0
    property var m: ({})
    property bool wide: true                    // desplegado
    property bool alone: false                  // el único: sin tarjeta alrededor
    property bool images: false                 // cargar siempre lo de fuera
    property real zoom: 1
    property Flickable flick
    property string failed: ""
    property bool allTo: false
    property bool ownImages: false
    property string marks: ""                   // texto buscado
    readonly property bool shown: view.ready || !wide || failed !== ""
    readonly property alias web: view
    readonly property bool remoteBar: wide && view.blocked
    signal act(string what)
    signal person(Item src, string name, string mail)
    signal link(string url)
    signal context(real x, real y, string url)
    signal toggled()
    signal filePressed(Item src, var file, int button)
    function load() { const x = Mail.message(mid); if (x.id !== undefined) { m = x; if (wide && !x.ready) Mail.want(mid) } }
    onMidChanged: load()
    onWideChanged: if (wide && m.id !== undefined && !m.ready) Mail.want(mid)
    Component.onCompleted: load()
    Connections {
        target: Mail
        function onConversationChanged() { c.load() }
        function onBodyReady(id, ok, error) { if (id !== c.mid) return; c.failed = ok ? "" : (error || "red"); if (ok) c.load() }
    }
    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; elide: Text.ElideRight }
    width: parent ? parent.width : 600; height: Math.round(box.height)
    radius: 14; color: alone ? Theme.clear : Theme.tone(Qt.rgba(1, 1, 1, 0.055), "white"); border.width: alone ? 0 : 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.07), Qt.rgba(0, 0, 0, 0.07))
    clip: grow.running
    Behavior on height { enabled: c.ready2; NumberAnimation { id: grow; duration: Theme.tSlow; easing: Theme.springSmooth } }
    property bool ready2: false
    onShownChanged: if (shown) settle.restart()
    Timer { id: settle; interval: 60; onTriggered: c.ready2 = true }
    Timer { interval: 330; running: !c.shown; onTriggered: c.ready2 = true }       // tarda en llegar: la página ya se ve, así que entra fundido y la tarjeta crece
    function people(l) { return (l || []).map(a => a.n || a.m).join(", ") }
    function stamp(t) { const d = new Date(t * 1000), n = AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date(), l = Qt.locale(AppConfig.language), h = Theme.hour(d.toLocaleTimeString(l, "HH:mm")); return d.toDateString() === n.toDateString() ? qsTr("Hoy, %1").arg(h) : d.toLocaleDateString(l, Theme.dfmt(d.getFullYear() === n.getFullYear() ? "d MMM" : "d MMM yyyy")) + ", " + h }
    function size(b) { return b < 1000 ? qsTr("%1 bytes").arg(b) : b < 1e6 ? Math.round(b / 1000) + " kB" : (b / 1e6).toLocaleString(Qt.locale(AppConfig.language), "f", 1) + " MB" }
    HoverHandler { id: over }

    Item {
        id: box
        width: parent.width; height: c.wide ? body.y + body.height + (c.alone ? 24 : 18) : 58
        // ---- Cabecera ----
        Item {
            id: head
            x: c.alone ? 4 : 16; y: c.alone ? 4 : 12; width: parent.width - 2 * x; height: c.wide ? Math.max(40, names.height) : 34
            MouseArea { anchors.fill: parent; anchors.margins: -10; enabled: !c.alone; onClicked: c.toggled() }
            Face { id: pic; size: c.wide ? 40 : 32; name: c.m.who || ""; mail: c.m.mail || ""; Behavior on size { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
                   MouseArea { anchors.fill: parent; onClicked: c.person(pic, c.m.who, c.m.mail) } }
            Column {
                id: names
                x: pic.width + 11; width: parent.width - x - side.width - 10; spacing: 1
                Row {
                    spacing: 5; width: parent.width
                    T { id: who; text: c.m.who || ""; font.weight: Font.DemiBold; font.pixelSize: 13; width: Math.min(implicitWidth, parent.width - 24) ; Under { on: wm.containsMouse }
                        MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; onClicked: c.person(who, c.m.who, c.m.mail) } }
                    Icon { anchors.verticalCenter: parent.verticalCenter; visible: !!c.m.vip; name: "starred-fill-symbolic"; size: 11; color: "#F5B400" }
                }
                T { visible: !c.wide; width: parent.width; text: c.m.text || ""; font.pixelSize: 12; color: Theme.textSecondary }
                T { visible: c.wide && c.alone; width: parent.width; text: c.m.subject || qsTr("(sin asunto)"); wrapMode: Text.Wrap; maximumLineCount: 3 }
                Row {
                    visible: c.wide; width: parent.width; spacing: 4
                    T { id: toL; text: qsTr("Para:"); font.pixelSize: 12; color: Theme.textSecondary }
                    T { id: toT
                        readonly property string all: c.people((c.m.to || []).concat(c.m.cc || []))
                        width: Math.min(implicitWidth, parent.width - toL.width - 4); font.pixelSize: 12; text: all || qsTr("(sin destinatarios)"); wrapMode: c.allTo ? Text.Wrap : Text.NoWrap; color: tm.containsMouse ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: { const l = (c.m.to || []).concat(c.m.cc || []); if (l.length === 1) c.person(toT, l[0].n || l[0].m, l[0].m); else c.allTo = !c.allTo } } }
                }
            }
            Column {
                id: side
                anchors.right: parent.right; spacing: 5
                T { anchors.right: parent.right; text: c.stamp(c.m.date || 0); font.pixelSize: 11; color: Theme.textSecondary; Component.onCompleted: Theme.tabular(this) }
                Row {
                    anchors.right: parent.right; spacing: 6; height: 20
                    Icon { visible: c.m.flag >= 0; anchors.verticalCenter: parent.verticalCenter; name: "flag-fill-symbolic"; size: 13; color: [Theme.red, Theme.orange, "#F5C400", Theme.green, Theme.blue, Theme.purple, "#8E8E93"][c.m.flag] || Theme.orange }
                    Icon { visible: !!(c.m.files && c.m.files.length) && !quick.visible; anchors.verticalCenter: parent.verticalCenter; name: "mail-attachment-symbolic"; size: 13; color: Theme.textSecondary }
                    // Al pasar por encima: responder, reenviar, eliminar sin ir a la barra
                    Row {
                        id: quick
                        spacing: 0; visible: opacity > 0; opacity: over.hovered && c.wide && !c.alone ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                        Repeater {
                            model: [["trash", "user-trash-symbolic", qsTr("Eliminar")], ["reply", "mail-reply-symbolic", qsTr("Responder")], ["replyAll", "mail-reply-all-symbolic", qsTr("Responder a todos")], ["forward", "mail-forward-symbolic", qsTr("Reenviar")]]
                            Rectangle { required property var modelData; width: 26; height: 20; radius: 7; color: qm.pressed ? Theme.fillPressed : qm.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                        Icon { anchors.centerIn: parent; name: modelData[1]; size: 14; color: Theme.textSecondary } MouseArea { id: qm; anchors.fill: parent; hoverEnabled: true; onClicked: c.act(modelData[0]) } Tip { text: modelData[2] } }
                        }
                    }
                }
            }
        }
        Column {
            id: body
            visible: c.wide; x: c.alone ? 4 : 16; y: head.y + head.height + 12; width: parent.width - 2 * x; spacing: 12
            Line { width: parent.width }
            // Avisos: contenido de fuera, no deseado, salida con error, lista de correo
            Bar { show: c.remoteBar; icon: "dialog-information-symbolic"; text: qsTr("Este mensaje tiene imágenes que se cargan de internet."); note: qsTr("Al cargarlas, quien lo envía puede saber que lo has abierto."); go: qsTr("Cargar"); onClicked: c.ownImages = true; more: qsTr("Siempre"); onOther: c.act("images") }
            Bar { show: c.m.use === "junk"; icon: "mail-spam-symbolic"; tint: Theme.orange; text: qsTr("Está en el correo no deseado."); go: qsTr("Mover a la entrada"); onClicked: c.act("notJunk") }
            Bar { show: c.m.use === "outbox"; icon: c.m.error ? "dialog-warning-symbolic" : "mail-sent-symbolic"; tint: c.m.error ? Theme.red : Theme.blue; text: c.m.error ? qsTr("No se ha podido enviar.") : c.m.at > Date.now() + 60000 ? qsTr("Se enviará el %1.").arg(c.stamp(c.m.at / 1000)) : qsTr("Saldrá en cuanto haya conexión."); go: c.m.error ? qsTr("Reintentar") : ""; onClicked: c.act("retry") }
            Bar { show: !!c.m.list && !!c.m.unsubscribe && c.m.use !== "junk"; icon: "mail-unread-symbolic"; text: qsTr("Este mensaje es de una lista de correo."); go: qsTr("Darse de baja…"); onClicked: c.act("unsubscribe") }
            Item {
                width: parent.width; height: c.failed !== "" && !c.m.ready ? fc.height + 40 : Math.max(view.height, c.m.ready && view.ready ? 0 : 90)
                HtmlView {
                    id: view
                    opacity: ready ? 1 : 0; Behavior on opacity { enabled: c.ready2; NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutQuad } }
                    width: parent.width
                    family: Theme.fontFamily; px: 14; zoom: c.zoom; dark: Theme.dark; accent: Theme.accent; message: c.m.id || 0; html: c.wide && c.m.ready ? c.m.html : ""; remote: c.images || c.ownImages
                    viewHeight: c.flick ? c.flick.height : 900
                    viewTop: { if (!c.flick) return 0; c.y; c.height; c.flick.contentY; body.y; body.height; return c.flick.contentY - c.mapToItem(c.flick.contentItem, 0, 0).y - body.y - parent.y }
                    onActivated: (u) => c.link(u); onMenu: (x, y, u) => { const p = mapToItem(null, x, y); c.context(p.x, p.y, u) }
                    HoverHandler { cursorShape: view.hoverUrl !== "" ? Qt.PointingHandCursor : view.selected ? Qt.IBeamCursor : undefined }
                }
                Spinner { id: spin; anchors.horizontalCenter: parent.horizontalCenter; y: 34; size: 22; running: visible; visible: opacity > 0; opacity: !c.m.ready && c.failed === "" && late.done ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
                Timer { id: late; property bool done: false; interval: 350; running: c.wide && !c.m.ready; onTriggered: done = true }
                Column { id: fc; visible: c.failed !== "" && !c.m.ready; y: 20; anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                         T { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textSecondary; text: c.failed === "falta" ? qsTr("Este mensaje ya no está en el servidor.") : qsTr("No se ha podido descargar el mensaje.") }
                         PushBtn { anchors.horizontalCenter: parent.horizontalCenter; visible: c.failed !== "falta"; text: qsTr("Reintentar"); onClicked: { c.failed = ""; Mail.want(c.mid) } } }
            }
            Rectangle {
                visible: view.quoted && !view.quotes; width: Math.ceil(vm.implicitWidth) + 24; height: 24; radius: 12; color: vmM.pressed ? Theme.fillPressed : vmM.containsMouse ? Theme.fillHover : Theme.toolFill; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                T { id: vm; anchors.centerIn: parent; text: qsTr("Ver más"); font.pixelSize: 12; font.weight: Font.Medium; color: Theme.textSecondary }
                MouseArea { id: vmM; anchors.fill: parent; hoverEnabled: true; onClicked: view.quotes = true }
                KeyFocus { name: vm.text; onPress: view.quotes = true }
            }
            // ---- Adjuntos ----
            Column {
                visible: !!(c.m.files && c.m.files.length); width: parent.width; spacing: 9
                Line { width: parent.width }
                Item { width: parent.width; height: 18
                       T { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.textSecondary; text: qsTr("%n adjunto(s)", "", (c.m.files || []).length) + " · " + c.size((c.m.files || []).reduce((s, f) => s + f.size, 0)) }
                       T { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.accentText; text: (c.m.files || []).length > 1 ? qsTr("Guardar todos") : qsTr("Guardar"); opacity: svM.pressed ? 0.6 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } MouseArea { id: svM; anchors.fill: parent; anchors.margins: -6; onClicked: c.act("saveAll") } } }
                Flow {
                    width: parent.width; spacing: 10
                    Repeater {
                        model: c.m.files || []
                        MailFile { required property var modelData; f: modelData; mid: c.mid; label: c.size(modelData.size); onPressed: (b) => c.filePressed(this, modelData, b) }
                    }
                }
            }
        }
    }
    component Bar: Item {
        id: b
        property bool show: false
        property string icon
        property color tint: Theme.textSecondary
        property string text
        property string note
        property string go
        property string more
        signal clicked()
        signal other()
        width: parent ? parent.width : 0; height: show ? bc.height : 0; visible: height > 0 || show; opacity: show ? 1 : 0; clip: true
        Behavior on height { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
        Rectangle {
            id: bc
            width: parent.width; height: Math.max(40, bt.height + 18); radius: 10; color: Theme.toolFill
            Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: b.icon; size: 16; color: b.tint }
            Column { id: bt; x: 38; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - br.width - 20
                     T { width: parent.width; text: b.text; font.pixelSize: 12; font.weight: Font.Medium; wrapMode: Text.Wrap } T { visible: b.note !== ""; width: parent.width; text: b.note; font.pixelSize: 11; color: Theme.textSecondary; wrapMode: Text.Wrap } }
            Row { id: br; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                  PushBtn { visible: b.more !== ""; width: implicit; height: 24; text: b.more; readonly property real implicit: Math.max(60, text.length * 7 + 22); onClicked: b.other() }
                  PushBtn { visible: b.go !== ""; height: 24; text: b.go; onClicked: b.clicked() } }
        }
    }
}
