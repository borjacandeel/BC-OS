import QtQuick
import BCShell

// Hoja (sheet) de Archivos: baja desde la barra de herramientas sobre un velo, con título, contenido y dos botones.
// Uso: FileSheet { anchors.fill: parent; open: …; title: …; okText: …; onAccepted: …; onRejected: …; Campo { } }
Item {
    id: s
    property bool open: false
    property string title: ""
    property string okText: qsTr("Aceptar")
    property bool okEnabled: true
    property real sheetW: 380
    property real topInset: 0           // alto de la barra de título, para que el velo la cubra
    default property alias content: body.data
    property string extraText: ""       // botón opcional a la izquierda («Guardar como PDF…»)
    property bool extraEnabled: true
    signal accepted()
    signal rejected()
    signal extraClicked()
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durSheet * 0.6) } }
    component Btn: PushBtn {}
    // Lo que el campo no se queda (Intro, Esc) no llega a la ventana de detrás
    Keys.onPressed: (e) => e.accepted = true
    SheetScrim { anchors.fill: parent; anchors.topMargin: -s.topInset; level: 0.4 }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true; onClicked: s.rejected() }
    // Con la ventana baja, la hoja se arrima arriba, aprieta sus márgenes y, si aún no cabe, lo de dentro se desplaza: los
    // botones están siempre a la vista
    readonly property bool tight: height > 0 && head.height + body.height + 97 > height - 14
    readonly property real roomH: Math.max(60, height - 14 - view.y - (tight ? 52 : 64))      // lo que le queda al contenido
    readonly property real looseH: height - 14 - head.height - 97                                          // lo mismo sin apretar (no depende del contenido)
    ShadowFrame { anchors.fill: sheet; anchors.margins: -32; opacity: 0.6 }
    Rectangle {
        id: sheet
        // Si aparece o se va una línea con la hoja puesta, crece o encoge en vez de saltar
        readonly property real full: view.y + view.height + (s.tight ? 52 : 64)
        property real tall: full
        Behavior on tall { enabled: s.opacity === 1; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        width: Math.min(s.sheetW, s.width - 24); height: Math.round(tall); clip: Math.abs(tall - full) > 0.5; radius: Theme.sheetRadius
        anchors.horizontalCenter: parent.horizontalCenter
        y: s.open ? Math.max(6, Math.min(20, s.height - full - 8)) : -40
        Behavior on y { enabled: s.opacity < 1 || !s.open; NumberAnimation { duration: Theme.d(Theme.durSheet); easing: Theme.springSmooth } }
        color: Qt.rgba(Theme.windowBg.r, Theme.windowBg.g, Theme.windowBg.b, 1)      // opaca: lo de detrás no se trasluce
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.popupFill; border.width: 1; border.color: Theme.hairline }
        MouseArea { anchors.fill: parent }
        Text { id: head; x: 20; y: s.tight ? 14 : 20; width: parent.width - 40; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; text: s.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold }
        Flickable {
            id: view
            x: 14; y: head.y + head.height + (s.tight ? 9 : 13); width: parent.width - 28; height: Math.min(body.height, s.roomH)      // 6 de aire a los lados: el anillo de foco asoma
            contentHeight: body.height; interactive: contentHeight > height + 1; clip: interactive; boundsBehavior: Flickable.StopAtBounds
            Column { id: body; x: 6; width: view.width - 12; spacing: 10 }
        }
        EdgeFade { flick: view; color: Qt.tint(sheet.color, Theme.popupFill) }
        Btn { visible: s.extraText !== ""; x: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: s.tight ? 12 : 18; text: s.extraText; enabled: s.extraEnabled; onClicked: s.extraClicked() }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: s.tight ? 12 : 18; spacing: 8
            Btn { text: qsTr("Cancelar"); onClicked: s.rejected() }
            Btn { text: s.okText; primary: true; enabled: s.okEnabled; onClicked: s.accepted() }
        }
    }
}
