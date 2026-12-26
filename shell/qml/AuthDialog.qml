import QtQuick
import BCShell

// Ventana de autorización (huella o contraseña), como la de macOS: tarjeta estrecha con el símbolo arriba, el mensaje,
// el campo y los botones en cápsula. Los estados vienen de PolkitAgent.
Item {
    id: d
    property bool open: true                         // al cerrarse se apaga con lo último que decía
    property string st: "clave"
    property string msg
    property string hint
    property string app
    property string user
    function read() { if (!PolkitAgent.active) return; msg = PolkitAgent.message; hint = PolkitAgent.hint; app = PolkitAgent.app; user = PolkitAgent.user; st = PolkitAgent.state }
    Connections { target: PolkitAgent; function onChanged() { d.read() } }
    onOpenChanged: if (!open) { inn.stop(); outn.start() }
    readonly property bool finger: st === "huella"
    readonly property bool ok: st === "bien"
    readonly property bool wait: st === "comprobando"
    anchors.fill: parent
    readonly property var names: ({ "bc-shell": "BC OS", "bc-store": qsTr("Tienda"), "bc-files": qsTr("Archivos"), "bc-settings": qsTr("Ajustes del Sistema"), "bc-photos": qsTr("Fotos"), "bc-backup": qsTr("Copias de seguridad"),
                                 "bc-monitor": qsTr("Monitor de Actividad"), "bc-terminal": qsTr("Terminal"), "bc-terminal-app": qsTr("Terminal"), "pkexec": "BC OS", "sh": "BC OS", "udisksd": "BC OS", "NetworkManager": "BC OS", "systemctl": "BC OS" })
    readonly property string who: names[app] || app || "BC OS"
    function submit() { if (pw.text === "" || wait || ok || !open) return; PolkitAgent.answer(pw.text); pw.text = "" }
    onStChanged: if (st === "clave") Qt.callLater(pw.forceActiveFocus)
    Component.onCompleted: { read(); inn.start(); pw.forceActiveFocus() }
    Connections { target: PolkitAgent; function onRejected() { shake.restart(); pw.text = "" } }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.18 * card.t }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Item {
        id: card
        property real t: 0
        property real dx: 0
        NumberAnimation { id: outn; target: card; property: "t"; to: 0; duration: Theme.d(180); easing.type: Easing.OutQuad }
        NumberAnimation { id: inn; target: card; property: "t"; from: 0; to: 1; duration: Theme.tSlow; easing: Theme.springSnappy }
        SequentialAnimation { id: shake
            NumberAnimation { target: card; property: "dx"; to: -12; duration: Theme.d(45) } NumberAnimation { target: card; property: "dx"; to: 10; duration: Theme.d(80) }
            NumberAnimation { target: card; property: "dx"; to: -7; duration: Theme.d(75) } NumberAnimation { target: card; property: "dx"; to: 4; duration: Theme.d(65) } NumberAnimation { target: card; property: "dx"; to: 0; duration: Theme.d(55) } }
        width: 268; height: Math.ceil(col.height) + 36
        x: Math.round((parent.width - width) / 2 + dx); y: Math.round((parent.height - height) * 0.36 + (1 - t) * 10); opacity: t
        // La misma sombra de 9 trozos que las ventanas: suave y sin coste
        ShadowFrame { anchors.fill: parent; anchors.margins: -32 }
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: Theme.dialogRadius + 1; color: Qt.rgba(0, 0, 0, Theme.mix(0.55, 0.16)) }
        Rectangle { anchors.fill: parent; radius: Theme.dialogRadius; color: Theme.gg ? Theme.popupFill : Theme.windowFill; border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.08)) }
        Column {
            id: col
            x: 18; y: 18; width: parent.width - 36; spacing: 0
            // Símbolo: huella que late mientras espera y se convierte en una marca verde al acertar
            Item {
                width: parent.width; height: 66
                Item {
                    width: 56; height: 56; anchors.horizontalCenter: parent.horizontalCenter
                    Rectangle { anchors.fill: parent; radius: 28; color: d.ok ? Theme.green : d.finger ? Qt.rgba(1, 0.22, 0.37, Theme.mix(0.18, 0.12)) : Theme.fill
                                Behavior on color { ColorAnimation { duration: Theme.cBase } } }
                    Rectangle { opacity: d.finger ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                anchors.centerIn: parent; anchors.alignWhenCentered: false; width: 56 + 22 * pulse.v; height: width; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: Qt.rgba(1, 0.22, 0.37, 0.55 * (1 - pulse.v)) }
                    QtObject { id: pulse; property real v: 0; NumberAnimation on v { running: d.finger && !Theme.reduced; from: 0; to: 1; duration: 1500; loops: Animation.Infinite; easing.type: Easing.OutCubic } }
                    Icon { anchors.centerIn: parent; name: "fingerprint-symbolic"; size: 36; color: Theme.pink; opacity: d.finger ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    Icon { anchors.centerIn: parent; name: "system-lock-screen-fill-symbolic"; size: 28; color: Theme.textPrimary; opacity: d.finger || d.ok ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    // Marca de verificación que se dibuja sola
                    Canvas { id: tick; anchors.fill: parent; property real p: d.ok ? 1 : 0; visible: p > 0; Behavior on p { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutCubic } } onPChanged: requestPaint()
                             onPaint: { const c = getContext("2d"); c.clearRect(0, 0, 56, 56); c.strokeStyle = "white"; c.lineWidth = 4.5; c.lineCap = "round"; c.lineJoin = "round"; c.beginPath(); c.moveTo(17, 29.5)
                                        const a = Math.min(1, p / 0.4), b = Math.max(0, (p - 0.4) / 0.6); c.lineTo(17 + 8 * a, 29.5 + 8 * a); if (b > 0) c.lineTo(25 + 15 * b, 37.5 - 18 * b); c.stroke() } }
                }
            }
            Text { id: ttl; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                   readonly property string now: d.ok ? qsTr("Autorizado") : qsTr("«%1» quiere hacer cambios").arg(d.who)
                   property string shown: ""
                   Component.onCompleted: shown = now
                   onNowChanged: if (shown !== "") ttlSw.run(0)
                   text: shown
                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
            Text { topPadding: 6; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 5; elide: Text.ElideRight
                   text: d.msg; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            // Lo que sobra o falta en cada estado (huella, contraseña, autorizado) se pliega o se despliega, y la tarjeta con ello
            Desplegable { open: !d.ok
            Text { id: tip; topPadding: 6; bottomPadding: 12; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                   readonly property string now: d.hint !== "" ? d.hint : d.finger ? qsTr("Pon el dedo en el lector de huellas") : qsTr("Introduce la contraseña de «%1» para permitirlo").arg(d.user)
                   property string shown: ""
                   property bool bad: false
                   Component.onCompleted: { shown = now; bad = d.hint !== "" }
                   onNowChanged: if (shown !== "" && !d.ok) tipSw.run(0)
                   text: shown
                   color: bad ? Theme.red : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 11 } }
            Desplegable { open: !d.finger && !d.ok; cut: false
            Rectangle {
                width: parent.width; height: 28; radius: 8; color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
                border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), Qt.rgba(0, 0, 0, 0.12))
                FieldInset { radius: parent.radius; focused: pw.activeFocus }
                TextInput {
                    id: pw; x: 10; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; clip: true; focus: true; enabled: !d.ok
                    echoMode: TextInput.Password; passwordCharacter: "●"; color: Theme.textPrimary; selectionColor: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 13
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    FieldHint { x: 3; text: qsTr("Contraseña"); color: Theme.textSecondary; font: parent.font }
                    onAccepted: d.submit()
                    Keys.onEscapePressed: PolkitAgent.cancel()
                }
                CapsMark { input: pw; visible: opacity > 0 && !d.wait; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter }
                Spinner { opacity: d.wait ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                          size: 14; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter }
            } }
            Item { width: 1; height: d.ok ? 0 : 14; Behavior on height { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
            component Btn: Rectangle {
                id: bt
                property string text; property bool main: false
                signal clicked()
                height: 30; radius: 15; opacity: enabled ? 1 : 0.45
                color: main ? (bm.pressed ? Theme.accentSelected : Theme.accent) : bm.pressed ? Theme.fillPressed : bm.containsMouse ? Theme.fillHover : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.cHover } }
                Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                Text { anchors.centerIn: parent; text: bt.text; color: bt.main ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: bt.clicked() }
                KeyFocus { name: bt.text; onPress: bt.clicked() }
            }
            Desplegable { open: d.finger; cut: false; spacing: 8
                Btn { width: parent.width; text: qsTr("Usar contraseña…"); onClicked: { PolkitAgent.usePassword(); pw.forceActiveFocus() } }
                Btn { width: parent.width; text: qsTr("Cancelar"); onClicked: PolkitAgent.cancel() }
            }
            Desplegable { open: !d.finger && !d.ok; cut: false
            Row {
                width: parent.width; spacing: 8
                Btn { width: (parent.width - 8) / 2; text: qsTr("Cancelar"); enabled: !d.ok; onClicked: PolkitAgent.cancel() }
                Btn { width: (parent.width - 8) / 2; text: qsTr("Permitir"); main: true; enabled: d.open && !d.ok && !d.wait && pw.text !== ""; onClicked: d.submit() }
            } }
        }
        Swap { id: ttlSw; target: ttl; onSwap: ttl.shown = ttl.now }
        Swap { id: tipSw; target: tip; onSwap: { tip.shown = tip.now; tip.bad = d.hint !== "" } }
    }
    Keys.onEscapePressed: PolkitAgent.cancel()
}
