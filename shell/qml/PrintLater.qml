import QtQuick

// PrintSheet que no se carga hasta que se imprime algo (abrir la app no paga por ella):
//   PrintLater { id: ps; topInset: … }  …  ps.files([rutas])   |   ps.text(título, texto)
Loader {
    id: pl
    property real topInset: 0
    signal closed()
    anchors.fill: parent; z: 60; active: false; source: "PrintSheet.qml"
    onLoaded: { item.topInset = Qt.binding(() => pl.topInset); item.closed.connect(pl.closed) }
    function files(paths) { active = true; item.files(paths) }
    function text(title, body) { active = true; item.text(title, body) }
}
