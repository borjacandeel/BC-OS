import QtQuick
import BCShell

// Contraseña nueva: web, usuario y una contraseña segura ya puesta
SheetCard {
    id: s
    property var makers: []
    signal added(string id)
    sheetWidth: 440
    function create() { site.text = ""; user.text = ""; pass.text = Passwords.generate("segura"); notes.text = ""; open = true; Qt.callLater(() => site.input.forceActiveFocus()) }
    readonly property bool ready: site.text.trim() !== "" && (pass.text !== "" || user.text.trim() !== "")
    function save() {
        if (!ready) return
        const t = site.text.trim(), h = Passwords.host(t), o = { user: user.text.trim(), password: pass.text }
        if (h !== "") o.sites = [t]; else o.title = t
        if (notes.text.trim() !== "") o.notes = notes.text
        open = false; added(Passwords.save(o))
    }
    Column {
        width: s.inner; spacing: 12
        Row { spacing: 12; bottomPadding: 4
              SiteTile { size: 44; glyph: site.text.trim() === "" ? "dialog-password-symbolic" : ""; row: ({ host: Passwords.host(site.text), title: site.text.trim() }) }
              Column { anchors.verticalCenter: parent.verticalCenter; spacing: 1
                       Text { text: qsTr("Contraseña nueva"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.letterSpacing: Theme.track(17); font.weight: Font.Bold }
                       Text { text: qsTr("Se guarda cifrada en este equipo"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 } } }
        FormField { id: site; labelW: 110; label: qsTr("Web o nombre"); hint: "ejemplo.es"; onAccepted: s.save(); onRejected: s.open = false }
        FormField { id: user; labelW: 110; label: qsTr("Usuario"); hint: qsTr("usuario o correo"); onAccepted: s.save(); onRejected: s.open = false }
        FormField { id: pass; labelW: 110; label: qsTr("Contraseña"); mono: true; onAccepted: s.save(); onRejected: s.open = false
                    extra: Pick { plain: true; small: true; options: s.makers; onPicked: (k) => pass.text = Passwords.generate(k); Tip { text: qsTr("Crear una contraseña segura") } } }
        FormField { id: notes; labelW: 110; label: qsTr("Notas"); area: true; onRejected: s.open = false }
        Row { anchors.right: parent.right; spacing: 8; topPadding: 6
              PushBtn { text: qsTr("Cancelar"); onClicked: s.open = false } PushBtn { text: qsTr("Guardar"); primary: true; enabled: s.ready; onClicked: s.save() } }
    }
}
