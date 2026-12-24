import QtQuick
import QtQuick.Shapes
import BCShell

// Aro que se vacía mientras vale un código de verificación; los últimos segundos, en rojo
Item {
    id: r
    property real remain: 30                 // segundos que quedan
    property real period: 30
    property real size: 18
    property color color: remain <= 5.5 ? Theme.red : Theme.accent
    property real part: remain / period
    Behavior on color { ColorAnimation { duration: Theme.tBase } }
    // Entre segundo y segundo avanza seguido; al empezar otro código se vuelve a llenar
    Behavior on part { enabled: !Theme.reduced; NumberAnimation { duration: r.remain > r.period - 1.2 ? Theme.tSlow : 1000; easing.type: r.remain > r.period - 1.2 ? Easing.OutCubic : Easing.Linear } }
    width: size; height: size
    Shape {
        anchors.fill: parent; antialiasing: true
        ShapePath { fillColor: "transparent"; strokeWidth: r.size * 0.13; strokeColor: Theme.fillPressed
                    PathAngleArc { centerX: r.size / 2; centerY: r.size / 2; radiusX: r.size * 0.42; radiusY: radiusX; startAngle: 0; sweepAngle: 360 } }
        ShapePath { fillColor: "transparent"; strokeWidth: r.size * 0.13; strokeColor: r.color; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: r.size / 2; centerY: r.size / 2; radiusX: r.size * 0.42; radiusY: radiusX; startAngle: -90; sweepAngle: -360 * Math.max(0.001, r.part) } }
    }
}
