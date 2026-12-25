import QtQuick
import BCShell

// Tarjeta de Envío cercano al recibir: pide permiso, enseña el progreso y, al terminar, abre lo recibido
Item {
    id: nc
    property var o: Nearby.offer
    property var i: Nearby.incoming
    readonly property bool asking: !!o.count
    readonly property string st: i.state || ""
    readonly property bool busy: asking || st !== ""
    property int wanted: 88
    Binding on wanted { when: nc.busy; value: nc.asking ? 124 : nc.st === "hecho" || nc.st === "error" ? 118 : 88; restoreMode: Binding.RestoreNone }
    function sizeText(b) { return b < 1e6 ? Math.max(1, Math.round(b / 1e3)) + " KB" : b < 1e9 ? (b / 1e6).toFixed(1).replace(".", ",") + " MB" : (b / 1e9).toFixed(2).replace(".", ",") + " GB" }
    function px(v) { return Theme.px(v) }
    // Entra y sale con un fundido; al pasar de pedir permiso a recibir y a terminar, el texto se cruza y el alto se desliza
    opacity: busy ? 1 : 0
    Behavior on opacity { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tSlow : Theme.d(Theme.durMenuClose); easing: Theme.springSmooth } }
    transform: Translate { x: nc.busy ? 0 : nc.px(24); Behavior on x { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } }
    readonly property string phase: asking ? "pide" : st
    property string drawn: ""
    property string asks: "pide"        // qué dicen los botones: al irse no cambian
    onDrawnChanged: if (drawn !== "recibiendo") asks = drawn
    readonly property bool calm: phase === "" || phase === drawn
    property string head
    property string info
    onPhaseChanged: if (phase === "") return; else if (drawn === "" || opacity < 0.05) { drawn = phase; tell() } else saySw.run(0)
    function tell() { if (phase === "" || phase !== drawn) return; head = headNow; info = infoNow }
    onHeadNowChanged: tell()
    onInfoNowChanged: tell()
    Swap { id: saySw; target: say; onSwap: { nc.drawn = nc.phase; nc.tell() } }
    readonly property string headNow: asking ? o.name : st === "hecho" ? qsTr("Recibido de %1").arg(i.name) : st === "error" ? qsTr("Envío cancelado") : st !== "" ? qsTr("Recibiendo de %1").arg(i.name) : ""
    readonly property string infoNow: asking ? (o.count === 1 ? qsTr("Quiere enviarte «%1» (%2)").arg(o.files[0]).arg(sizeText(o.size)) : o.images ? qsTr("Quiere enviarte %1 fotos (%2)").arg(o.count).arg(sizeText(o.size)) : qsTr("Quiere enviarte %1 archivos (%2)").arg(o.count).arg(sizeText(o.size)))
                     : st === "hecho" ? (i.count === 1 ? qsTr("Guardado en Descargas") : qsTr("%1 archivos en Descargas").arg(i.count)) : st === "error" ? qsTr("No ha llegado todo") : qsTr("%1 %").arg(Math.round((i.progress || 0) * 100))
    Timer { running: nc.st === "hecho" || nc.st === "error"; interval: 9000; onTriggered: Nearby.dismiss() }
    Glass { anchors.fill: parent; radius: nc.px(Theme.cardRadius); tintBoost: 0.3 }
    Rectangle { x: nc.px(14); y: nc.px(15); width: nc.px(38); height: width; radius: width / 2; color: nc.drawn === "hecho" ? Theme.green : Theme.blue; Behavior on color { ColorAnimation { duration: Theme.tBase } }
                IconFade { anchors.centerIn: parent; name: nc.drawn === "hecho" ? "object-select-symbolic" : "nearby-share-symbolic"; size: nc.px(Theme.cardRadius); color: "white" } }
    Column {
        id: say; x: nc.px(64); y: nc.px(15); width: parent.width - x - nc.px(16); spacing: 2
        Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: nc.px(13); font.weight: Font.Bold
               text: nc.head }
        Text { width: parent.width; elide: Text.ElideMiddle; maximumLineCount: 2; wrapMode: nc.drawn === "pide" ? Text.WordWrap : Text.NoWrap; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: nc.px(13)
               text: nc.info }
    }
    Rectangle {      // progreso
        opacity: nc.calm && nc.drawn === "recibiendo" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: nc.px(64); y: nc.px(60); width: parent.width - x - nc.px(40); height: nc.px(6); radius: height / 2; color: Theme.tone(Qt.rgba(1, 1, 1, 0.18), Qt.rgba(0, 0, 0, 0.12))
        Rectangle { height: parent.height; radius: height / 2; width: Math.max(height, parent.width * (nc.i.progress || 0)); color: Theme.accent; Behavior on width { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } } }
    }
    component B: Rectangle {
        id: b; property string text; property bool main: false; signal clicked()
        height: nc.px(28); radius: height / 2; color: main ? (bm.pressed ? Theme.accentSelected : Theme.accent) : Qt.rgba(0.5, 0.5, 0.5, bm.pressed ? 0.45 : bm.containsMouse ? 0.34 : 0.26)
        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
        TextFade { anchors.centerIn: parent; text: b.text; color: b.main ? "white" : Theme.label; font.family: Theme.font; font.pixelSize: nc.px(13); font.weight: Font.Medium }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
        KeyFocus { name: b.text; onPress: b.clicked() }
    }
    Icon { opacity: nc.calm && nc.drawn === "recibiendo" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: nc.px(14); y: nc.px(55); name: "window-close-symbolic"; size: nc.px(15); color: Theme.labelSecondary; MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: Nearby.cancelReceive() } }
    Row {
        opacity: nc.calm && nc.drawn !== "recibiendo" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } enabled: nc.phase === nc.drawn; x: nc.px(14); y: nc.px(nc.asks === "pide" ? 83 : 77); spacing: nc.px(8)
        readonly property real half: (nc.width - nc.px(36)) / 2
        B { width: parent.half; text: nc.asks === "pide" ? qsTr("Rechazar") : qsTr("Cerrar"); onClicked: nc.asking ? Nearby.answer(false) : Nearby.dismiss() }
        B { width: parent.half; main: true; visible: nc.asks !== "error"; text: nc.asks === "pide" ? qsTr("Aceptar") : qsTr("Mostrar"); onClicked: { if (nc.asking) Nearby.answer(true); else { Launcher.run("bc-shell", ["--app", "files", "--open", nc.i.path.substring(0, nc.i.path.lastIndexOf("/"))]); Nearby.dismiss() } } }
    }
}
