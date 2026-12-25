import QtQuick
import QtQuick.Window
import BCShell

// Icono de aplicación del tema BC (squircle ya incluido en el SVG).
Item {
    id: root
    property string kind: "archivos"
    property real size: 70
    property bool full: false      // papelera con elementos
    width: size
    height: size

    // Iconos de aplicación: tema MacOS-Like-Dark (Scrimas, sobre MacTahoe de vinceliuice; GPL-3.0).
    readonly property var names: ({
        lanzador: "view-app-grid",
        archivos: "system-file-manager",
        ajustes: "preferences-system",
        monitor: "utilities-system-monitor",
        terminal: "utilities-terminal",
        tienda: "gnome-software",
        navegador: "firefox",
        musica: "multimedia-audio-player",
        papelera: "user-trash",
        notas: "accessories-notes",
        calculadora: "accessories-calculator",
        vista: "multimedia-photo-viewer",
        fotos: "bc-photos",
        copias: "bc-backup",
        contrasenas: "bc-passwords", camara: "bc-camera", correo: "bc-mail", contactos: "bc-contacts"
    })

    Image {
        anchors.fill: parent
        source: (root.kind === "papelera" ? Quick.mini : Theme.app)(":/BCShell/apps/" + (root.kind === "papelera" && root.full ? "user-trash-full" : root.names[root.kind] || "system-file-manager") + ".svg")
        // Nitidez y rendimiento: el SVG se rasteriza al tamaño real (Qt lo multiplica por la escala) redondeado a
        // escalones de 16 px; al ampliar el Dock solo se rasteriza 2-3 veces (y queda en caché), nunca en cada fotograma.
        readonly property int px: Math.max(16, Math.ceil(root.size / 16) * 16)
        sourceSize: Qt.size(px, px)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }
}
