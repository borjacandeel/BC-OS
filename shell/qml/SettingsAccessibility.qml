import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Accesibilidad
Column {
    spacing: 10
    SettingsApp.HeaderCard { m: win.pages.find(x => x.idx === 15); text: qsTr("Ajusta lo que se ve y cómo se mueve para que BC OS te resulte más cómodo.") }
    SettingsApp.Section { text: qsTr("Visión") }
    SettingsApp.Group {
        SettingsApp.SwRow { label: qsTr("Reducir transparencia"); on: Settings.reduceTransparency; onToggled: (v) => Settings.reduceTransparency = v }
        SettingsApp.SwRow { label: qsTr("Aumentar contraste"); on: Settings.increaseContrast; onToggled: (v) => Settings.increaseContrast = v }
        SettingsApp.SwRow { label: qsTr("Reducir movimiento"); on: Settings.reducedMotion; onToggled: (v) => Settings.reducedMotion = v }
    }
    SettingsApp.Section { text: qsTr("Puntero") }
    SettingsApp.Group {
        id: ptr
        readonly property var sizes: [24, 30, 36, 48, 60, 72, 96]
        readonly property var inks: ["#000000", "#FFFFFF", "#FF453A", "#FF9F0A", "#FFD60A", "#30D158", "#0A84FF", "#BF5AF2", "#FF375F", "#8E8E93"]
        readonly property var inkNames: [qsTr("Negro"), qsTr("Blanco"), qsTr("Rojo"), qsTr("Naranja"), qsTr("Amarillo"), qsTr("Verde"), qsTr("Azul"), qsTr("Morado"), qsTr("Rosa"), qsTr("Gris")]
        // Muestra sobre claro y oscuro, a su tamaño real
        Item {
            width: parent.width; height: Math.max(76, Pointer.size * 4 / 3 + 28); clip: true
            Behavior on height { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
            Row {
                anchors.fill: parent; anchors.margins: 10; spacing: 8
                Repeater { model: ["#FFFFFF", "#1C1C1E", "#3D7BD9"]
                    Rectangle { id: sw3; required property string modelData; width: (parent.width - 16) / 3; height: parent.height; radius: 8; color: modelData; border.width: 1; border.color: Theme.hairline
                        Row { anchors.centerIn: parent
                              // Al cambiar de tamaño crecen; de color, se funden; los que no caben en la tarjeta se apartan
                              Repeater { model: ["default", "pointer", "text"]
                                         Item { id: pit; required property string modelData; required property int index; readonly property real full: Pointer.size * 4 / 3; readonly property int gap: index > 0 ? 14 : 0
                                                property real side: full; Behavior on side { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
                                                property real room: index === 0 || full * (index + 1) + 14 * index <= sw3.width ? 1 : 0; Behavior on room { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutCubic } }
                                                opacity: room; visible: room > 0; width: (side + gap) * room; height: side
                                                PicFade { anchors.right: parent.right; width: pit.side * pit.room; height: pit.side; instant: true
                                                          px: Qt.size(pit.full * 2, pit.full * 2); source: { Pointer.fill; Pointer.outline; return Pointer.image(pit.modelData) } } } } } } }
            }
        }
        SettingsApp.Row2 { label: qsTr("Tamaño del puntero"); rowH: 46
               Row { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                     SettingsApp.Hint { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Normal") }
                     SettingsApp.GSlider { width: 190; ticks: ptr.sizes.length; value: { let b = 0; for (let i = 0; i < ptr.sizes.length; i++) if (ptr.sizes[i] <= Pointer.size) b = i; return b / (ptr.sizes.length - 1) }
                               onMoved: (v) => Pointer.size = ptr.sizes[Math.round(v * (ptr.sizes.length - 1))] }
                     SettingsApp.Hint { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Grande") } } }
        SettingsApp.Row2 { label: qsTr("Color del contorno")
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; options: ptr.inkNames; dots: ptr.inks; current: Math.max(0, ptr.inks.indexOf(Pointer.outline || "#FFFFFF")); onPicked: (i) => Pointer.outline = ptr.inks[i] } }
        SettingsApp.Row2 { label: qsTr("Color del relleno")
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; options: ptr.inkNames; dots: ptr.inks; current: Math.max(0, ptr.inks.indexOf(Pointer.fill || "#000000")); onPicked: (i) => Pointer.fill = ptr.inks[i] } }
        SettingsApp.Row2 { shown: Pointer.custom; label: qsTr("Volver al puntero normal"); SettingsApp.SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Restaurar"); onClicked: Pointer.reset() } }
        SettingsApp.SwRow { shown: Quick.realBlur; label: qsTr("Agitar el puntero del ratón para localizarlo"); on: Settings.shakeCursor; onToggled: (v) => Settings.shakeCursor = v }
    }
}
