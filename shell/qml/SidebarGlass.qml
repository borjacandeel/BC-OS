import QtQuick
import BCShell

// Barra lateral de macOS 27: de borde a borde de la ventana (sin panel flotante ni margen), un tono distinto del
// contenido y con el escritorio desenfocado detrás según el deslizador de Liquid Glass (al máximo, casi opaca).
// Ocupa también la zona de la barra de título (semáforos dentro). Medidas: docs/escritorio/REFERENCIA-MACOS27.md.
Item {
    id: sb
    property bool active: true
    readonly property int inset: 0
    Glass {
        // 1 px: el filo de la ventana queda a la vista
        anchors.fill: parent; anchors.leftMargin: 1; anchors.topMargin: 1; anchors.bottomMargin: 1
        visible: Theme.gg
        radius: Theme.windowRadius - 1
        leftOnly: true; shadow: false; rim: false
        tintColor: Quick.realBlur ? (sb.active ? Theme.sidebarBg : Theme.windowBgInactive) : sb.active ? Theme.sidebarBgTo : Theme.windowBgInactiveTo
        tintBoost: Theme.dark ? Math.max(0.32, 0.46 - Theme.glassAdapt) : 0.5   // en oscuro el tinte ya sube solo sobre fondos claros
    }
    Rectangle { visible: Theme.gg && Theme.firm > 0; opacity: Theme.firm; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.separator }
    Rectangle { visible: !Theme.gg; anchors.fill: parent; color: Theme.sidebarFill }
    Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
}
