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
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        width: Math.max(92, bt.implicitWidth + 30); height: 28; radius: 14
        color: primary && enabled ? (bm.pressed ? Theme.accentSelected : Theme.accent) : bm.pressed ? Theme.fillHover : Theme.tileFill
        opacity: enabled ? 1 : 0.45
        Text { id: bt; anchors.centerIn: parent; text: b.text; color: b.primary && b.enabled ? "white" : Theme.textPrimary
               font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: b.primary ? Font.DemiBold : Font.Normal }
        MouseArea { id: bm; anchors.fill: parent; onClicked: b.clicked() }
        KeyFocus { name: b.text; onPress: b.clicked() }
    }
    // Lo que el campo no se queda (Intro, Esc) no llega a la ventana de detrás
    Keys.onPressed: (e) => e.accepted = true
    SheetScrim { anchors.fill: parent; anchors.topMargin: -s.topInset; level: 0.4 }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true; onClicked: s.rejected() }
    Rectangle {
        width: Math.min(s.sheetW, s.width - 24); height: body.y + body.height + 64; radius: Theme.sheetRadius
        anchors.horizontalCenter: parent.horizontalCenter
        y: s.open ? 20 : -40
        Behavior on y { NumberAnimation { duration: Theme.d(Theme.durSheet); easing: Theme.springSmooth } }
        color: Qt.rgba(Theme.windowBg.r, Theme.windowBg.g, Theme.windowBg.b, 1)      // opaca: lo de detrás no se trasluce
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.popupFill; border.width: 1; border.color: Theme.hairline }
        MouseArea { anchors.fill: parent }
        Text { id: head; x: 20; y: 20; width: parent.width - 40; elide: Text.ElideRight; text: s.title; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold }
        Column { id: body; x: 20; y: 50; width: parent.width - 40; spacing: 10 }
        Btn { visible: s.extraText !== ""; x: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; text: s.extraText; enabled: s.extraEnabled; onClicked: s.extraClicked() }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; spacing: 8
            Btn { text: qsTr("Cancelar"); onClicked: s.rejected() }
            Btn { text: s.okText; primary: true; enabled: s.okEnabled; onClicked: s.accepted() }
        }
    }
}
