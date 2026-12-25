import QtQuick
import BCShell

// Cara de alguien en Correo y Contactos: su foto o, sin ella, sus iniciales sobre un color que siempre es el mismo para esa persona.
Item {
    id: f
    property string name
    property string mail
    property string photo
    property real size: 34
    property string glyph: ""                // sin foto, este símbolo en vez de las iniciales (una empresa)
    readonly property string pict: { if (photo !== "" || mail === "") return photo; Contacts.rev; return Contacts.who(mail).photo || "" }     // la de la ficha de Contactos, si la tiene
    readonly property string word: (mail || name || "?").toLowerCase()
    readonly property var tints: [["#74B9FF", "#2E86F0"], ["#FF9F6B", "#F2603A"], ["#7EE08A", "#2FB24C"], ["#C39BFF", "#8E4DF0"], ["#FFCF5C", "#F0980B"], ["#FF8FA8", "#EC3F66"], ["#7FDCD6", "#17A3A3"], ["#B4BECE", "#77849A"]]
    readonly property var tint: { let h = 2166136261; for (let i = 0; i < word.length; ++i) h = Math.imul(h ^ word.charCodeAt(i), 16777619) >>> 0; h = (h ^ (h >>> 13)) >>> 0; return tints[h % tints.length] }
    readonly property string letters: { const l = (name || mail || "").replace(/["'()<>\[\]]/g, "").split(/[\s@._-]+/).filter(x => /[a-z0-9À-ɏͰ-ӿ]/i.test(x[0] || "")); if (!l.length) return ""; const one = l[0][0], two = name && name.indexOf("@") < 0 && l.length > 1 ? l[l.length > 2 && l[1].length < 4 ? 2 : 1][0] : ""; return (one + two).toUpperCase() }
    property bool live: false                // se está escribiendo su nombre: el color y las iniciales cambian fundidos
    property real ring: 0                    // aro del color de la ventana, para caras que se solapan
    width: size; height: size
    Rectangle { visible: f.ring > 0; anchors.fill: parent; anchors.margins: -f.ring; radius: width / 2; color: Theme.windowBg }
    RoundGrad { anchors.fill: parent; visible: pic.opacity < 1; radius: f.size / 2
                property color c0: f.tint[0]; property color c1: f.tint[1]; from: c0; to: c1
                Behavior on c0 { enabled: f.live; ColorAnimation { duration: Theme.cSlow } }
                Behavior on c1 { enabled: f.live; ColorAnimation { duration: Theme.cSlow } } }
    Text { visible: !f.live && f.letters !== "" && f.glyph === "" && pic.opacity < 1; anchors.centerIn: parent; text: f.letters; color: "white"; font.family: Theme.displayFor(20); font.pixelSize: Math.round(f.size * (f.letters.length > 1 ? 0.4 : 0.48)); font.weight: Font.DemiBold; font.letterSpacing: -0.2 }
    Loader { active: f.live; anchors.centerIn: parent; opacity: 1 - pic.opacity
             sourceComponent: TextFade { text: f.glyph === "" ? f.letters : ""; color: "white"; time: Theme.tSlow; font: Qt.font({ family: Theme.displayFor(20), pixelSize: Math.round(f.size * 0.4), weight: Font.DemiBold }) } }
    Icon { visible: (f.letters === "" || f.glyph !== "") && pic.opacity < 1; anchors.centerIn: parent; name: f.glyph !== "" ? f.glyph : "contact-symbolic"; size: Math.round(f.size * 0.56); color: "white" }
    FadeImage { id: pic; anchors.fill: parent; visible: opacity > 0; source: f.pict !== "" ? "image://redonda/" + f.size / 2 + "@" + f.size + "/0/" + f.pict : ""; sourceSize: Qt.size(Math.round(width), Math.round(height)); smooth: true }
}
