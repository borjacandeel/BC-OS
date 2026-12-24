import QtQuick
import QtQuick.Window
import BCShell

// Raya fina siempre igual de gruesa: con la pantalla al 125 o al 150 %, un «1» suelto sale de 1 o de 2 puntos según dónde caiga.
//   Line { y: 40; width: parent.width }      Line { vertical: true; x: 40; height: parent.height; color: … }
Rectangle {
    id: ln
    property bool vertical: false
    readonly property real k: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property real t: Math.max(1, Math.floor(k)) / k      // el grosor, en puntos enteros de la pantalla
    implicitWidth: 1; implicitHeight: 1
    color: Theme.hairline
    // Con escala y no con «height: 0.67»: el dibujo por software redondea los rectángulos a puntos lógicos enteros, y además
    // pierde lo opaco que no los llena (de ahí el 0,9985)
    opacity: t === 1 ? 1 : 0.9985
    transform: Scale { xScale: ln.vertical ? ln.t : 1; yScale: ln.vertical ? 1 : ln.t }
}
