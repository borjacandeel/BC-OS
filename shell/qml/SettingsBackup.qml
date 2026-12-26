import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Copias de seguridad en un disco externo
Column {
    id: bkP
    spacing: 10
    property bool adding: false
    property var wipe: null                    // disco que se va a borrar, esperando el sí
    property var doomed: null                  // el último: la tarjeta se pliega aún con su nombre
    onWipeChanged: { if (wipe) { doomed = wipe; opening = null; enc.on = true } ek1.text = ""; ek2.text = ""; if (wipe) ek1.input.forceActiveFocus() }
    // Disco cifrado que se quiere abrir para usarlo sin borrarlo
    property var opening: null
    property string opened: ""
    property bool badKey: false
    property bool barred: false          // ha faltado el permiso, no la contraseña del disco
    property bool trying: false
    onOpeningChanged: { if (opening) { opened = opening.name; wipe = null } okey.text = ""; badKey = false; trying = false; if (opening) okey.input.forceActiveFocus() }
    function openDisk() { if (!opening || okey.text === "" || trying) return; badKey = false; trying = true; Volumes.unlock(opening.id, okey.text, true) }
    Connections { target: Volumes; enabled: bkP.opening !== null
                  function onPasswordNeeded(id, name, wrong) { if (wrong && id === bkP.opening.id) { bkP.trying = false; bkP.barred = false; bkP.badKey = true; okey.input.selectAll(); okey.input.forceActiveFocus() } }
                  function onDenied(id) { if (id === bkP.opening.id) { bkP.trying = false; bkP.barred = true; bkP.badKey = true; okey.input.forceActiveFocus() } }
                  function onUnlocked(id) { bkP.opening = null }
                  function onGone(id) { bkP.opening = null } }
    // Contraseña nueva: ocho letras o más y dos veces igual
    readonly property bool keyOk: !enc.on || (ek1.text.length >= 8 && ek1.text === ek2.text)
    function wipeNow() { if (!wipe || !keyOk) return; const id = wipe.id, key = enc.on ? ek1.text : ""; Backup.erase(id, key); wipe = null }
    property bool leaving: false
    readonly property var every: ["hora", "dia", "semana", "manual"]
    Binding { target: Backup; property: "watching"; value: win.visible && win.page === 28 && (bkP.adding || !Backup.configured || Backup.preparing !== "") }
    Component.onCompleted: if (AppConfig.demo === "copias-borrar") demoW.start()
    Timer { id: demoW; interval: 900; onTriggered: { const d = Backup.disks.find((x) => !x.ready); if (d) bkP.wipe = d } }
    Connections { target: Backup; function onChanged() { if (Backup.configured) { bkP.adding = false; bkP.wipe = null } }
                  // Si se desconecta el disco del que se estaba hablando, su tarjeta se pliega
                  function onDisksChanged() { const here = d => d === null || Backup.disks.some(x => x.id === d.id); if (!here(bkP.wipe)) bkP.wipe = null; if (!here(bkP.opening)) bkP.opening = null } }

    Desplegable { open: !Backup.configured
      SettingsApp.HeaderCard { m: win.subs.find((x) => x.idx === 28)
                 text: qsTr("Guarda una copia automática de tus archivos y ajustes en un disco externo. Si borras o cambias algo sin querer, podrás volver a como estaba.") } }
    // El disco elegido: cuánto ocupa, última copia y, copiando, cómo va
    Desplegable { open: Backup.configured
    Rectangle {
        id: bkD; width: parent.width; height: Math.max(84, bkC.height + 28); radius: 12; color: Theme.cardBg; clip: bkH.running
        property bool live: false; Component.onCompleted: Qt.callLater(() => { live = true })
        Behavior on height { enabled: bkD.live && bkD.visible; NumberAnimation { id: bkH; duration: Theme.tSlow; easing: Theme.springSmooth } }
        Image { x: 16; y: 16; width: 52; height: 52; sourceSize: Qt.size(104, 104); source: "qrc:/BCShell/apps/bc-backup.svg"; opacity: Backup.present ? 1 : 0.55; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
        Column {
            id: bkC; x: 82; y: 16 + Math.max(0, Math.round((52 - height) / 2)); width: parent.width - 98; spacing: 4
            SettingsApp.Label { width: parent.width - 150; elide: Text.ElideRight; text: Backup.diskName; font.pixelSize: 15; font.weight: Font.Bold }
            Text { width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 12; text: Backup.summary
                   color: Backup.state.estado === "error" && !Backup.running ? Theme.orange : Theme.textSecondary }
            Item { visible: Backup.running; width: parent.width; height: 14
                   Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.09))
                               Rectangle { height: 6; radius: 3; color: Theme.accent; width: Math.max(6, parent.width * (Backup.state.pct || 0) / 100); Behavior on width { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutCubic } } } } }
            Text { visible: !Backup.running && Backup.present && Backup.state.total > 0; width: parent.width; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary
                   text: qsTr("%1 disponibles de %2").arg(Monitor.formatBytes(Backup.state.libre || 0)).arg(Monitor.formatBytes(Backup.state.total || 0)) }
            Text { visible: !Backup.present && Backup.lastText !== "" && Backup.state.estado !== "error"; width: parent.width; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary; text: qsTr("El disco no está conectado.") }
            Text { visible: !Backup.running && Backup.oldestText !== ""; width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary
                   text: qsTr("%n copia(s)", "", Backup.state.n || 0) + " · " + qsTr("la más antigua: %1").arg(Backup.oldestText) }
        }
        SettingsApp.SmallBtn { visible: Backup.present || Backup.running; anchors.right: parent.right; anchors.rightMargin: 14; y: 16; text: Backup.running ? qsTr("Parar") : qsTr("Hacer copia ahora"); onClicked: Backup.running ? Backup.stop() : Backup.start() }
    }
    SettingsApp.Group {
        SettingsApp.Row2 { label: qsTr("Hacer copia"); value: ""
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        options: [qsTr("Cada hora"), qsTr("Cada día"), qsTr("Cada semana"), qsTr("A mano")]; current: Math.max(0, bkP.every.indexOf(Backup.every)); onPicked: (i) => Backup.every = bkP.every[i] } }
        SettingsApp.SwRow { visible: SystemStatus.hasBattery; label: qsTr("Copiar también con batería"); on: Backup.onBattery; onToggled: (v) => Backup.onBattery = v }
    }
    SettingsApp.Group {
            SettingsApp.Row2 { rowH: 46; label: qsTr("Recuperar archivos de una copia")
                   SettingsApp.SmallBtn { enabled: Backup.present; opacity: enabled ? 1 : 0.4; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Explorar copias…"); onClicked: Launcher.run("bc-shell", ["--app", "backup"]) } } }

    // Lo que no se copia
    SettingsApp.Section { text: qsTr("No copiar") }
    SettingsApp.Group {
        Keyed { id: kEx; list: Backup.excluded; key: ""; linger: Theme.tSlow }
        Repeater {
            model: kEx.model
            SettingsApp.Row2 { id: exR; required property string k; required property bool out; readonly property string modelData: k; shown: !out; arrive: !kEx.quiet; label: ""
                   Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "folder-symbolic"; size: 16; color: Theme.textSecondary }
                   SettingsApp.Label { x: 38; width: parent.width - 130; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: exR.modelData.replace(Files.placePath("home") + "/", "") }
                   SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Quitar"); onClicked: Backup.exclude(exR.modelData, false) } }
        }
        SettingsApp.Row2 { rowH: 44; label: Backup.excluded.length ? "" : qsTr("Se copia toda la carpeta personal")
               SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir carpeta…"); onClicked: Backup.chooseExcluded(qsTr("Carpetas que no se copian")) } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("La papelera y los archivos temporales de las apps nunca se copian. Se guardan todas las copias del último día, una al día del último mes y una por semana de lo anterior, hasta que se llene el disco.") }
    }

    // Elegir disco
    Desplegable { open: !Backup.configured || bkP.adding
    SettingsApp.Section { text: qsTr("Elige un disco") }
    SettingsApp.Group {
        Keyed { id: kDk; list: Backup.disks; key: "id"; linger: Theme.tSlow }
        Repeater {
            model: kDk.model
            SettingsApp.Row2 { id: dk; required property string k; required property bool out; readonly property var modelData: kDk.map[k]; shown: !out; arrive: !kDk.quiet; rowH: 54; label: ""
                   Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: dk.modelData.locked === true ? Icons.lock : "drive-removable-media-usb-symbolic"; size: 24; color: Theme.textPrimary }
                   Column { x: 50; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 210; spacing: 1
                            SettingsApp.Label { width: parent.width; elide: Text.ElideRight; text: dk.modelData.name; font.weight: Font.Medium }
                            Text { width: parent.width; elide: Text.ElideRight; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; text: dk.modelData.note } }
                   Spinner { opacity: Backup.preparing === dk.modelData.id ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter; size: 16 }
                   Row { enabled: Backup.preparing === ""; opacity: enabled ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                         SettingsApp.SmallBtn { visible: dk.modelData.locked === true; text: qsTr("Abrir…"); onClicked: bkP.opening = dk.modelData }
                         SettingsApp.SmallBtn { text: dk.modelData.ready ? qsTr("Usar") : qsTr("Borrar y usar…"); onClicked: dk.modelData.ready ? Backup.use(dk.modelData.id) : bkP.wipe = dk.modelData } } }
        }
        SettingsApp.Row2 { shown: !Backup.disks.length; rowH: 54; label: ""
               Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "drive-removable-media-usb-symbolic"; size: 24; color: Theme.textSecondary }
               SettingsApp.Label { x: 50; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Conecta un disco externo o un USB"); color: Theme.textSecondary } }
    }
    }
    Desplegable { id: opCard; open: bkP.opening !== null; onMovingChanged: if (open && !moving) win.uncover(opCard)
    Rectangle {
        width: parent.width; height: Math.ceil(opC.height) + 28; radius: 12; color: Theme.cardBg; border.width: 1; border.color: Theme.hairline
        Column {
            id: opC; x: 16; y: 14; width: parent.width - 32; spacing: 10
            SettingsApp.Label { width: parent.width; wrapMode: Text.WordWrap; font.weight: Font.Bold; text: qsTr("«%1» está cifrado").arg(bkP.opened) }
            SheetField { id: okey; labelW: 110; label: qsTr("Contraseña"); caps: true; input.readOnly: bkP.trying; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onEdited: bkP.badKey = false; onAccepted: bkP.openDisk(); onRejected: bkP.opening = null }
            Item { width: parent.width; height: 24
                   Text { anchors.verticalCenter: parent.verticalCenter; x: 110; opacity: bkP.badKey ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                          text: bkP.barred ? qsTr("Sin permiso para abrirlo.") : qsTr("No es esa. Prueba otra vez."); color: Theme.red; font.family: Theme.fontFamily; font.pixelSize: 12 }
                   Row { anchors.right: parent.right; spacing: 8
                         Spinner { anchors.verticalCenter: parent.verticalCenter; size: 14; opacity: bkP.trying ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                         SettingsApp.SmallBtn { text: qsTr("Cancelar"); onClicked: bkP.opening = null }
                         SettingsApp.SmallBtn { text: qsTr("Abrir"); enabled: okey.text !== "" && !bkP.trying; opacity: enabled ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } onClicked: bkP.openDisk() } } }
        }
    }
    }
    // Borrar un disco: con su nombre y su tamaño, y en rojo
    Desplegable { id: wpCard; open: bkP.wipe !== null && Backup.preparing === ""; onMovingChanged: if (open && !moving) win.uncover(wpCard)
    Rectangle {
        width: parent.width; height: Math.ceil(wpC.height) + 28; radius: 12; color: Theme.cardBg; border.width: 1; border.color: Theme.red
        Column {
            id: wpC; x: 16; y: 14; width: parent.width - 32; spacing: 8
            SettingsApp.Label { width: parent.width; wrapMode: Text.WordWrap; font.weight: Font.Bold; text: bkP.doomed ? qsTr("¿Borrar todo lo que hay en «%1»?").arg(bkP.doomed.name) : "" }
            Text { width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                   text: bkP.doomed ? qsTr("Se perderán los archivos de este disco (%1) y no se podrán recuperar. Quedará preparado solo para las copias.").arg(bkP.doomed.sizeText) : "" }
            Item { width: parent.width; height: 28
                   SettingsApp.Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cifrar las copias") }
                   Switch { id: enc; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; on: true; onToggled: (v) => on = v; Accessible.name: qsTr("Cifrar las copias") } }
            Desplegable { open: enc.on
                Column { width: parent.width; spacing: 8
                    SheetField { id: ek1; labelW: 110; label: qsTr("Contraseña"); hint: qsTr("Ocho letras o más"); caps: true; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onAccepted: ek2.input.forceActiveFocus(); onRejected: bkP.wipe = null }
                    SheetField { id: ek2; labelW: 110; label: qsTr("Repítela"); caps: true; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onAccepted: bkP.wipeNow(); onRejected: bkP.wipe = null }
                    // Mientras no valga, dice por qué; en la misma línea
                    Item { id: ekN; width: parent.width; height: ekT.height; readonly property bool off: ek2.text !== "" && !ek1.text.startsWith(ek2.text)
                        Text { width: parent.width; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.red; text: qsTr("Las dos contraseñas no son iguales.")
                               opacity: ekN.off ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        Text { id: ekT; width: parent.width; wrapMode: Text.WordWrap; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary
                               opacity: ekN.off ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                               text: qsTr("Sin ella nadie podrá abrir las copias, tampoco tú: guárdala bien. En este equipo se queda en el llavero y no hay que volver a escribirla.") } }
                } }
            Row { anchors.right: parent.right; spacing: 8
                  SettingsApp.SmallBtn { text: qsTr("Cancelar"); onClicked: bkP.wipe = null }
                  Rectangle { opacity: bkP.keyOk ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } width: Math.ceil(wpT.implicitWidth) + 22; height: 24; radius: 6; color: wpM.pressed ? Qt.darker(Theme.red, 1.2) : Theme.red; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                              Text { id: wpT; anchors.centerIn: parent; text: qsTr("Borrar el disco"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                              MouseArea { id: wpM; anchors.fill: parent; enabled: bkP.keyOk; onClicked: bkP.wipeNow() }
                              KeyFocus { name: wpT.text; enabled: bkP.keyOk; onPress: bkP.wipeNow() } } }
        }
    }
    }
    SettingsApp.Fault { text: Backup.error }
    Desplegable { open: Backup.preparing !== ""; SettingsApp.Hint { width: parent.width; text: qsTr("Preparando el disco. No lo desconectes.") } }
    Desplegable { open: !Backup.configured && Backup.preparing === ""; SettingsApp.Hint { width: parent.width; text: qsTr("Mejor un disco solo para esto y, como mínimo, el doble de grande que lo que quieres guardar.") } }

    Desplegable { open: Backup.configured
    SettingsApp.Group {
            SettingsApp.Row2 { rowH: 46; label: bkP.leaving ? qsTr("¿Dejar de usar «%1»? Las copias no se borran.").arg(Backup.diskName) : ""
                   Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                         SettingsApp.SmallBtn { visible: bkP.leaving; text: qsTr("Cancelar"); onClicked: bkP.leaving = false }
                         SettingsApp.SmallBtn { visible: bkP.leaving; text: qsTr("Dejar de usarlo"); onClicked: { bkP.leaving = false; Backup.forget() } }
                         SettingsApp.SmallBtn { visible: !bkP.leaving; text: bkP.adding ? qsTr("Cancelar") : qsTr("Cambiar de disco…"); onClicked: bkP.adding = !bkP.adding }
                         SettingsApp.SmallBtn { visible: !bkP.leaving && !bkP.adding; text: qsTr("Dejar de usar este disco…"); onClicked: bkP.leaving = true } } } } }
}
