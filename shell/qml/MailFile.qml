import QtQuick
import BCShell

// Un adjunto: su icono (o la foto en pequeño), nombre y tamaño. Un clic lo elige, dos lo abren.
Rectangle {
    id: a
    property var f: ({})
    property double mid: 0
    property string label
    property bool removable: false              // mientras se escribe
    property real done: -1                      // descargando
    property string path: f.path || ""
    signal pressed(int button)
    signal opened()
    signal removed()
    readonly property bool pic: f.kind === "image" && path !== ""
    readonly property var glyphs: ({ image: "image-x-generic", pdf: "application-pdf", audio: "audio-x-generic", video: "video-x-generic", mail: "message-rfc822", event: "text-calendar", contact: "text-vcard", zip: "application-zip", file: "text-x-generic" })
    readonly property string glyph: { for (const n of [glyphs[f.kind], "text-x-generic"]) { if (!n) continue; const p = Quick.iconPath(n); if (p !== "") return Quick.mini(p) } return "qrc:/BCShell/apps/text-x-generic.svg" }
    width: 214; height: 52; radius: 11; color: am.pressed ? Theme.fillPressed : am.containsMouse ? Theme.fillHover : Theme.toolFill; border.width: 1; border.color: Theme.toolRim
    Behavior on color { ColorAnimation { duration: Theme.tPress } }
    Item {
        x: 9; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34
        Image { anchors.fill: parent; visible: !a.pic; source: a.pic ? "" : a.glyph; sourceSize: Qt.size(34, 34); asynchronous: true; smooth: true; opacity: a.done >= 0 ? 0.35 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
        Image { anchors.fill: parent; visible: a.pic; source: a.pic ? "image://redonda/6@34/0/" + a.path : ""; sourceSize: Qt.size(34, 34); asynchronous: true; smooth: true; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
        CodeRing { anchors.centerIn: parent; visible: a.done >= 0; size: 22; remain: Math.max(0.02, a.done); period: 1; color: Theme.accent }
    }
    Text { x: 51; y: 9; width: parent.width - x - 12; elide: Text.ElideMiddle; text: a.f.name || ""; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
    Text { x: 51; y: 27; text: a.label; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => a.pressed(m.button); onDoubleClicked: a.opened() }
    Rectangle { visible: a.removable; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: -5; width: 18; height: 18; radius: 9; color: Theme.dark ? "#5A5A5E" : "#8E8E93"; opacity: am.containsMouse || rm.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                Icon { anchors.centerIn: parent; name: "window-close-symbolic"; size: 9; color: "white" } MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: a.removed() } }
    KeyFocus { name: a.f.name || ""; onPress: a.opened() }
    Connections { target: Mail; enabled: a.mid > 0; function onFileProgress(id, s, d) { if (id === a.mid && s === a.f.s) a.done = d } function onFileReady(id, s, p, ok) { if (id === a.mid && s === a.f.s && s !== "") { a.done = -1; if (ok && a.f.kind === "image") a.path = p } } }
}
