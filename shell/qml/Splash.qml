import QtQuick
import BCShell

// Entrada al escritorio, como en macOS: el fondo elegido se ve desde el primer instante (lo pone el compositor) y no lo
// tapa nada; la barra de menús baja, el Dock sube y los widgets aparecen. Antes había una pantalla oscura con el logo
// encima del fondo: se veía fondo → pantalla oscura → fondo.
Item {
    // Un momento para que barra, Dock y widgets tengan su primer fotograma: el movimiento empieza entero
    Timer { interval: 150; running: AppConfig.splash; onTriggered: { UiState.splashing = false; go.start() } }
    Timer { id: go; interval: 120; onTriggered: intro.start() }
    Timer { interval: 6000; running: AppConfig.splash; onTriggered: { Settings.syncWallpaper(); Settings.syncHours() } }   // con el escritorio ya quieto
    // Seguro: pase lo que pase con la animación, el escritorio queda en su sitio
    Timer { interval: 4500; running: AppConfig.splash; onTriggered: { intro.stop(); UiState.splashing = false; UiState.arrive = 1 } }
    NumberAnimation { id: intro; target: UiState; property: "arrive"; to: 1; duration: Theme.dur(650); easing: Theme.springSmooth }
}
