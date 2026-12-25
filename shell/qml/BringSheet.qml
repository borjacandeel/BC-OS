import QtQuick
import BCShell

// Traer contraseñas: resultado de importar y, si Firefox tiene contraseña principal, pedirla
SheetCard {
    id: s
    property string step: "espera"         // espera | clave | fin
    property string title: ""
    property string note: ""
    property bool good: true
    sheetWidth: 360
    function firefox() { step = "espera"; pw.text = ""; open = true; Passwords.importFirefox() }
    function ask() { step = "clave"; note = ""; open = true }
    function go() { if (pw.text === "") return; step = "espera"; Passwords.importFirefox(pw.text) }
    function result(added, total, error) {
        if (error === "maestra") { note = pw.text !== "" ? qsTr("Esa no es. Vuelve a probar.") : ""; step = "clave"; open = true; pw.text = ""; Qt.callLater(() => pw.input.forceActiveFocus()); return }
        good = error === ""
        title = !good ? qsTr("No se ha podido importar") : added === 0 ? qsTr("Ya las tenías todas") : qsTr("%n contraseña(s) nueva(s)", "", added)
        note = error === "ilegible" ? qsTr("No se puede leer lo que hay guardado.") : error === "sin-nss" ? qsTr("Falta la biblioteca de Firefox que las descifra («nss»).") : error === "sin-nada" ? qsTr("Ahí no hay contraseñas. Hace falta un archivo CSV exportado de otro navegador o gestor.")
             : added < total && added > 0 ? qsTr("%n ya estaba(n) y no se han repetido.", "", total - added) : added > 0 ? qsTr("Si las has traído de un archivo, bórralo: no va cifrado.") : ""
        step = "fin"; open = true; forceActiveFocus()
    }
    Keys.onReturnPressed: if (step === "fin") open = false
    Column {
        width: s.inner; spacing: 12
        Item { visible: s.step === "espera"; width: parent.width; height: 90; Spinner { anchors.horizontalCenter: parent.horizontalCenter; y: 10; size: 28; running: s.open && s.step === "espera" }
               Text { anchors.horizontalCenter: parent.horizontalCenter; y: 56; text: qsTr("Trayendo las contraseñas…"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 } }
        Icon { visible: s.step === "fin"; anchors.horizontalCenter: parent.horizontalCenter; name: s.good ? "security-ok-symbolic" : "dialog-warning-symbolic"; size: 44; color: s.good ? Theme.green : Theme.orange; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
        Text { visible: s.step !== "espera"; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: s.step === "clave" ? qsTr("Contraseña principal de Firefox") : s.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 17; font.letterSpacing: Theme.track(17); font.weight: Font.Bold }
        Text { visible: s.step !== "espera" && text !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 1.1; text: s.step === "clave" && s.note === "" ? qsTr("Las tuyas están protegidas con ella. Solo se usa para leerlas ahora.") : s.note; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 13 }
        FormField { id: pw; visible: s.step === "clave"; hint: qsTr("Contraseña principal"); onAccepted: s.go(); onRejected: s.open = false }
        Row { visible: s.step !== "espera"; anchors.horizontalCenter: parent.horizontalCenter; spacing: 8; topPadding: 4
              PushBtn { visible: s.step === "clave"; text: qsTr("Cancelar"); onClicked: s.open = false } PushBtn { primary: true; text: s.step === "clave" ? qsTr("Continuar") : qsTr("Aceptar"); onClicked: s.step === "clave" ? s.go() : (s.open = false) } }
    }
}
