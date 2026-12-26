import QtQuick
import BCShell

// Una hoja que se está cerrando ya no oye nada: un segundo Intro o un doble clic repetían la acción (borrar, restaurar, instalar…)
// mientras se apagaba. Va la última dentro de la hoja:  SheetGuard { sheet: s }
MouseArea {
    id: g
    required property Item sheet
    anchors.fill: parent; z: 999; visible: !sheet.open; hoverEnabled: true; acceptedButtons: Qt.AllButtons
    onWheel: (w) => w.accepted = true
    Connections {
        target: g.sheet
        function onOpenChanged() {
            if (g.sheet.open) return
            const i = g.Window.activeFocusItem
            for (let p = i; p; p = p.parent) if (p === g.sheet) { i.focus = false; return }
        }
    }
}
