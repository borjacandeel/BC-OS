import QtQuick
import BCShell

// Tarjeta de Envío cercano al recibir: pide permiso, enseña el progreso y, al terminar, abre lo recibido
Item {
    id: nc
    readonly property var o: Nearby.offer
    readonly property var i: Nearby.incoming
    readonly property bool asking: !!o.count
    readonly property string st: i.state || ""
    readonly property bool busy: asking || st !== ""
    readonly property int wanted: asking ? 124 : st === "hecho" || st === "error" ? 118 : 88
    function sizeText(b) { return b < 1e6 ? Math.max(1, Math.round(b / 1e3)) + " KB" : b < 1e9 ? (b / 1e6).toFixed(1).replace(".", ",") + " MB" : (b / 1e9).toFixed(2).replace(".", ",") + " GB" }
    function px(v) { return Theme.px(v) }
    Timer { running: nc.st === "hecho" || nc.st === "error"; interval: 9000; onTriggered: Nearby.dismiss() }
    Glass { anchors.fill: parent; radius: nc.px(Theme.cardRadius); tintBoost: 0.3 }
    Rectangle { x: nc.px(14); y: nc.px(15); width: nc.px(38); height: width; radius: width / 2; color: nc.st === "hecho" && !nc.asking ? Theme.green : Theme.blue
                Icon { anchors.centerIn: parent; name: nc.st === "hecho" && !nc.asking ? "object-select-symbolic" : "nearby-share-symbolic"; size: nc.px(Theme.cardRadius); color: "white" } }
    Column {
        x: nc.px(64); y: nc.px(15); width: parent.width - x - nc.px(16); spacing: 2
        Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: nc.px(13); font.weight: Font.Bold
               text: nc.asking ? nc.o.name : nc.st === "hecho" ? qsTr("Recibido de %1").arg(nc.i.name) : nc.st === "error" ? qsTr("Envío cancelado") : qsTr("Recibiendo de %1").arg(nc.i.name) }
        Text { width: parent.width; elide: Text.ElideMiddle; maximumLineCount: 2; wrapMode: nc.asking ? Text.WordWrap : Text.NoWrap; textFormat: Text.PlainText; color: Theme.label; font.family: Theme.font; font.pixelSize: nc.px(13)
               text: nc.asking ? (nc.o.count === 1 ? qsTr("Quiere enviarte «%1» (%2)").arg(nc.o.files[0]).arg(nc.sizeText(nc.o.size)) : nc.o.images ? qsTr("Quiere enviarte %1 fotos (%2)").arg(nc.o.count).arg(nc.sizeText(nc.o.size)) : qsTr("Quiere enviarte %1 archivos (%2)").arg(nc.o.count).arg(nc.sizeText(nc.o.size)))
                     : nc.st === "hecho" ? (nc.i.count === 1 ? qsTr("Guardado en Descargas") : qsTr("%1 archivos en Descargas").arg(nc.i.count)) : nc.st === "error" ? qsTr("No ha llegado todo") : qsTr("%1 %").arg(Math.round((nc.i.progress || 0) * 100)) }
    }
    Rectangle {      // progreso
        visible: !nc.asking && nc.st === "recibiendo"; x: nc.px(64); y: nc.px(60); width: parent.width - x - nc.px(40); height: nc.px(6); radius: height / 2; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.12)
        Rectangle { height: parent.height; radius: height / 2; width: Math.max(height, parent.width * (nc.i.progress || 0)); color: Theme.accent; }
    }
    component B: Rectangle {
        id: b; property string text; property bool main: false; signal clicked()
        height: nc.px(28); radius: height / 2; color: main ? (bm.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent) : bm.pressed ? Qt.rgba(0.5, 0.5, 0.5, 0.45) : Qt.rgba(0.5, 0.5, 0.5, 0.26)
        Text { anchors.centerIn: parent; text: b.text; color: b.main ? "white" : Theme.label; font.family: Theme.font; font.pixelSize: nc.px(13); font.weight: Font.Medium }
        MouseArea { id: bm; anchors.fill: parent; onClicked: b.clicked() }
        KeyFocus { name: b.text; onPress: b.clicked() }
    }
    Icon { visible: !nc.asking && nc.st === "recibiendo"; anchors.right: parent.right; anchors.rightMargin: nc.px(14); y: nc.px(55); name: "window-close-symbolic"; size: nc.px(15); color: Theme.labelSecondary; MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: Nearby.cancelReceive() } }
    Row {
        visible: nc.asking || nc.st === "hecho" || nc.st === "error"; x: nc.px(14); anchors.bottom: parent.bottom; anchors.bottomMargin: nc.px(13); spacing: nc.px(8)
        readonly property real half: (nc.width - nc.px(36)) / 2
        B { width: parent.half; text: nc.asking ? qsTr("Rechazar") : qsTr("Cerrar"); onClicked: nc.asking ? Nearby.answer(false) : Nearby.dismiss() }
        B { width: parent.half; main: true; visible: nc.asking || nc.st === "hecho"; text: nc.asking ? qsTr("Aceptar") : qsTr("Mostrar"); onClicked: { if (nc.asking) Nearby.answer(true); else { Launcher.run("bc-shell", ["--app", "files", "--open", nc.i.path.substring(0, nc.i.path.lastIndexOf("/"))]); Nearby.dismiss() } } }
    }
}
