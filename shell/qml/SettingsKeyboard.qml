import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Teclado
Column {
    id: kbPage
    spacing: 10
    property string current: Quick.keyboardLayout()
    SettingsApp.Section { text: qsTr("Fuentes de entrada") }
    SettingsApp.Group {
        Repeater {
            model: [ { k: "es", t: qsTr("Español") }, { k: "latam", t: qsTr("Español (Latinoamérica)") }, { k: "us", t: qsTr("Inglés (EE. UU.)") },
                     { k: "gb", t: qsTr("Inglés (Reino Unido)") }, { k: "fr", t: qsTr("Francés") }, { k: "de", t: qsTr("Alemán") },
                     { k: "it", t: qsTr("Italiano") }, { k: "pt", t: qsTr("Portugués") } ]
            SettingsApp.Row2 {
                id: klR
                required property var modelData
                label: modelData.t; value: ""
                SettingsApp.Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; on: kbPage.current === klR.modelData.k }
                MouseArea { anchors.fill: parent; onClicked: if (Quick.setKeyboardLayout(klR.modelData.k)) kbPage.current = klR.modelData.k }
            }
        }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("La distribución se aplica al momento y se recuerda al iniciar sesión. Atajos: Súper+F1.") }
    // Dictado
    SettingsApp.Section { id: dictS; text: qsTr("Dictado")
              // Abierta desde el propio dictado: la página baja hasta aquí
              Timer { interval: 60; running: win.wantDict; onTriggered: { win.wantDict = false; win.revealIn(dictS) } } }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Escribir con la voz"); shown: Dictation.supported
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: Dictation.on; onToggled: (v) => Dictation.on = v } }
        SettingsApp.Row2 { label: qsTr("Dictado no está instalado en este equipo"); shown: !Dictation.supported }
        SettingsApp.Row2 { label: qsTr("Idioma"); shown: Dictation.supported
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        options: Dictation.langs.map(l => l.name); current: Dictation.langs.findIndex(l => l.id === Dictation.lang); onPicked: (i) => Dictation.lang = Dictation.langs[i].id } }
        SettingsApp.Row2 { label: Dictation.progress < 0 ? qsTr("Preparando el idioma…") : qsTr("Descargando el idioma…"); shown: Dictation.loading !== ""
               Rectangle { id: dBar; anchors.right: dStop.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; width: 150; height: 6; radius: 3; color: Theme.fill
                           Rectangle { height: 6; radius: 3; color: Theme.accent; width: Math.max(6, parent.width * (Dictation.progress < 0 ? 1 : Dictation.progress)); opacity: Dictation.progress < 0 ? 0.55 : 1
                                       Behavior on width { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutQuad } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } } } }
               PushBtn { id: dStop; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cancelar"); enabled: Dictation.progress >= 0; onClicked: Dictation.stopInstall() } }
        SettingsApp.Row2 { label: qsTr("Micrófono"); shown: Dictation.supported && Dictation.on
               SettingsApp.PopSel { id: dMic; property var list: []; Component.onCompleted: list = Dictation.microphones(); anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        options: list.map(m => m.name); current: Math.max(0, list.findIndex(m => m.id === Dictation.mic)); onPicked: (i) => Dictation.mic = list[i].id } }
        SettingsApp.Row2 { label: qsTr("Empezar al pulsar Control dos veces"); shown: Dictation.supported && Dictation.on
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: Dictation.doubleControl; onToggled: (v) => Dictation.doubleControl = v } }
        SettingsApp.Row2 { label: qsTr("Puntuación automática"); shown: Dictation.supported && Dictation.on
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: Dictation.punctuation; onToggled: (v) => Dictation.punctuation = v } }
        // Idiomas descargados que no se usan: ocupan sitio
        Keyed { id: dHave; list: Dictation.langs.filter(l => l.installed && l.id !== Dictation.lang); key: "id" }
        Repeater { model: dHave.model
            SettingsApp.Row2 { required property var r; required property bool out; arrive: !dHave.quiet; shown: !out; label: r.name; value: ""
                   SettingsApp.Label { anchors.right: dDel.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Descargado"); color: Theme.textSecondary }
                   PushBtn { id: dDel; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Eliminar"); onClicked: Dictation.remove(r.id) } } }
    }
    SettingsApp.Fault { width: parent.width; text: Dictation.problem === "red" ? qsTr("No se ha podido descargar. Comprueba la conexión.") : Dictation.problem === "sitio" ? qsTr("No hay sitio suficiente en el disco.") : Dictation.problem === "archivo" ? qsTr("La descarga ha llegado dañada. Vuelve a intentarlo.") : "" }
    SettingsApp.Hint { width: parent.width; text: qsTr("Escribe en cualquier app donde tengas el cursor. Lo que dices no sale de este equipo ni se guarda: solo se descarga el idioma, una vez (unos %1 MB). También se empieza con Súper+F5 o en Edición ▸ Empezar a dictar.").arg((Dictation.langs.find(l => l.id === Dictation.lang) || { mb: 40 }).mb) }
    SettingsApp.Section { text: qsTr("Signos que puedes decir"); visible: Dictation.supported }
    Flow {
        width: parent.width; spacing: 6; visible: Dictation.supported
        Repeater {
            // Un solo ejemplo de cada signo, el más corto, y los de uso diario delante
            model: { const c = Dictation.commands(), say = {}, order = [".", ",", "?", "¿", "!", "¡", ":", ";", "…", "\n", "\n\n", "(", ")", "«", "»"]
                     for (let i = 0; i + 1 < c.length; i += 2) { const k = c[i + 1] === ".\n" ? "" : c[i + 1]; if (k !== "" && (!say[k] || c[i].length < say[k].length - 4)) say[k] = c[i] }
                     return order.concat(Object.keys(say).filter(k => order.indexOf(k) < 0)).filter(k => say[k]).map(k => ({ say: say[k], mark: k === "\n" ? "↵" : k === "\n\n" ? "¶" : k })) }
            Rectangle { required property var modelData; width: sm.x + sm.width + 12; height: 28; radius: 14; color: Theme.gg ? Theme.cardBg : Theme.tileFill
                        SettingsApp.Label { id: ss; x: 12; anchors.verticalCenter: parent.verticalCenter; text: modelData.say }
                        SettingsApp.Label { id: sm; x: ss.x + ss.width + 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.mark; color: Theme.accent; font.weight: Font.DemiBold } }
        }
    }
}
