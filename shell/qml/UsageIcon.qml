import QtQuick
import BCShell

// Icono de una app por su identificador, para Tiempo de uso; si ya no está instalada, uno genérico.
Image {
    id: i
    property string app
    property real size: 24
    readonly property var info: { Apps.count; return Apps.infoFor(app) }
    width: size; height: size; sourceSize: Qt.size(Math.max(32, Math.ceil(size / 16) * 16), Math.max(32, Math.ceil(size / 16) * 16)); fillMode: Image.PreserveAspectFit; asynchronous: true
    LiveIcon { id: li; visible: live; anchors.fill: parent; appId: i.app }      // la hoja de hoy, la hora
    source: li.live ? "" : Theme.app(info.iconPath || Quick.iconPath("application-x-executable") || ":/BCShell/apps/view-app-grid.svg")
}
