import QtQuick
import BCShell

// Frase con una cuenta («Se hará automáticamente en 59 s.»): solo se funde la cifra, el resto se queda quieto
Row {
    id: c
    property string phrase: ""       // ya traducida, con «%1» donde va la cifra
    property int n: 0
    property color color: Theme.textSecondary
    property int size: 14
    readonly property var parts: phrase.split("%1")
    Accessible.role: Accessible.StaticText; Accessible.name: phrase.replace("%1", n)
    Text { text: c.parts[0]; color: c.color; font.family: Theme.fontFamily; font.pixelSize: c.size }
    TextFade { text: String(c.n); tabular: true; color: c.color; font.family: Theme.fontFamily; font.pixelSize: c.size }
    Text { text: c.parts[1] || ""; color: c.color; font.family: Theme.fontFamily; font.pixelSize: c.size }
}
