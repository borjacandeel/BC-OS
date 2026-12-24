import QtQuick
import BCShell

// Configurar un código de verificación: con el código QR que se ve en la pantalla, con una imagen o escribiendo la clave.
// Si llega un enlace otpauth:// (de una web), se elige a qué contraseña va.
SheetCard {
    id: s
    property string target: ""             // la contraseña a la que va; vacío: por elegir
    property string error: ""
    property bool looking: false
    property var read: ({ ok: false })
    signal added(string id)
    sheetWidth: 420
    function setup(id) { target = id; pick = id; error = ""; key.text = ""; read = { ok: false }; open = true; Qt.callLater(() => key.input.forceActiveFocus()) }
    function attach(url) { setup(""); key.text = url; pick = best() }
    property string pick: ""
    readonly property var choices: Passwords.items.filter(r => !r.deleted && !r.hasCode).sort((a, b) => a.title.localeCompare(b.title))
    function best() {
        const i = (read.issuer || "").toLowerCase().replace(/[^a-z0-9]/g, ""), a = (read.account || "").toLowerCase()
        const near = choices.filter(r => i !== "" && (r.title + (r.host || "")).toLowerCase().replace(/[^a-z0-9]/g, "").indexOf(i) >= 0)
        return ((near.find(r => (r.user || "").toLowerCase() === a) || near[0] || {}).id) || ""
    }
    function parse() { read = Passwords.readCode(key.text); error = key.text.trim() !== "" && !read.ok && key.text.trim().length > 12 ? qsTr("Esa clave no es válida") : "" }
    function save() {
        if (!read.ok) return
        let id = pick
        if (id !== "") Passwords.save({ id: id, otp: read.url }); else id = Passwords.save({ title: read.issuer || read.account || qsTr("Código"), user: read.account || "", otp: read.url })
        open = false; added(id)
    }
    function scan() { looking = true; error = ""; Passwords.scanScreen() }       // si esta ventana lo tapa, se aparta un momento
    Connections { target: Passwords; enabled: s.open; function onScanned(url, error) {
        s.looking = false
        if (url !== "") { key.text = url; if (s.target === "") s.pick = s.best(); return }
        s.error = error === "sin-programa" ? qsTr("Falta el lector de códigos QR (paquete «zbar»)") : error === "otro" ? qsTr("Ese código QR no es de verificación") : qsTr("No se ha visto ningún código QR. Ponlo entero a la vista y vuelve a probar.") } }
    Column {
        width: s.inner; spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 52; height: 52; radius: 13; gradient: Gradient { GradientStop { position: 0; color: "#FFD45E" } GradientStop { position: 1; color: "#F5A800" } } Icon { anchors.centerIn: parent; name: "verification-code-symbolic"; size: 32; color: "white" } }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("Configurar código de verificación"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.letterSpacing: Theme.track(17); font.weight: Font.Bold }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 1.1; text: qsTr("Al activar la verificación en dos pasos, la web enseña un código QR o una clave."); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 8; topPadding: 2
              PushBtn { text: qsTr("Leer el de la pantalla"); enabled: !s.looking; onClicked: s.scan() } PushBtn { text: qsTr("Elegir una imagen…"); onClicked: Passwords.chooseImage(qsTr("Elige la imagen con el código QR")) } }
        FormField { id: key; hint: qsTr("O escribe la clave aquí"); mono: text !== ""; onTextChanged: s.parse(); onAccepted: s.save(); onRejected: s.open = false }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; visible: s.error !== ""; text: s.error; color: Theme.red; font.family: Theme.fontFamily; font.pixelSize: 12 }
        Row { visible: !!s.read.ok; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
              Icon { anchors.verticalCenter: parent.verticalCenter; name: "object-select-symbolic"; size: 15; color: Theme.green }
              Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Ahora mismo: %1").arg((s.read.code || "").replace(/^(\d{3})/, "$1 ")); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold } }
        Row { visible: s.target === ""; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
              Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Guardar en"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 }
              Pick { maxWidth: 240; options: [{ k: "", t: qsTr("Una ficha nueva") }, { sep: true, k: "-", t: "" }].concat(s.choices.map(r => ({ k: r.id, t: r.title + (r.user ? " · " + r.user : "") }))); current: s.pick; onPicked: (k) => s.pick = k } }
        Row { anchors.right: parent.right; spacing: 8; topPadding: 4
              PushBtn { text: qsTr("Cancelar"); onClicked: s.open = false } PushBtn { text: qsTr("Guardar"); primary: true; enabled: !!s.read.ok; onClicked: s.save() } }
    }
}
