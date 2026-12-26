import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Fondo de pantalla
Column {
    spacing: 10
    Repeater {
        model: [{ t: qsTr("Liquid Glass"), l: ["liquid-abismo.jpg", "liquid-marea.jpg", "liquid-obsidiana.jpg", "liquid-alba.jpg", "liquid-brasa.jpg", "liquid-escarcha.jpg", "liquid-aurora.jpg", "liquid-rocio.jpg", "liquid-eclipse.jpg", "liquid-duna.jpg"] },
                { t: qsTr("Invierno 2026"), l: ["invierno-carambanos.jpg", "invierno-monumental.jpg", "invierno-aurora.jpg", "invierno-copo.jpg", "invierno-ventisca.jpg", "invierno-solsticio.jpg", "invierno-cordillera.jpg", "invierno-pinar.jpg", "invierno-hielo-negro.jpg", "invierno-cascada-helada.jpg", "invierno-orbita-polar.jpg", "invierno-portal.jpg", "invierno-tejido.jpg", "invierno-veintiseis.jpg", "invierno-espejo.jpg", "invierno-prisma.jpg", "invierno-cinta.jpg", "invierno-nevada.jpg", "invierno-fuego-y-hielo.jpg", "invierno-medianoche.jpg"] },
                { t: qsTr("Más fondos"), l: ["dunas-claro.jpg", "bosque-niebla.jpg", "pinar-alba.jpg", "lago-claro.jpg", "nieve.jpg", "salvia.jpg",
                      "bosque-noche.jpg", "aurora-boreal.jpg", "lago-noche.jpg", "bruma-verde.jpg", "luna.jpg",
                      "ondas.jpg", "aurora.jpg", "atardecer.jpg", "rubi.jpg", "bosque.jpg", "carbon.jpg", "noche.jpg", "medianoche.jpg",
                      "amanecer.jpg", "lavanda.jpg", "menta.jpg", "niebla.jpg", "oceano.jpg", "montanas.jpg", "grafito.jpg", "plata.jpg",
                      "dunas.jpg", "dunas-noche.jpg", "esferas.jpg", "esferas-luz.jpg", "anillos.jpg", "cristal.jpg", "seda.jpg", "pliegues.jpg", "bruma.jpg", "nebulosa.jpg", "horizonte.jpg", "colinas.jpg", "arcos.jpg", "cuarzo.jpg", "orbita.jpg", "topografia.jpg", "petalos.jpg", "burbujas.jpg", "cinta.jpg", "eclipse.jpg"] }]
        Column {
            id: wallSet
            required property var modelData
            width: parent.width; spacing: 10
            SettingsApp.Section { text: wallSet.modelData.t }
            Grid {
                id: wallGrid
                columns: Math.max(3, Math.floor((wallSet.width + 12) / 162)); spacing: 12
                readonly property real cellW: (wallSet.width - (columns - 1) * spacing) / columns
                Repeater {
                    model: wallSet.modelData.l
                    Rectangle {
                        required property string modelData
                        readonly property string path: "/usr/share/bc/wallpapers/" + modelData
                        readonly property bool sel: Settings.wallpaper === path || (Settings.wallpaper === "" && modelData === "liquid-abismo.jpg")
                        width: wallGrid.cellW; height: Math.round(width * 9 / 16); clip: true; color: "transparent"
                        property real pick: sel ? 1 : 0
                        Behavior on pick { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
                        Rectangle { anchors.fill: wimg; color: Theme.tileFill }
                        Image { id: wimg; anchors.fill: parent; anchors.margins: 5 * parent.pick
                                opacity: status === Image.Ready ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Theme.tBase } }   // Miniatura precalculada (400 px); si falta, el fondo entero
                                property bool full: false
                                onStatusChanged: if (status === Image.Error && !full) full = true
                                source: win.drawn !== 8 ? "" : full ? "file://" + parent.path : "file:///usr/share/bc/wallpapers/mini/" + modelData
                                // Al tamaño justo de la casilla (con la escala de la pantalla): nítida y sin reescalar al desplazar
                                property int px: 0
                                readonly property int need: win.resizing ? 0 : Math.ceil(parent.width * Math.max(1, Screen.devicePixelRatio))
                                onNeedChanged: if (need > 0) px = need
                                Component.onCompleted: if (px === 0) px = need > 0 ? need : 340
                                sourceSize: Qt.size(px, Math.ceil(px * 10 / 16)); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        // Esquinas redondeadas sin máscara: un marco del color de la ventana tapa las esquinas de la foto
                        Rectangle { anchors.fill: wimg; anchors.margins: -10; radius: 10 + 9 - 3 * parent.pick; color: "transparent"; border.width: 10
                                    border.color: Theme.gg && !win.awake ? Theme.windowBgInactive : Theme.windowFill }
                        // Elegido: anillo del color de acento separado de la foto, como macOS
                        Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.accent; visible: opacity > 0; opacity: parent.pick }
                        MouseArea { anchors.fill: parent; onClicked: Settings.wallpaper = (modelData === "liquid-abismo.jpg" ? "" : parent.path) }
                    }
                }
            }
        }
    }
    SettingsApp.Section { text: qsTr("Salvapantallas") }
    SettingsApp.Group {
        SettingsApp.EnergyRow { label: qsTr("Iniciar el salvapantallas tras"); key: "salvapantallas"; def: 5; mins: [1, 2, 5, 10, 20, 0] }
        SettingsApp.Row2 { label: qsTr("Fondo en movimiento en el salvapantallas y la pantalla de bloqueo"); value: ""
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: Settings.animatedWallpaper; onToggled: (v) => Settings.animatedWallpaper = v } }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("El salvapantallas muestra tu fondo de pantalla acercándose despacio, con la hora. Se quita al mover el ratón o pulsar una tecla. El movimiento necesita aceleración gráfica.") }
}
