import QtQuick
import BCShell

// Ventana de autorización (huella o contraseña), como la de macOS: tarjeta estrecha con el símbolo arriba, el mensaje,
// el campo y los botones en cápsula. Los estados vienen de PolkitAgent.
Item {
    id: d
    readonly property string st: PolkitAgent.state
    readonly property bool finger: st === "huella"
    readonly property bool ok: st === "bien"
    readonly property bool wait: st === "comprobando"
    anchors.fill: parent
    readonly property var names: ({ "bc-shell": "BC OS", "bc-store": qsTr("Tienda"), "pkexec": "BC OS", "sh": "BC OS" })
    readonly property string who: names[PolkitAgent.app] || PolkitAgent.app || "BC OS"
    function submit() { if (pw.text === "" || wait || ok) return; PolkitAgent.answer(pw.text); pw.text = "" }
    onStChanged: if (st === "clave") pw.forceActiveFocus()
    Component.onCompleted: { inn.start(); pw.forceActiveFocus() }
    Connections { target: PolkitAgent; function onRejected() { shake.restart(); pw.text = "" } }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.18 * card.t }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Item {
        id: card
        property real t: 0
        property real dx: 0
        NumberAnimation { id: inn; target: card; property: "t"; from: 0; to: 1; duration: Theme.tSlow; easing: Theme.springSnappy }
        SequentialAnimation { id: shake
            NumberAnimation { target: card; property: "dx"; to: -12; duration: 45 } NumberAnimation { target: card; property: "dx"; to: 10; duration: 80 }
            NumberAnimation { target: card; property: "dx"; to: -7; duration: 75 } NumberAnimation { target: card; property: "dx"; to: 4; duration: 65 } NumberAnimation { target: card; property: "dx"; to: 0; duration: 55 } }
        width: 268; height: col.height + 36
        x: Math.round((parent.width - width) / 2 + dx); y: Math.round((parent.height - height) * 0.36 + (1 - t) * 10); opacity: t
        // La misma sombra de 9 trozos que las ventanas: suave y sin coste
        BorderImage { anchors.fill: parent; anchors.margins: -32; source: "qrc:/BCShell/assets/window-shadow.png"; border { left: 72; top: 72; right: 72; bottom: 72 } }
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: Theme.dialogRadius + 1; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.55 : 0.16) }
        Rectangle { anchors.fill: parent; radius: Theme.dialogRadius; color: Theme.gg ? Theme.popupFill : Theme.windowFill; border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.08) }
        Column {
            id: col
            x: 18; y: 18; width: parent.width - 36; spacing: 0
            // Símbolo: huella que late mientras espera y se convierte en una marca verde al acertar
            Item {
                width: parent.width; height: 66
                Item {
                    width: 56; height: 56; anchors.horizontalCenter: parent.horizontalCenter
                    Rectangle { anchors.fill: parent; radius: 28; color: d.ok ? Theme.green : d.finger ? Qt.rgba(1, 0.22, 0.37, Theme.dark ? 0.18 : 0.12) : Theme.fill
                                Behavior on color { ColorAnimation { duration: Theme.tBase } } }
                    Rectangle { visible: d.finger; anchors.centerIn: parent; width: 56 + 22 * pulse.v; height: width; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: Qt.rgba(1, 0.22, 0.37, 0.55 * (1 - pulse.v)) }
                    QtObject { id: pulse; property real v: 0; NumberAnimation on v { running: d.finger && !Theme.reduced; from: 0; to: 1; duration: 1500; loops: Animation.Infinite; easing.type: Easing.OutCubic } }
                    Icon { anchors.centerIn: parent; name: d.finger ? "fingerprint-symbolic" : "system-lock-screen-fill-symbolic"; size: d.finger ? 36 : 28; color: d.finger ? Theme.pink : Theme.textPrimary; opacity: d.ok ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    // Marca de verificación que se dibuja sola
                    Canvas { id: tick; anchors.fill: parent; property real p: d.ok ? 1 : 0; visible: p > 0; Behavior on p { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutCubic } } onPChanged: requestPaint()
                             onPaint: { const c = getContext("2d"); c.clearRect(0, 0, 56, 56); c.strokeStyle = "white"; c.lineWidth = 4.5; c.lineCap = "round"; c.lineJoin = "round"; c.beginPath(); c.moveTo(17, 29.5)
                                        const a = Math.min(1, p / 0.4), b = Math.max(0, (p - 0.4) / 0.6); c.lineTo(17 + 8 * a, 29.5 + 8 * a); if (b > 0) c.lineTo(25 + 15 * b, 37.5 - 18 * b); c.stroke() } }
                }
            }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: d.ok ? qsTr("Autorizado") : qsTr("«%1» quiere hacer cambios").arg(d.who)
                   color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
            Text { topPadding: 6; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 5; elide: Text.ElideRight
                   text: PolkitAgent.message; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            Text { visible: !d.ok; topPadding: 6; bottomPadding: 12; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                   text: PolkitAgent.hint !== "" ? PolkitAgent.hint : d.finger ? qsTr("Pon el dedo en el lector de huellas") : qsTr("Introduce la contraseña de «%1» para permitirlo").arg(PolkitAgent.user)
                   color: PolkitAgent.hint !== "" ? Theme.red : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            Rectangle {
                visible: !d.finger && !d.ok; width: parent.width; height: 28; radius: 8; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : "white"
                border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.12)
                FieldInset { radius: parent.radius; focused: pw.activeFocus }
                TextInput {
                    id: pw; x: 10; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; clip: true; focus: true; enabled: !d.ok
                    echoMode: TextInput.Password; passwordCharacter: "●"; color: Theme.textPrimary; selectionColor: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 13
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    Text { x: 3; visible: parent.text === ""; text: qsTr("Contraseña"); color: Theme.textSecondary; font: parent.font }
                    onAccepted: d.submit()
                    Keys.onEscapePressed: PolkitAgent.cancel()
                }
                CapsMark { input: pw; visible: opacity > 0 && !d.wait; anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter }
                Spinner { visible: d.wait; size: 14; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter }
            }
            Item { visible: !d.ok; width: 1; height: 14 }
            component Btn: Rectangle {
                id: bt
                property string text; property bool main: false
                signal clicked()
                height: 30; radius: 15; opacity: enabled ? 1 : 0.45
                color: main ? (bm.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent) : bm.pressed ? Theme.fillHover : Theme.fill
                Text { anchors.centerIn: parent; text: bt.text; color: bt.main ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                MouseArea { id: bm; anchors.fill: parent; onClicked: bt.clicked() }
                KeyFocus { name: bt.text; onPress: bt.clicked() }
            }
            Column {
                visible: d.finger; width: parent.width; spacing: 8
                Btn { width: parent.width; text: qsTr("Usar contraseña…"); onClicked: { PolkitAgent.usePassword(); pw.forceActiveFocus() } }
                Btn { width: parent.width; text: qsTr("Cancelar"); onClicked: PolkitAgent.cancel() }
            }
            Row {
                visible: !d.finger && !d.ok; width: parent.width; spacing: 8
                Btn { width: (parent.width - 8) / 2; text: qsTr("Cancelar"); enabled: !d.ok; onClicked: PolkitAgent.cancel() }
                Btn { width: (parent.width - 8) / 2; text: qsTr("Permitir"); main: true; enabled: !d.ok && !d.wait && pw.text !== ""; onClicked: d.submit() }
            }
        }
    }
    Keys.onEscapePressed: PolkitAgent.cancel()
}
