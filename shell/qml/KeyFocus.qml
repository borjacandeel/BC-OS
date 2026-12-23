import QtQuick
import BCShell

// Un control que se dibuja a mano, usable sin ratón: se llega con Tab, se pulsa con Espacio o Intro, enseña el marco de
// macOS mientras se usa el teclado y dice su nombre y su estado a los lectores de pantalla.
// Uso, como hijo del control: KeyFocus { name: b.text; onPress: b.clicked() }
Item {
    id: k
    property string name: ""
    property string icon: ""            // sin nombre: el del globo de ayuda del control o el de su icono
    property int role: Accessible.Button
    property bool on: false             // interruptores y casillas
    property real radius: parent && parent.radius !== undefined ? parent.radius : 8
    property real gap: 2
    property bool tab: true             // falso: solo nombre (lo que ya se maneja con otras teclas)
    signal press()
    function known(i) { return i.indexOf("list-add") === 0 ? qsTr("Añadir") : i.indexOf("pan-start") === 0 ? qsTr("Anterior") : i.indexOf("pan-end") === 0 ? qsTr("Siguiente")
                             : i === Icons.search ? qsTr("Buscar") : i.indexOf("window-close") === 0 || i.indexOf("process-stop") === 0 ? qsTr("Cerrar") : "" }
    function tipOf(p) { const l = p ? p.children : []; for (let i = 0; i < l.length; i++) if (l[i].below !== undefined && l[i].text) return l[i].text; return "" }
    anchors.fill: parent
    enabled: parent ? parent.enabled : true
    activeFocusOnTab: tab
    Accessible.role: role
    Accessible.name: name !== "" ? name : tipOf(parent) || known(icon)
    Accessible.focusable: tab
    Accessible.checkable: role === Accessible.CheckBox || role === Accessible.RadioButton
    Accessible.checked: on
    Accessible.onPressAction: press()
    Accessible.onToggleAction: press()
    Keys.onSpacePressed: press()
    Keys.onReturnPressed: press()
    Keys.onEnterPressed: press()
    Loader {
        active: k.activeFocus && AppConfig.keyboardNav
        anchors.fill: parent; anchors.margins: -k.gap - 3
        sourceComponent: Rectangle { color: "transparent"; radius: Math.min(height / 2, k.radius + k.gap + 3); border.width: 3
                                     border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
                                     NumberAnimation on opacity { from: 0; to: 1; duration: Theme.tPress } }
    }
}
