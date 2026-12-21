import QtQuick
import BCShell

// Icono de una notificación (aviso emergente y Centro de notificaciones): el de la app que avisa. Los avisos del propio
// sistema llevan la placa de BC OS (la misma de «Acerca de»), y una app sin icono, su inicial.
Item {
    id: ni
    property string app: ""
    property string icon: ""
    width: 38; height: width
    // Las apps de BC avisan con su nombre visible («Tienda», «Reloj»…): se traduce a su icono
    readonly property var own: ({ [qsTr("Archivos")]: "bc-files", [qsTr("Tienda")]: "bc-store", [qsTr("Reloj")]: "bc-clock", [qsTr("Calendario")]: "bc-calendar",
                                  [qsTr("Recordatorios")]: "bc-reminders", [qsTr("Notas")]: "bc-notes", [qsTr("Música")]: "bc-music" })
    readonly property bool system: app === "" || app === "BC OS" || app === "bc-shell"
    readonly property string file: Quick.iconPath(icon) || Quick.iconPath(own[app] || "") || (system ? "" : Quick.iconPath(app) || Quick.iconPath(app.toLowerCase().replace(/ /g, "-")))
    Image { anchors.fill: parent; visible: ni.file !== ""; source: ni.file !== "" ? "file://" + ni.file : ""
            sourceSize: Qt.size(ni.width * 2, ni.height * 2); smooth: true; mipmap: true }
    Rectangle {
        anchors.fill: parent; visible: ni.file === ""; radius: width * 0.23; antialiasing: true
        gradient: Gradient { GradientStop { position: 0; color: ni.system ? "#2B2F6E" : Theme.accent }
                             GradientStop { position: 1; color: ni.system ? "#0B1033" : Qt.darker(Theme.accent, 1.25) } }
        Brand { visible: ni.system; anchors.centerIn: parent; logoHeight: ni.height * 0.27; color: "white" }
        Text { visible: !ni.system; anchors.centerIn: parent; text: ni.app.charAt(0).toUpperCase(); color: "white"
               font.family: Theme.font; font.pixelSize: ni.height * 0.47; font.weight: Font.Bold }
    }
}
