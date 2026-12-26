import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Pantallas (como macOS: monitor con el fondo actual y la resolución en una lista agrupada)
Column {
    id: dispPage
    spacing: 10
    property string chosen: Quick.savedDisplayMode()
    property string hz: Quick.savedRefreshRate()
    property string esc: Quick.savedUiScale()
    onVisibleChanged: if (visible) { Quick.listDisplayModes(); chosen = Quick.savedDisplayMode(); hz = Quick.savedRefreshRate() }
    Component.onCompleted: { Quick.listDisplayModes(); chosen = Quick.savedDisplayMode(); hz = Quick.savedRefreshRate() }
    Item {
        width: parent.width; height: 196
        Rectangle {
            id: mon; anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 280; height: 160; radius: 10; color: "#0B0B0D"
            border.width: 4; border.color: Theme.tone("#3A3A3C", "#C7C7CC")
            PicFade { anchors.fill: parent; anchors.margins: 4; fillMode: Image.PreserveAspectCrop; px: Qt.size(560, 0)
                    source: Settings.wallpaper !== "" ? "file://" + Settings.wallpaper : "qrc:/BCShell/assets/wallpaper-default.png" }
        }
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.top: mon.bottom; width: 70; height: 10; radius: 2
                    color: Theme.tone("#3A3A3C", "#C7C7CC") }
        TextFade { width: parent.width; height: implicitHeight; anchors.bottom: parent.bottom; text: dispPage.chosen === "auto" ? qsTr("Pantalla integrada · resolución automática") : qsTr("Pantalla integrada · %1").arg(dispPage.chosen.replace("x", " × "))
               color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
    }
    // Framebuffer de la UEFI (VirtualBox en Mac): la resolución la fija el firmware
    readonly property bool fixedRes: Quick.fixedDisplay()
    SettingsApp.Hint { visible: dispPage.fixedRes; width: parent.width
           text: qsTr("Esta pantalla usa el framebuffer de la UEFI y su resolución la fija la máquina virtual. En VirtualBox, con la máquina apagada: VBoxManage setextradata \"BC OS\" VBoxInternal2/EfiGraphicsResolution 1920x1080") }
    SettingsApp.Section { visible: !dispPage.fixedRes; text: qsTr("Resolución") }
    SettingsApp.Group {
        visible: !dispPage.fixedRes
        Repeater {
            model: ["auto"].concat(Quick.displayModes.length ? Quick.displayModes.slice(0, 10) : ["1280x800", "1440x900", "1600x900", "1920x1080", "2560x1440"])
            delegate: SettingsApp.Row2 {
                required property string modelData
                label: modelData === "auto" ? qsTr("Automática (recomendada)") : modelData.replace("x", " × ")
                value: ""
                SettingsApp.Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                       on: dispPage.chosen === modelData }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { Quick.setDisplayMode(modelData); dispPage.chosen = modelData; hzTimer.restart() } }
            }
        }
    }
    // Las de los MacBook como las pone macOS: la resolución Retina REAL del panel y la escala que da su tamaño
    // «aparente» por defecto (p. ej. Air 13″ M2–M4: 2560 × 1664 a 174 % = parece 1470 × 956). Así se ve igual que
    // en el MacBook (VirtualBox a pantalla completa en el Mac, con «Use Unscaled HiDPI Output»).
    SettingsApp.Section { visible: !dispPage.fixedRes; text: qsTr("Como en un MacBook") }
    SettingsApp.Group {
        visible: !dispPage.fixedRes
        Repeater {
            model: [ { m: "2560x1664", l: "1470x956", e: "1.741", t: qsTr("MacBook Air 13″") },
                     { m: "3024x1964", l: "1512x982", e: "2", t: qsTr("MacBook Pro 14″") },
                     { m: "2880x1864", l: "1710x1112", e: "1.684", t: qsTr("MacBook Air 15″") },
                     { m: "3456x2234", l: "1728x1117", e: "2", t: qsTr("MacBook Pro 16″") } ]
            delegate: SettingsApp.Row2 {
                required property var modelData
                readonly property bool on: dispPage.chosen === modelData.m && dispPage.esc === modelData.e
                label: modelData.t
                value: ""
                Text { anchors.right: parent.right; anchors.rightMargin: parent.on ? 36 : 14; Behavior on anchors.rightMargin { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } anchors.verticalCenter: parent.verticalCenter
                       text: qsTr("parece %1 · %2").arg(modelData.l.replace("x", " × ")).arg(modelData.m.replace("x", " × "))
                       color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                SettingsApp.Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                       on: parent.on }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { dispPage.esc = modelData.e; Quick.setUiScale(modelData.e)
                                         Quick.setDisplayMode(modelData.m); dispPage.chosen = modelData.m; hzTimer.restart() } }
            }
        }
    }
    SettingsApp.Hint { visible: !dispPage.fixedRes; width: parent.width
           text: qsTr("Resolución Retina real con la escala de macOS: textos e iconos del mismo tamaño que en el MacBook y nítidos. Sin aceleración 3D pinta muchos más píxeles; si va lento, elige una resolución de la lista de arriba.") }
    SettingsApp.Section { text: qsTr("Tamaño de la interfaz") }
    SettingsApp.Group {
        SettingsApp.Row2 {
            label: qsTr("Texto e iconos"); value: ""
            SettingsApp.PopSel {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                readonly property var vals: ["auto", "1", "1.25", "1.5", "2"]
                options: [qsTr("Auto"), "100 %", "125 %", "150 %", "200 %"]
                current: vals.indexOf(dispPage.esc)   // escala de un MacBook (1.741…): ninguna marcada
                onPicked: (i) => { dispPage.esc = vals[i]; Quick.setUiScale(vals[i]) }
            }
        }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("«Auto» elige el tamaño según la densidad real de la pantalla (como macOS en una Retina); más grande, más legible; más pequeño, más espacio.") }
    SettingsApp.Section { text: qsTr("Frecuencia de actualización") }
    SettingsApp.Group {
        SettingsApp.Row2 {
            label: qsTr("Frecuencia"); value: ""
            SettingsApp.PopSel {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                readonly property var rates: ["auto"].concat(Quick.refreshRates.slice(0, 5))
                options: rates.map(r => r === "auto" ? qsTr("Máxima") : r + " Hz")
                current: Math.max(0, rates.indexOf(dispPage.hz))
                onPicked: (i) => { dispPage.hz = rates[i]; Quick.setRefreshRate(rates[i]) }
            }
        }
    }
    Timer { id: hzTimer; interval: 1500; onTriggered: Quick.listDisplayModes() }
    SettingsApp.Hint { width: parent.width; text: qsTr("La resolución y la frecuencia elegidas se recuerdan y se aplican en cada inicio. «Automática» usa la nativa del monitor (o el tamaño de la ventana de la máquina virtual); «Máxima», la frecuencia más alta que admita.") }
    // Turno de noche (Night Shift): horario y temperatura
    SettingsApp.Section { text: qsTr("Turno de noche") }
    SettingsApp.Group {
        SettingsApp.Row2 {
            label: qsTr("Programar"); value: ""
            SettingsApp.PopSel {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                options: [qsTr("Desactivado"), qsTr("Del atardecer al amanecer"), qsTr("Personalizado")]
                current: Settings.nightSchedule === "" ? 0 : Settings.nightSchedule === "sol" ? 1 : 2
                onPicked: (i) => Settings.nightSchedule = ["", "sol", "22:00-07:00"][i]
            }
        }
        SettingsApp.Row2 {
            id: nightHours
            readonly property var now: Settings.nightSchedule.split("-")
            property var h: ["22:00", "07:00"]                                // al plegarse, sigue la última
            onNowChanged: if (now.length === 2) h = now
            shown: now.length === 2; label: qsTr("Horario"); value: ""
            Row {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                SettingsApp.Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Desde"); color: Theme.textSecondary }
                SettingsApp.TimeStep { name: qsTr("Desde"); time: nightHours.h[0] || "22:00"; onPicked: (t) => Settings.nightSchedule = t + "-" + nightHours.h[1] }
                SettingsApp.Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Hasta"); color: Theme.textSecondary }
                SettingsApp.TimeStep { name: qsTr("Hasta"); time: nightHours.h[1] || "07:00"; onPicked: (t) => Settings.nightSchedule = nightHours.h[0] + "-" + t }
            }
        }
        SettingsApp.SwRow { label: qsTr("Activar ahora"); on: Settings.mode === "night"; onToggled: (v) => Settings.mode = v ? "night" : "" }
        SettingsApp.Row2 {
            label: qsTr("Temperatura de color"); value: ""
            Row {
                anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                SettingsApp.Label { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Menos cálida"); color: Theme.textSecondary; font.pixelSize: 11 }
                SettingsApp.GSlider { width: 160; value: (5500 - Settings.nightTemp) / 2800; onMoved: (v) => Settings.nightTemp = Math.round((5500 - v * 2800) / 50) * 50 }
                SettingsApp.Label { anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(implicitWidth); text: qsTr("Más cálida"); color: Theme.textSecondary; font.pixelSize: 11 }
            }
        }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("El turno de noche pasa los colores de la pantalla a tonos más cálidos cuando oscurece. El atardecer y el amanecer se calculan con la ciudad del widget del Tiempo.") }
    // BC Adaptive Renderer: un único nivel de calidad para todo el sistema (panel, apps, login y compositor)
    SettingsApp.Section { text: qsTr("Calidad gráfica") }
    SettingsApp.Group {
        SettingsApp.Row2 {
            label: qsTr("Calidad"); value: ""
            SettingsApp.PopSel {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                readonly property var vals: ["auto", "ultra", "alto", "equilibrado", "eficiente", "minimo"]
                options: [qsTr("Automática"), qsTr("Ultra"), qsTr("Alta"), qsTr("Equilibrada"), qsTr("Eficiente"), qsTr("Mínima")]
                current: Math.max(0, vals.indexOf(Render.quality))
                onPicked: (i) => Render.setQuality(vals[i])
            }
        }
        SettingsApp.Row2 { label: qsTr("Nivel en uso"); value: Render.tierName }
        SettingsApp.Row2 { label: qsTr("Gráficos"); value: Render.software ? Render.gpuSummary : Render.gpuSummary + " · " + (Render.backend === "vulkan" ? "Vulkan" : "OpenGL") }
    }
    SettingsApp.Hint { width: parent.width; text: qsTr("«Automática» ajusta los efectos (cristal, desenfoque, sombras, animaciones) al equipo, a la batería y a la temperatura, y baja un nivel si se pierden fotogramas. Sin aceleración 3D no se puede subir por encima de «Eficiente».") }
}
