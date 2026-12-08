import QtQuick
import BCShell

// Fondo en movimiento para la pantalla de bloqueo y el salvapantallas (como los fondos aéreos de macOS): la imagen
// se acerca y se desplaza muy despacio (efecto Ken Burns, ida y vuelta) y un brillo suave la cruza de vez en cuando.
// Solo con aceleración gráfica (Hyprland) y sin «Reducir movimiento»; si no, es el fondo quieto de siempre.
Item {
    id: aw
    clip: true
    property string source
    property bool running: true
    // «running» falso con la imagen aún visible (fundido al desbloquear o al iniciar sesión): el movimiento se congela
    // en el fotograma actual, como los fondos aéreos de macOS, en lugar de saltar al encuadre inicial
    readonly property bool can: visible && Settings.animatedWallpaper && !Theme.reducedMotion
                                && (Quick.realBlur || AppConfig.demo.indexOf("fondo-animado") === 0)
    readonly property bool animate: running && can
    property bool started: false
    onAnimateChanged: if (animate) started = true
    onCanChanged: if (!can) started = false
    readonly property bool frozen: started && !running && can
    readonly property real span: 0.022   // desplazamiento máximo (fracción del ancho), dentro del margen del zoom
    Wallpaper {
        id: wp
        width: aw.width; height: aw.height
        source: aw.source
        transform: Translate { id: drift }
        scale: 1
    }
    // 1,05 → 1,12 y de izquierda a derecha en 38 s, y vuelta (con el zoom mínimo nunca asoman los bordes)
    SequentialAnimation {
        running: aw.animate || aw.frozen
        paused: aw.frozen
        loops: Animation.Infinite
        onStopped: { wp.scale = 1; drift.x = 0; drift.y = 0 }
        ParallelAnimation {
            NumberAnimation { target: wp; property: "scale"; from: 1.05; to: 1.12; duration: 38000; easing.type: Easing.InOutSine }
            NumberAnimation { target: drift; property: "x"; from: -aw.width * aw.span; to: aw.width * aw.span; duration: 38000; easing.type: Easing.InOutSine }
            NumberAnimation { target: drift; property: "y"; from: aw.height * aw.span * 0.5; to: -aw.height * aw.span * 0.5; duration: 38000; easing.type: Easing.InOutSine }
        }
        ParallelAnimation {
            NumberAnimation { target: wp; property: "scale"; from: 1.12; to: 1.05; duration: 38000; easing.type: Easing.InOutSine }
            NumberAnimation { target: drift; property: "x"; from: aw.width * aw.span; to: -aw.width * aw.span; duration: 38000; easing.type: Easing.InOutSine }
            NumberAnimation { target: drift; property: "y"; from: -aw.height * aw.span * 0.5; to: aw.height * aw.span * 0.5; duration: 38000; easing.type: Easing.InOutSine }
        }
    }
    // Brillo que cruza en diagonal, muy tenue (luz entre nubes)
    Rectangle {
        id: sheen
        visible: aw.animate || aw.frozen
        width: aw.width * 0.55; height: aw.height * 2.2
        y: -aw.height * 0.6
        rotation: 18
        opacity: 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
            GradientStop { position: 0.5; color: Qt.rgba(1, 0.97, 0.9, 0.07) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
        }
        SequentialAnimation {
            running: aw.animate || aw.frozen
            paused: aw.frozen
            loops: Animation.Infinite
            PauseAnimation { duration: 6000 }
            ParallelAnimation {
                NumberAnimation { target: sheen; property: "x"; from: -aw.width * 0.7; to: aw.width * 1.1; duration: 16000; easing.type: Easing.InOutSine }
                SequentialAnimation {
                    NumberAnimation { target: sheen; property: "opacity"; from: 0; to: 1; duration: 5000; easing.type: Easing.InOutSine }
                    PauseAnimation { duration: 6000 }
                    NumberAnimation { target: sheen; property: "opacity"; to: 0; duration: 5000; easing.type: Easing.InOutSine }
                }
            }
            PauseAnimation { duration: 14000 }
        }
    }
}
