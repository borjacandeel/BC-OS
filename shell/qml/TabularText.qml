import QtQuick
import BCShell

// Texto con cifras de ancho fijo (como las tabulares de SF Pro en el Reloj y los cronómetros de macOS): con Inter las
// cifras son proporcionales y al contar «bailan». Cada cifra va en una celda del ancho del «0»; el resto de signos, a
// su ancho. Sin font.features (Qt 6.4 no lo tiene).
Row {
    id: tt
    property string text: ""
    property color color: Theme.textPrimary
    property alias font: fm.font
    property bool soft: true            // cada cifra que cambia se funde; en un cronómetro en marcha (centésimas), no
    FontMetrics { id: fm }
    // «fm.font» dentro: advanceWidth() no avisa al cambiar el tamaño y las cifras se quedaban con el ancho viejo (montadas)
    readonly property real digitW: fm.font.pixelSize > 0 ? Math.ceil(fm.advanceWidth("0")) : 0
    Repeater {
        model: tt.text.length          // por número: al cambiar las cifras se reutilizan las celdas (sin recrearlas)
        TextFade {
            required property int index
            readonly property string ch: tt.text.charAt(index)
            readonly property bool digit: ch >= "0" && ch <= "9"
            width: digit ? tt.digitW : implicitWidth
            text: ch; color: tt.color; font: fm.font; quiet: !tt.soft
        }
    }
}
