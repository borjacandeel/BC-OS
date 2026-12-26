import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Huella y contraseña
Column {
    id: fpPage
    spacing: 10
    readonly property var free: ["right-index-finger", "left-index-finger", "right-thumb", "left-thumb", "right-middle-finger", "left-middle-finger", "right-ring-finger", "left-ring-finger"].filter((f) => Fingerprints.fingers.indexOf(f) < 0)
    SettingsApp.HeaderCard { m: win.pages.find((x) => x.idx === 23); text: qsTr("Autoriza instalaciones y cambios del sistema con el dedo o con tu contraseña.") }
    SettingsApp.Section { text: qsTr("Huellas") }
    SettingsApp.Group {
        Keyed { id: kFin; list: Fingerprints.fingers; key: ""; linger: Theme.tSlow }
        Repeater {
            model: kFin.model
            SettingsApp.Row2 { id: fr; required property string k; required property bool out; readonly property string modelData: k; shown: !out; arrive: !kFin.quiet; label: Fingerprints.nameOf(modelData); value: ""
                   SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Eliminar"); onClicked: Fingerprints.remove(fr.modelData) } }
        }
        SettingsApp.Row2 {
            shown: Fingerprints.enrolling === "" && fpPage.free.length > 0; label: Fingerprints.available ? qsTr("Añadir huella") : qsTr("Este equipo no tiene lector de huellas compatible"); value: ""
            SettingsApp.SmallBtn { visible: Fingerprints.available; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir…"); onClicked: Fingerprints.enroll(fpPage.free[0]) }
        }
        // Registro: la huella se va llenando con cada toque
        Desplegable { open: Fingerprints.enrolling !== ""
        Item {
            width: parent.width; height: 176
            Item {
                width: 76; height: 76; anchors.horizontalCenter: parent.horizontalCenter; y: 16
                Icon { anchors.fill: parent; name: "fingerprint-symbolic"; size: 76; color: Theme.tone(Qt.rgba(1, 1, 1, 0.18), Qt.rgba(0, 0, 0, 0.15)) }
                Item { anchors.bottom: parent.bottom; width: 76; clip: true; height: 76 * Fingerprints.done / Math.max(1, Fingerprints.stages); Behavior on height { NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } }
                       Icon { anchors.bottom: parent.bottom; width: 76; height: 76; name: "fingerprint-symbolic"; size: 76; color: Theme.pink } }
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 102; text: Fingerprints.nameOf(Fingerprints.enrolling); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 121; text: Fingerprints.hint !== "" ? Fingerprints.hint : qsTr("Apoya el dedo en el lector"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
            SettingsApp.SmallBtn { anchors.horizontalCenter: parent.horizontalCenter; y: 143; text: qsTr("Cancelar"); onClicked: Fingerprints.cancel() }
        } }
    }
    Desplegable { open: Fingerprints.enrolling === "" && Fingerprints.hint !== ""; SettingsApp.Hint { width: parent.width; text: Fingerprints.hint } }
    SettingsApp.Section { text: qsTr("Contraseña") }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Contraseña de inicio de sesión"); value: ""
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cambiar…"); onClicked: Launcher.run("bc-terminal", ["-e", "sh", "-c", "passwd; printf '\\n%s ' \"$1\"; read -r _", "sh", qsTr("Pulsa Intro para cerrar.")]) } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("La pantalla de bloqueo y el inicio de sesión siguen pidiendo la contraseña.") }
}
