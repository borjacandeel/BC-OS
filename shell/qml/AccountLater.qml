import QtQuick

// AccountSheet que no se carga hasta que se añade una cuenta (abrir la app no paga por ella). Mismos nombres: create(), choose(), open
Loader {
    id: al
    property real topInset: 0
    property bool mail: false
    property bool people: false
    readonly property bool open: !!item && item.open
    active: false; source: "AccountSheet.qml"
    onLoaded: { item.topInset = Qt.binding(() => al.topInset); item.mail = al.mail; item.people = al.people }
    function create() { active = true; item.create() }
    function show(id) { active = true; item.show(id) }
    function choose(t) { create(); item.choose(t) }
}
