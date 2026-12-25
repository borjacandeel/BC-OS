import QtQuick
import BCShell

// Panel de edición de Fotos (derecha) y marco de recorte (sobre la foto). El revelado lo hace PhotoEdit en otro hilo.
Item {
    id: pe
    property var edit                       // PhotoEdit
    property string tab: "ajustar"          // ajustar | filtros | recortar
    property real lock: 0                   // proporción fija del recorte (0 = libre)
    property string lockKey: "libre"
    readonly property var p: edit.params
    onTabChanged: { edit.cropping = tab === "recortar"; if (shown !== tab) { if (visible) tabSw.run(0); else tabSw.now(0) } }
    property string shown: "ajustar"          // lo que se ve: cambia cuando lo anterior ya se ha apagado
    Swap { id: tabSw; target: pages; onSwap: { pe.shown = pe.tab; fl.contentY = 0 } }
    onXChanged: ef.moved++
    function val(k) { return p[k] === undefined ? 0 : p[k] }
    readonly property real photoRatio: edit.ratio                    // con el recorte a la vista, la foto entera
    readonly property var crop: p.recorte ? p.recorte : ({ x: 0, y: 0, w: 1, h: 1 })
    function setLock(k, r) { lockKey = k; lock = r; if (r > 0) { edit.set("recorte", edit.constrain(crop, photoRatio, r)); edit.commit() } }

    component Head: Item {
        id: hd
        property string text
        property var keys: []
        width: parent.width; height: 26
        readonly property bool used: keys.some(k => pe.p[k] !== undefined)
        Text { anchors.bottom: parent.bottom; anchors.bottomMargin: 5; text: hd.text; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
        Item {
            anchors.right: parent.right; width: 24; height: 24; anchors.bottom: parent.bottom; opacity: hd.used ? 1 : 0; enabled: hd.used; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
            Icon { anchors.centerIn: parent; name: "edit-undo-symbolic"; size: 14; color: Qt.rgba(1, 1, 1, 0.7) }
            MouseArea { anchors.fill: parent; onClicked: pe.edit.reset(hd.keys) }
            Tip { text: qsTr("Restablecer") }
        }
    }
    component Adj: PhotoSlider { property string k; value: pe.val(k); onMoved: (v) => pe.edit.set(k, v); onReleased: pe.edit.commit() }

    Flickable {
        id: fl
        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; contentHeight: (pe.shown === "ajustar" ? adjust : pe.shown === "filtros" ? filt : cropCol).height + 24; clip: true; boundsBehavior: Flickable.StopAtBounds
        OverlayScroll { flick: fl }
        EdgeFade { id: ef; flick: fl; color: "#161618" }

        Item {
        id: pages; width: fl.width; height: fl.contentHeight
        // ———— Ajustar ————
        Column {
            id: adjust
            visible: pe.shown === "ajustar"; width: fl.width; spacing: 5
            Rectangle {          // histograma
                width: parent.width; height: 64; radius: 10; color: Qt.rgba(0, 0, 0, 0.28); clip: true
                Repeater { model: 64
                           Rectangle { required property int index; readonly property real k: (adjust.width - 12) / 64
                                       x: 6 + Math.round(index * k); width: 6 + Math.round((index + 1) * k) - x; anchors.bottom: parent ? parent.bottom : undefined; height: Math.round(1 + 54 * Math.sqrt(hist.v[index] || 0)); color: Qt.rgba(1, 1, 1, 0.5) } }
                QtObject { id: hist; property var v: pe.visible ? (pe.edit.preview, pe.edit.histogram()) : [] }
            }
            Head { text: qsTr("Luz"); keys: ["exposicion", "brillantez", "altas", "sombras", "contraste", "brillo", "negro"] }
            Adj { label: qsTr("Brillantez"); k: "brillantez" }
            Adj { label: qsTr("Exposición"); k: "exposicion" }
            Adj { label: qsTr("Altas luces"); k: "altas" }
            Adj { label: qsTr("Sombras"); k: "sombras" }
            Adj { label: qsTr("Brillo"); k: "brillo" }
            Adj { label: qsTr("Contraste"); k: "contraste" }
            Adj { label: qsTr("Punto negro"); k: "negro" }
            Head { text: qsTr("Color"); keys: ["saturacion", "intensidad", "calidez", "tinte"] }
            Adj { label: qsTr("Saturación"); k: "saturacion" }
            Adj { label: qsTr("Intensidad"); k: "intensidad" }
            Adj { label: qsTr("Calidez"); k: "calidez" }
            Adj { label: qsTr("Matiz"); k: "tinte" }
            Head { text: qsTr("Detalle"); keys: ["nitidez", "vineta"] }
            Adj { label: qsTr("Nitidez"); k: "nitidez"; from: 0 }
            Adj { label: qsTr("Viñeta"); k: "vineta"; from: 0 }
        }

        // ———— Filtros ————
        Column {
            id: filt
            visible: pe.shown === "filtros"; width: fl.width; spacing: 10
            Grid {
                columns: 3; spacing: 8
                Repeater {
                    model: [ ["", qsTr("Original")], ["intenso", qsTr("Intenso")], ["intenso-calido", qsTr("Intenso cálido")], ["intenso-frio", qsTr("Intenso frío")], ["dramatico", qsTr("Dramático")],
                             ["dramatico-calido", qsTr("Dram. cálido")], ["dramatico-frio", qsTr("Dram. frío")], ["mono", qsTr("Mono")], ["plata", qsTr("Plata")], ["noir", qsTr("Noir")] ]
                    Item {
                        id: fi
                        required property var modelData
                        readonly property bool on: (pe.p.filtro || "") === modelData[0]
                        width: (filt.width - 16) / 3; height: width + 20
                        Rectangle { width: parent.width; height: width; color: Qt.rgba(1, 1, 1, 0.07) }
                        Image { opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                width: parent.width; height: width; source: pe.visible && pe.shown === "filtros" && pe.edit.ready ? (pe.edit.path, pe.edit.thumb(fi.modelData[0])) : ""; asynchronous: true; smooth: true; fillMode: Image.PreserveAspectCrop }
                        Rectangle { width: parent.width; height: width; color: "transparent"; border.width: 3; border.color: Theme.accent; opacity: fi.on ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                        TextFade { y: parent.width + 5; width: parent.width; elide: Text.ElideRight; text: fi.modelData[1]; color: fi.on ? "white" : Qt.rgba(1, 1, 1, 0.65); Behavior on color { ColorAnimation { duration: Theme.cPress } } font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: fi.on ? Font.DemiBold : Font.Normal }
                        MouseArea { anchors.fill: parent; onClicked: { pe.edit.set("filtro", fi.modelData[0]); pe.edit.commit() } }
                        KeyFocus { name: fi.modelData[1]; onPress: { pe.edit.set("filtro", fi.modelData[0]); pe.edit.commit() } }
                    }
                }
            }
            PhotoSlider { opacity: pe.p.filtro ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                          label: qsTr("Fuerza"); from: 0; value: pe.p.fuerza === undefined ? 1 : pe.p.fuerza; onMoved: (v) => pe.edit.set("fuerza", Math.max(0.01, v)); onReleased: pe.edit.commit() }
        }

        // ———— Recortar ————
        Column {
            id: cropCol
            visible: pe.shown === "recortar"; width: fl.width; spacing: 6
            component Act: Rectangle {
                id: ac
                property string icon; property string text; property bool on: false
                signal clicked()
                width: parent.width; height: 32; radius: 8; color: am.pressed ? Qt.rgba(1, 1, 1, 0.2) : am.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.08)
                Behavior on color { ColorAnimation { duration: Theme.cFast } }
                Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: ac.icon; size: 16; color: "white" }
                Text { x: 36; anchors.verticalCenter: parent.verticalCenter; text: ac.text; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: ac.clicked() }
                KeyFocus { name: ac.text; onPress: ac.clicked() }
            }
            Head { text: qsTr("Enderezar"); keys: ["nivel"] }
            PhotoSlider { label: qsTr("Nivel"); from: -45; to: 45; value: pe.val("nivel"); shown: (Math.round(value * 10) / 10).toLocaleString(Qt.locale(), "f", 1) + "°"; onMoved: (v) => pe.edit.set("nivel", v); onReleased: pe.edit.commit() }
            Item { width: 1; height: 2 }
            Act { icon: "rotate-left-symbolic"; text: qsTr("Girar a la izquierda"); onClicked: pe.edit.rotate() }
            Act { icon: "flip-horizontal-symbolic"; text: qsTr("Voltear"); onClicked: pe.edit.flip() }
            Head { text: qsTr("Proporción"); keys: ["recorte"] }
            Grid {
                columns: 3; spacing: 6
                Repeater {
                    model: [ ["libre", qsTr("Libre"), 0], ["original", qsTr("Original"), -1], ["1", qsTr("Cuadrado"), 1], ["16:9", "16:9", 16 / 9], ["4:3", "4:3", 4 / 3], ["3:2", "3:2", 1.5], ["5:4", "5:4", 1.25], ["9:16", "9:16", 9 / 16], ["3:4", "3:4", 0.75] ]
                    Rectangle {
                        required property var modelData
                        readonly property bool on: pe.lockKey === modelData[0]
                        width: (cropCol.width - 12) / 3; height: 30; radius: 8; color: on ? Theme.accent : rm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                        Behavior on color { ColorAnimation { duration: Theme.cFast } }
                        Text { anchors.centerIn: parent; text: parent.modelData[1]; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: pe.setLock(parent.modelData[0], parent.modelData[2] < 0 ? pe.photoRatio : parent.modelData[2]) }
                        KeyFocus { name: parent.modelData[1]; onPress: pe.setLock(parent.modelData[0], parent.modelData[2] < 0 ? pe.photoRatio : parent.modelData[2]) }
                    }
                }
            }
        }
        }
    }
}
