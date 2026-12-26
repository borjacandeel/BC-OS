import QtQuick
import BCShell

// Hoja de cuentas de internet: elegir el servicio, entrar y decidir qué se usa. También enseña una cuenta que ya está.
//   AccountSheet { id: hoja; anchors.fill: parent }   …   hoja.create()   |   hoja.show(id)
Item {
    id: s
    property bool open: false
    property real topInset: 0
    property string step: "elegir"          // elegir | datos | espera | uso
    property string drawn: "elegir"
    property string type: "icloud"
    property string cid: ""                 // cuenta que se enseña
    property string error: ""
    property bool again: false              // volver a poner la contraseña de una cuenta
    property bool sure: false
    property bool mail: false               // abierta desde Correo: solo lo que tiene correo
    property bool people: false             // desde Contactos
    property bool manual: false             // los servidores, a mano
    property bool askAddress: false         // iCloud: la dirección @icloud.com, si el usuario es otro
    readonly property bool letters: type === "correo"
    signal added(string id)
    readonly property var acc: { Accounts.list; return cid === "" ? ({}) : Accounts.get(cid) }
    function create() { cid = ""; manual = askAddress = false; again = false; error = ""; step = drawn = "elegir"; open = true; forceActiveFocus() }
    function show(id) { cid = id; manual = askAddress = false; again = false; sure = false; error = ""; step = drawn = "uso"; type = Accounts.get(id).type || "caldav"; open = true; forceActiveFocus() }
    function close() { open = false; Accounts.cancel() }
    function go(st, d) { step = st; sw.run(d) }
    property var turn: null                 // otro cambio dentro del mismo paso (escribir los servidores, confirmar): con el mismo fundido
    function shift(f) { turn = f; sw.run(0) }
    property string errorSeen: ""
    onErrorChanged: if (error !== "") errorSeen = error
    function choose(t) { type = t; error = ""; manual = false; person.text = ""; addr.text = ""; inH.text = ""; outH.text = ""; server.text = ""; user.text = ""; pass.text = ""; if (t === "google" && Accounts.google) { go("espera", 1); Accounts.browse("google") } else { go("datos", 1); focusT.restart() } }
    function enter() {
        error = ""
        if (again) { go("espera", 1); Accounts.password(cid, pass.text); return }
        if (type === "nextcloud") { if (server.text.trim() === "") return; go("espera", 1); Accounts.browse("nextcloud", server.text); return }
        if (askAddress) { if (addr.text.trim() === "") return; go("espera", 1); Accounts.mailOn(cid, addr.text.trim()); return }
        if (letters) {
            if (addr.text.trim() === "" || pass.text === "" || (manual && (inH.text.trim() === "" || outH.text.trim() === ""))) return
            const c = { type: "correo", address: addr.text.trim(), sender: person.text.trim(), user: manual ? user.text.trim() : "" }, u = user.text.trim() || c.address
            if (manual) { c.imap = server2(inH.text, 993, u); c.smtp = server2(outH.text, 465, u) } go("espera", 1); Accounts.add(c, /@(gmail|googlemail|icloud|me|mac)\.com$/i.test(c.address) ? pass.text.replace(/\s/g, "") : pass.text); return
        }
        if ((type !== "ics" && (user.text.trim() === "" || pass.text === "")) || (server.visible && server.text.trim() === "")) return
        go("espera", 1); Accounts.add({ type: type, server: server.text.trim(), user: user.text.trim(), mail: type === "icloud" || type === "google", contacts: type !== "ics" }, type === "icloud" || type === "google" ? pass.text.replace(/\s/g, "") : pass.text)
    }
    // «servidor:puerto» → {host, port, mode}: 143 y 587 empiezan sin cifrar y cifran antes de decir nada
    function server2(t, port, u) { const m = t.trim().replace(/^[a-z]+:\/\//i, "").match(/^([^:\/]+)(?::(\d+))?/) || ["", "", ""], p = Number(m[2]) || port; return { host: m[1], port: p, mode: p === 143 || p === 587 || p === 25 ? "starttls" : "tls", user: u } }
    Connections {
        target: Accounts; enabled: s.open && s.step === "espera"
        function onDone(ok, id, error) {
            if (s.askAddress) { s.askAddress = false; if (!ok) s.error = Accounts.errorText(error); s.go("uso", -1); return }
            if (s.turning) { s.turning = false; if (ok) s.go("uso", 1); else if (error === "direccion") { s.askAddress = true; s.go("datos", 1); focusT.restart() } else { s.error = Accounts.errorText(error); s.go("uso", -1) } return }
            if (!ok && s.letters && !s.again && error !== "clave" && error !== "microsoft" && error !== "repetida" && error !== "direccion") { const f = Accounts.found; if (f.imap && f.imap.host) { inH.text = f.imap.host + ":" + f.imap.port; outH.text = f.smtp.host + ":" + f.smtp.port } s.manual = true }
            if (!s.letters || ok) pass.text = ""
            if (!ok) { s.error = Accounts.errorText(error); s.go("datos", -1); focusT.restart(); return }
            if (s.again) { s.again = false; s.go("uso", 1); return }
            s.cid = id; s.added(id); if (s.type === "ics" || s.letters) { s.open = false; return } s.go("uso", 1)
        }
    }
    property bool turning: false
    function turnMail(v) { error = ""; if (!v) { Accounts.set(cid, { mail: false }); return } if (type === "correo") { Accounts.set(cid, { mail: true }); return } turning = true; go("espera", 1); Accounts.mailOn(cid) }
    Timer { id: focusT; interval: 260; onTriggered: (s.again ? pass : s.askAddress ? addr : s.letters ? (s.error !== "" && addr.text !== "" ? (s.manual ? inH : pass) : person.text === "" ? person : addr) : server.visible && server.text === "" ? server : s.type === "nextcloud" ? server : user.text === "" ? user : pass).input.forceActiveFocus() }
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durSheet * 0.6) } }
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) s.close(); e.accepted = true }
    SheetScrim { anchors.fill: parent; anchors.topMargin: -s.topInset; level: 0.4 }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    component T: Text { color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; wrapMode: Text.WordWrap }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        width: Math.max(92, bt.implicitWidth + 30); height: 28; radius: 14
        color: primary && enabled ? (bm.pressed ? Theme.accentSelected : Theme.accent) : bm.pressed ? Theme.fillHover : Theme.tileFill; Behavior on color { ColorAnimation { duration: Theme.cPress } }
        opacity: enabled ? 1 : 0.45
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Text { id: bt; anchors.centerIn: parent; text: b.text; color: b.primary && b.enabled ? "white" : b.danger ? Theme.red : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: b.primary ? Font.DemiBold : Font.Normal }
        MouseArea { id: bm; anchors.fill: parent; onClicked: b.clicked() }
        KeyFocus { name: b.text; onPress: b.clicked() }
    }
    component Opt: Item {
        id: op
        property string text
        readonly property string label: text
        property bool on: false
        signal toggled(bool v)
        width: parent.width; height: 38
        T { anchors.verticalCenter: parent.verticalCenter; text: op.text }
        Switch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; on: op.on; onToggled: (v) => op.toggled(v) }
        Line { anchors.bottom: parent.bottom; width: parent.width }
    }
    Swap { id: sw; target: page; shift: 26; onSwap: { s.drawn = s.step; const f = s.turn; s.turn = null; if (f) f() } }
    Rectangle {
        id: card
        width: Math.min(420, s.width - 24); height: Math.ceil(page.height) + 40; radius: Theme.sheetRadius
        anchors.horizontalCenter: parent.horizontalCenter
        y: s.open ? 20 : -40
        Behavior on y { NumberAnimation { duration: Theme.d(Theme.durSheet); easing: Theme.springSmooth } }
        Behavior on height { enabled: s.open && sw.running; NumberAnimation { id: tall; duration: Theme.tSlow; easing: Theme.springSmooth } }
        color: Qt.rgba(Theme.windowBg.r, Theme.windowBg.g, Theme.windowBg.b, 1)
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.popupFill; border.width: 1; border.color: Theme.hairline }
        MouseArea { anchors.fill: parent }
        Item {
            anchors.fill: parent; anchors.margins: 4; clip: tall.running || sw.running
            Column {
                id: page
                x: 16; y: 16; width: parent.width - 32; spacing: 12

                // 1. Elegir el servicio
                T { visible: s.drawn === "elegir"; width: parent.width; text: qsTr("Añadir una cuenta"); font.pixelSize: 15; font.weight: Font.Bold }
                Column {
                    visible: s.drawn === "elegir"; width: parent.width
                    Repeater {
                        model: [["icloud", qsTr("Correo, contactos y calendarios de tu iPhone, iPad y Mac")], ["google", qsTr("Gmail, contactos y Google Calendar")], ["correo", qsTr("Yahoo, tu trabajo, la universidad o tu propio dominio")], ["nextcloud", qsTr("Contactos, calendarios y tareas de tu servidor")],
                                ["caldav", qsTr("Fastmail, Radicale, Synology, trabajo o universidad…")], ["ics", qsTr("Solo lectura: festivos, partidos, turnos…")]].filter(o => s.mail ? ["icloud", "google", "correo"].indexOf(o[0]) >= 0 : s.people ? o[0] !== "correo" && o[0] !== "ics" : true)
                        Rectangle {
                            id: pr
                            required property var modelData
                            required property int index
                            width: parent.width; height: 50; radius: 10; color: prM.pressed ? Theme.fillHover : prM.containsMouse ? Theme.tileFill : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cPress } }
                            Line { visible: pr.index > 0; x: 50; width: parent.width - 50 }
                            AccountTile { x: 6; anchors.verticalCenter: parent.verticalCenter; type: pr.modelData[0] }
                            T { x: 50; y: 8; text: Accounts.typeName(pr.modelData[0]); font.weight: Font.Medium }
                            T { x: 50; y: 26; width: parent.width - 76; wrapMode: Text.NoWrap; elide: Text.ElideRight; text: pr.modelData[1]; font.pixelSize: 11; color: Theme.textSecondary }
                            Icon { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 14; color: Theme.textSecondary }
                            MouseArea { id: prM; anchors.fill: parent; hoverEnabled: true; onClicked: s.choose(pr.modelData[0]) }
                            KeyFocus { name: Accounts.typeName(pr.modelData[0]); onPress: s.choose(pr.modelData[0]) }
                        }
                    }
                }

                // 2. Los datos
                Row {
                    visible: s.drawn === "datos" || s.drawn === "uso"; spacing: 12
                    AccountTile { type: s.type; size: 40 }
                    Column { anchors.verticalCenter: parent.verticalCenter; spacing: 1
                             T { width: page.width - 52; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: s.drawn === "uso" ? s.acc.name || "" : Accounts.typeName(s.type); font.pixelSize: 15; font.weight: Font.Bold }
                             T { visible: text !== ""; width: page.width - 52; elide: Text.ElideRight; wrapMode: Text.NoWrap; text: s.drawn === "uso" || s.again ? s.acc.user || "" : ""; font.pixelSize: 12; color: Theme.textSecondary } }
                }
                T { visible: s.drawn === "datos" && text !== ""; width: parent.width; color: Theme.textSecondary; font.pixelSize: 12
                    text: s.askAddress ? qsTr("¿Cuál es tu dirección de iCloud? Está en Ajustes ▸ tu nombre ▸ iCloud ▸ Mail de tu iPhone.") : s.letters ? (s.again ? "" : s.manual ? qsTr("Con el puerto detrás si no es el normal, por ejemplo «imap.ejemplo.com:993».") : qsTr("Con la dirección basta: BC OS busca los servidores. Muchos proveedores piden una «contraseña de aplicación» en vez de la de siempre."))
                        : s.type === "icloud" ? qsTr("Apple no deja usar aquí la contraseña de tu cuenta: hay que crear una contraseña de app. Es un momento y solo se hace una vez. Los recordatorios de iCloud no se pueden sincronizar: Apple solo los abre en sus equipos.")
                        : s.type === "google" ? qsTr("Google pide una contraseña de aplicación (con la verificación en dos pasos activada). Si tu cuenta no la admite, añade el calendario por suscripción con su «dirección secreta en formato iCal».")
                        : s.type === "nextcloud" ? qsTr("Escribe la dirección de tu Nextcloud: se abrirá en el navegador para que inicies sesión allí.")
                        : s.type === "ics" ? qsTr("Pega la dirección del calendario (termina en .ics o empieza por webcal://).") : qsTr("Con la dirección del servidor basta: BC OS encuentra los calendarios.") }
                SheetField { id: person; visible: s.drawn === "datos" && s.letters && !s.again; labelW: 92; label: qsTr("Tu nombre"); hint: qsTr("Como lo verán los demás"); onAccepted: addr.input.forceActiveFocus(); onRejected: s.close() }
                SheetField { id: addr; visible: s.drawn === "datos" && (s.letters && !s.again || s.askAddress); labelW: 92; label: qsTr("Correo"); hint: s.askAddress ? "nombre@icloud.com" : "nombre@ejemplo.com"; onAccepted: s.askAddress ? s.enter() : pass.input.forceActiveFocus(); onRejected: s.close() }
                SheetField { id: server; visible: s.drawn === "datos" && !s.again && (s.type === "nextcloud" || s.type === "caldav" || s.type === "ics"); labelW: s.type === "ics" ? 0 : 92; label: qsTr("Servidor"); hint: s.type === "ics" ? "https://…/calendario.ics" : s.type === "nextcloud" ? "nube.ejemplo.com" : "caldav.ejemplo.com"
                             onAccepted: s.type === "caldav" ? user.input.forceActiveFocus() : s.enter(); onRejected: s.close() }
                SheetField { id: user; visible: s.drawn === "datos" && !s.again && !s.askAddress && (s.letters && s.manual || s.type === "icloud" || s.type === "google" || s.type === "caldav"); labelW: 92; label: s.type === "caldav" || s.letters ? qsTr("Usuario") : qsTr("Correo"); hint: s.letters ? addr.text : s.type === "caldav" ? "" : s.type === "icloud" ? "nombre@icloud.com" : "nombre@gmail.com"
                             onAccepted: pass.input.forceActiveFocus(); onRejected: s.close() }
                SheetField { id: pass; visible: s.drawn === "datos" && !s.askAddress && (s.again || s.letters || s.type === "icloud" || s.type === "google" || s.type === "caldav"); labelW: 92; label: qsTr("Contraseña"); hint: s.type === "icloud" || s.type === "google" ? "xxxx-xxxx-xxxx-xxxx" : ""; input.echoMode: TextInput.Password
                             onAccepted: s.enter(); onRejected: s.close() }
                SheetField { id: inH; visible: s.drawn === "datos" && s.letters && s.manual && !s.again; labelW: 92; label: qsTr("Entrada"); hint: "imap.ejemplo.com"; onAccepted: outH.input.forceActiveFocus(); onRejected: s.close() }
                SheetField { id: outH; visible: inH.visible; labelW: 92; label: qsTr("Salida"); hint: "smtp.ejemplo.com"; onAccepted: s.enter(); onRejected: s.close() }
                T { visible: s.drawn === "datos" && s.letters && !s.manual && !s.again; x: 92; text: qsTr("Escribir los servidores a mano…"); color: Theme.accent; font.pixelSize: 12; Under { on: mnM.containsMouse }
                    MouseArea { id: mnM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: s.shift(() => { s.manual = true; inH.input.forceActiveFocus() }) } KeyFocus { name: parent.text; onPress: mnM.clicked(null) } }
                T { visible: s.drawn === "datos" && !s.askAddress && (s.type === "icloud" || s.type === "google"); x: 92; text: qsTr("Crear una contraseña de app…"); color: Theme.accent; font.pixelSize: 12; Under { on: lkM.containsMouse }
                    MouseArea { id: lkM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quick.open(s.type === "icloud" ? "https://account.apple.com/account/manage" : "https://myaccount.google.com/apppasswords") }
                    KeyFocus { name: parent.text; onPress: lkM.clicked(null) } }
                Desplegable { open: s.drawn === "datos" && s.error !== ""; T { width: parent.width; text: s.errorSeen; color: Theme.red; font.pixelSize: 12 } }

                // 3. Mientras se entra
                Column {
                    visible: s.drawn === "espera"; width: parent.width; spacing: 14; topPadding: 26; bottomPadding: 14
                    Spinner { anchors.horizontalCenter: parent.horizontalCenter; running: parent.visible }
                    T { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.textSecondary; text: s.type === "nextcloud" && !s.again || s.type === "google" && Accounts.google ? qsTr("Termina de iniciar sesión en el navegador. Esta ventana seguirá sola.") : qsTr("Entrando en tu cuenta…") }
                }

                // 4. Qué se usa de la cuenta
                T { visible: s.drawn === "uso" && s.acc.error !== undefined && s.acc.error !== ""; width: parent.width; color: Theme.red; font.pixelSize: 12; text: Accounts.errorText(s.acc.error || "") }
                Column {
                    visible: s.drawn === "uso"; width: parent.width
                    Line { width: parent.width }
                    Opt { visible: s.type === "icloud" || s.type === "google" || s.letters; text: qsTr("Correo"); on: s.acc.mail === true; onToggled: (v) => s.turnMail(v) }
                    Opt { visible: !s.letters && s.type !== "ics"; text: qsTr("Contactos"); on: s.acc.contacts === true; onToggled: (v) => Accounts.set(s.cid, { contacts: v }) }
                    Opt { visible: !s.letters; text: qsTr("Calendarios"); on: s.acc.calendars === true; onToggled: (v) => Accounts.set(s.cid, { calendars: v }) }
                    Opt { visible: !s.letters && s.type !== "ics" && s.type !== "icloud" && s.type !== "google"; text: qsTr("Recordatorios"); on: s.acc.reminders === true; onToggled: (v) => Accounts.set(s.cid, { reminders: v }) }
                }
                Desplegable { open: s.drawn === "uso" && s.error !== ""; T { width: parent.width; text: s.errorSeen; color: Theme.red; font.pixelSize: 12 } }
                T { visible: s.drawn === "uso" && s.sure; width: parent.width; font.pixelSize: 12; color: Theme.textSecondary; text: s.letters ? qsTr("Sus mensajes dejarán de verse en este equipo. En el servidor no se borra nada.") : qsTr("Su correo, contactos, calendarios y recordatorios dejarán de verse en este equipo. En el servidor no se borra nada.") }

                Item {
                    width: parent.width; height: 32
                    Row {
                        anchors.bottom: parent.bottom; spacing: 8
                        Btn { visible: s.drawn === "datos" && !s.again; text: qsTr("Atrás"); onClicked: { s.error = ""; if (s.askAddress) { s.askAddress = false; s.go("uso", -1); return } s.go("elegir", -1) } }
                        Btn { visible: s.drawn === "uso" && s.acc.name !== undefined; danger: true; text: s.sure ? qsTr("Eliminar") : qsTr("Eliminar cuenta…"); onClicked: if (!s.sure) s.shift(() => s.sure = true); else { const id = s.cid; s.open = false; Accounts.remove(id) } }
                    }
                    Row {
                        anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 8
                        Btn { visible: s.drawn !== "uso" || s.sure; text: qsTr("Cancelar"); onClicked: if (s.sure) s.shift(() => s.sure = false); else s.close() }
                        Btn { visible: s.drawn === "uso" && !s.sure && s.acc.error === "clave"; text: qsTr("Volver a entrar…"); onClicked: { s.again = true; s.error = ""; s.go("datos", 1); focusT.restart() } }
                        Btn { visible: s.drawn === "datos"; primary: true; text: s.type === "ics" ? qsTr("Suscribirse") : s.type === "nextcloud" && !s.again ? qsTr("Continuar") : qsTr("Entrar"); onClicked: s.enter()
                              enabled: s.again ? pass.text !== "" : s.askAddress ? addr.text.trim() !== "" : s.letters ? addr.text.trim() !== "" && pass.text !== "" && (!s.manual || inH.text.trim() !== "" && outH.text.trim() !== "") : (!server.visible || server.text.trim() !== "") && (!user.visible || user.text.trim() !== "") && (!pass.visible || pass.text !== "") }
                        Btn { visible: s.drawn === "uso" && !s.sure; primary: true; text: qsTr("Listo"); onClicked: s.open = false }
                    }
                }
            }
        }
    }
    SheetGuard { sheet: s }
}
