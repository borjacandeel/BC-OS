import QtQuick
import BCShell

// Tesela de una cuenta en Contraseñas: el icono de la web si Firefox lo tiene; si no, su inicial sobre un color que siempre es
// el mismo para esa web. Sin pedir nada a internet y sin logotipos propios de nadie.
Rectangle {
    id: st
    property var row: ({})
    property real size: 32
    property string glyph: ""              // un símbolo en vez de la inicial (Wi-Fi)
    readonly property bool pic: !!row.icon && glyph === ""
    readonly property string word: row.host || row.title || "?"
    readonly property var tints: [["#5AC8FA", "#0A84FF"], ["#FF9F6B", "#FF5E3A"], ["#7EE08A", "#28B446"], ["#C39BFF", "#8E4DF0"], ["#FFCF5C", "#F59A0B"], ["#FF8FA8", "#F0355F"], ["#7FDCD6", "#0FA3A3"], ["#A9B4C6", "#6B778C"]]
    readonly property var tint: { let h = 2166136261; for (let i = 0; i < word.length; ++i) h = Math.imul(h ^ word.charCodeAt(i), 16777619) >>> 0; h = (h ^ (h >>> 13)) >>> 0; return glyph !== "" ? tints[0] : tints[h % tints.length] }
    width: size; height: size; radius: size * 0.235
    color: pic ? "white" : tint[1]
    gradient: Gradient { GradientStop { position: 0; color: st.pic ? "white" : st.tint[0] } GradientStop { position: 1; color: st.pic ? "white" : st.tint[1] } }
    Text { visible: !st.pic && st.glyph === ""; anchors.centerIn: parent; text: { const m = (st.row.title || st.word).match(/[a-z0-9áéíóúñç]/i); return m ? m[0].toUpperCase() : "•" }
           color: "white"; font.family: Theme.displayFor(20); font.pixelSize: Math.round(st.size * 0.52); font.weight: Font.DemiBold }
    Icon { visible: st.glyph !== ""; anchors.centerIn: parent; name: st.glyph; size: Math.round(st.size * 0.58); color: "white" }
    Image { visible: st.pic; anchors.centerIn: parent; width: Math.round(st.size * 0.66); height: width; asynchronous: false; smooth: true; mipmap: true
            sourceSize: Qt.size(128, 128); source: st.pic ? "image://sitio/" + st.row.host : "" }
    Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 0.5; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14) }
}
