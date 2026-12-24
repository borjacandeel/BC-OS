import QtQuick
import QtQuick.Window
import BCShell

// Velo detrás de las hojas y alertas de una ventana: más denso arriba, junto a la hoja que baja de la barra de
// título, y que se aclara progresivamente hacia abajo (como el difuminado de macOS).
Rectangle {
    id: sc
    property real level: 0.4
    readonly property real shown: parent ? parent.opacity : 0
    readonly property var win: Window.window
    onShownChanged: if (win && win.veil !== undefined) win.veil = shown
    Component.onDestruction: if (shown > 0 && win && win.veil !== undefined) win.veil = 0
    radius: Theme.radiusWindow
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(Theme.scrim.r, Theme.scrim.g, Theme.scrim.b, Math.min(1, Theme.scrim.a * level * 1.35)) }
        GradientStop { position: 0.55; color: Qt.rgba(Theme.scrim.r, Theme.scrim.g, Theme.scrim.b, Theme.scrim.a * level * 0.85) }
        GradientStop { position: 1.0; color: Qt.rgba(Theme.scrim.r, Theme.scrim.g, Theme.scrim.b, Theme.scrim.a * level * 0.55) }
    }
}
