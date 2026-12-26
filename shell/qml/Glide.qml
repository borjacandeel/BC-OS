import QtQuick
import BCShell

// Llevar una lista hasta donde haga falta con un desplazamiento corto, en vez de un salto (moverse con las flechas).
//   Glide { id: gl }   …   gl.row(lista, i)      la fila i, entera a la vista (`now`: sin deslizar, al abrir)
//                          gl.to(vista, y)       a esa altura
// Con la tecla apretada, cada paso sigue desde donde va: no se acumulan.
NumberAnimation {
    id: gl
    property real margin: 24            // que no la tape el fundido de los bordes
    property: "contentY"; duration: Theme.tBase; easing: Theme.springSmooth
    function goTo(view, y, now) {
        stop()
        if (now || Theme.reduced || !view.visible) { view.contentY = y; return }
        if (Math.abs(view.contentY - y) < 1) return
        target = view; from = view.contentY; to = y; start()
    }
    function row(view, i, now) {
        stop()
        if (i < 0) return
        const was = view.contentY, m = margin
        view.positionViewAtIndex(i, ListView.Contain)
        const it = view.itemAtIndex(i), first = view.originY - view.topMargin, last = Math.max(first, view.originY + view.contentHeight + view.bottomMargin - view.height)
        let y = view.contentY
        if (it) y = Math.max(first, Math.min(last, it.y < y + m ? it.y - m : it.y + it.height > y + view.height - m ? it.y + it.height - view.height + m : y))
        view.contentY = was; goTo(view, y, now)
    }
}
