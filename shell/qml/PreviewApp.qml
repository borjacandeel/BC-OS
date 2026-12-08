import QtQuick
import BCShell

// Vista previa (como la de macOS): abre imágenes (y texto) de la carpeta, miniaturas en la barra lateral,
// zoom (ajustar / tamaño real / + / −), girar, flechas para pasar de imagen, y la información del archivo.
AppWindow {
    id: win
    sidebarWidth: showSidebar ? 180 : 0
    width: 980
    height: 680
    titlebarHeight: 52
    title: info ? info.name : qsTr("Vista previa")
    property int index: -1
    property real zoom: 0            // 0 = ajustar a la ventana
    property int rot: 0
    property bool showSidebar: true
    readonly property var info: index >= 0 ? folder.infoAt(index) : null

    FileModel {
        id: folder
        Component.onCompleted: {
            const p = AppConfig.openArg
            const dir = p !== "" ? p.substring(0, p.lastIndexOf("/")) : placePath("pictures")
            open(dir || "/")
            for (let i = 0; i < count; ++i) if (infoAt(i).path === p) { win.index = i; return }
            for (let i = 0; i < count; ++i) if (infoAt(i).kind === "imagen") { win.index = i; return }
        }
    }
    function step(d) {
        for (let i = index + d; i >= 0 && i < folder.count; i += d) {
            const k = folder.infoAt(i).kind
            if (k === "imagen" || k === "texto" || k === "codigo") { index = i; zoom = 0; rot = 0; return }
        }
    }

    titlebarContent: [
        Column {
            x: win.showSidebar ? 196 : 92; anchors.verticalCenter: parent.verticalCenter
            Text { text: win.info ? win.info.name : qsTr("Vista previa"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold; width: 300; elide: Text.ElideMiddle }
            Text { text: win.info ? win.info.size + (img.status === Image.Ready ? " · " + img.sourceSize.width + "×" + img.sourceSize.height : "") : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
        },
        // Botones agrupados en cápsulas de vidrio, como la barra de herramientas de macOS 27 (misma medida que Archivos)
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Repeater {
                model: [ [ { i: "view-sidebar-symbolic", a: "side", t: qsTr("Miniaturas") } ],
                         [ { i: "zoom-out-symbolic", a: "out", t: qsTr("Reducir") }, { i: "zoom-in-symbolic", a: "in", t: qsTr("Ampliar") },
                           { i: "view-restore-symbolic", a: "fit", t: qsTr("Ajustar / tamaño real") } ],
                         [ { i: "view-refresh-symbolic", a: "rot", t: qsTr("Girar") }, { i: "dialog-information-symbolic", a: "info", t: qsTr("Información") } ] ]
                Rectangle {
                    required property var modelData
                    width: modelData.length * 34 + 8; height: 34; radius: 17; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
                    border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
                    Row {
                        x: 4; anchors.verticalCenter: parent.verticalCenter
                        Repeater {
                            model: parent.parent.modelData
                            Rectangle {
                                required property var modelData
                                width: 34; height: 26; radius: 13; color: tm.containsMouse ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.dur(Theme.durHover) } }
                                Icon { anchors.centerIn: parent; name: modelData.i; size: 16; color: Theme.textPrimary }
                                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: win.act(modelData.a) }
                                Tip { text: modelData.t }
                            }
                        }
                    }
                }
            }
        }
    ]
    function smartZoom(vx, vy) {
        if (zoom !== 0) { zoom = 0; return }
        const fit = frame.fit, fx = (vx + view.contentX - frame.x) / Math.max(0.001, frame.width), fy = (vy + view.contentY - frame.y) / Math.max(0.001, frame.height)
        zoom = Math.max(1, fit * 2.5)
        Qt.callLater(() => { view.contentX = Math.max(0, Math.min(view.contentWidth - view.width, fx * frame.width - vx))
                             view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, fy * frame.height - vy)) })
    }
    function act(a) {
        const fit = Math.min(view.width / Math.max(1, img.implicitWidth), view.height / Math.max(1, img.implicitHeight))
        const cur = zoom === 0 ? fit : zoom
        if (a === "side") showSidebar = !showSidebar
        else if (a === "in") zoom = Math.min(8, cur * 1.25)
        else if (a === "out") zoom = Math.max(0.05, cur / 1.25)
        else if (a === "fit") zoom = zoom === 0 ? 1 : 0
        else if (a === "rot") rot = (rot + 270) % 360
        else if (a === "info") infoPop.shown = !infoPop.shown
    }

    // Miniaturas
    Rectangle {
        id: side
        visible: win.showSidebar
        y: -win.titlebarHeight; width: 180; height: parent.height + win.titlebarHeight
        color: Theme.gg ? "transparent" : Theme.sidebarFill
        SidebarGlass { anchors.fill: parent; active: win.active; z: -1 }
        Rectangle { visible: !Theme.gg; anchors.right: parent.right; width: 1; height: parent.height; color: Theme.hairline }
        ListView {
            y: win.titlebarHeight + 8; x: 0; width: parent.width; height: parent.height - y - 8; clip: true; spacing: 6
            model: folder
            delegate: Item {
                required property int index
                required property string kind
                required property string filePath
                required property string name
                width: ListView.view.width; height: kind === "imagen" ? 120 : 0; visible: kind === "imagen"
                Rectangle { anchors.centerIn: th; width: th.paintedWidth + 8; height: th.paintedHeight + 8; radius: 5; color: "transparent"
                            border.width: 3; border.color: win.index === index ? Theme.accent : "transparent" }
                Image { id: th; anchors.horizontalCenter: parent.horizontalCenter; y: 6; width: parent.width - 40; height: 92; fillMode: Image.PreserveAspectFit
                        source: kind === "imagen" ? "file://" + filePath : ""; sourceSize: Qt.size(240, 184); asynchronous: true }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 102; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                       text: name; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                MouseArea { anchors.fill: parent; onClicked: { win.index = index; win.zoom = 0; win.rot = 0 } }
            }
        }
    }

    // Imagen
    Flickable {
        id: view
        OverlayScroll { flick: view }
        x: win.showSidebar ? side.width : 0; width: parent.width - x; height: parent.height
        contentWidth: Math.max(width, frame.width); contentHeight: Math.max(height, frame.height); clip: true
        boundsBehavior: Flickable.DragAndOvershootBounds
        // Imagen más grande que la ventana: mano abierta, y cerrada al arrastrarla (como Vista previa de macOS)
        readonly property bool pannable: contentWidth > width + 1 || contentHeight > height + 1
        HoverHandler { cursorShape: !view.pannable ? Qt.ArrowCursor : (view.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) }
        // Fondo con la esquina inferior derecha de la ventana (las demás quedan fuera del recorte del Flickable)
        Rectangle { x: -Theme.radiusWindow; y: -Theme.radiusWindow; width: view.width + Theme.radiusWindow; height: view.height + Theme.radiusWindow
                    radius: Theme.radiusWindow; color: Theme.dark ? "#1C1C1E" : "#ECECEE"; z: -1 }
        Item {
            id: frame
            readonly property real fit: Math.min(view.width / Math.max(1, img.implicitWidth), view.height / Math.max(1, img.implicitHeight), 1)
            readonly property real s: win.zoom === 0 ? fit : win.zoom
            width: (win.rot % 180 === 0 ? img.implicitWidth : img.implicitHeight) * s
            height: (win.rot % 180 === 0 ? img.implicitHeight : img.implicitWidth) * s
            x: Math.max(0, (view.width - width) / 2); y: Math.max(0, (view.height - height) / 2)
            Image {
                id: img
                anchors.centerIn: parent
                width: implicitWidth * frame.s; height: implicitHeight * frame.s
                rotation: win.rot
                Behavior on rotation { NumberAnimation { duration: Theme.d(220); easing.type: Theme.easeStandard } }
                visible: win.info && win.info.kind === "imagen"
                source: visible ? "file://" + win.info.path : ""
                asynchronous: true; smooth: true; mipmap: true
            }
        }
        Rectangle {
            visible: win.info && (win.info.kind === "texto" || win.info.kind === "codigo")
            anchors.centerIn: parent; width: Math.min(parent.width - 60, 760); height: parent.height - 40; color: Theme.dark ? "#2A2A2C" : "#FFFFFD"; radius: 4
            // Hoja de papel iluminada: sombra en dos capas (contacto y difusa) y un leve degradado de luz de arriba abajo
            Rectangle { z: -1; anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 1; anchors.bottomMargin: -2; radius: 5; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.45 : 0.14) }
            Rectangle { z: -2; anchors.fill: parent; anchors.margins: -6; anchors.topMargin: 0; anchors.bottomMargin: -12; radius: 10; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.22 : 0.06) }
            Rectangle { anchors.fill: parent; radius: 4
                        gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.04 : 0) }
                                             GradientStop { position: 1; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.06 : 0.025) } } }
            Flickable { anchors.fill: parent; anchors.margins: 24; contentHeight: tx.height; clip: true
                Text { id: tx; width: parent.width; wrapMode: Text.Wrap; color: Theme.textPrimary; font.family: Theme.fontMono; font.pixelSize: 12
                       text: parent.parent.visible && win.info ? Files.textPreview(win.info.path, 100000) : "" } }
        }
        Text { visible: win.index < 0; anchors.centerIn: parent; text: qsTr("No hay imágenes en esta carpeta"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 14 }
        MouseArea { anchors.fill: parent; z: -1; onWheel: (w) => { if (w.modifiers & Qt.ControlModifier) win.act(w.angleDelta.y > 0 ? "in" : "out"); else w.accepted = false }
                    // Zoom inteligente (doble clic): acerca a tamaño real centrado donde se pulsó; otra vez, vuelve a ajustar
                    onDoubleClicked: (m) => win.smartZoom(m.x - view.contentX, m.y - view.contentY) }
    }

    // Inspector de información: panel HUD flotante como el de macOS (vidrio oscuro, barra de título ultradelgada con
    // un punto de cierre y el título pequeño); se arrastra por la barra y aparece/desaparece con un fundido
    Item {
        id: infoPop
        property bool shown: false
        visible: opacity > 0.01; z: 10
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Theme.d(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.d(180); easing.type: Easing.OutCubic } }
        x: parent.width - width - 16; y: 12; width: 270; height: hudBar.height + infoCol.height + 22
        Rectangle { anchors.fill: parent; anchors.topMargin: 6; anchors.margins: -2; radius: 12; color: Qt.rgba(0, 0, 0, 0.25); z: -1 }
        Rectangle {
            anchors.fill: parent; radius: 10; color: Qt.rgba(0.11, 0.11, 0.13, 0.88)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        }
        Item {
            id: hudBar
            width: parent.width; height: 22
            MouseArea { anchors.fill: parent; drag.target: infoPop; drag.minimumX: 0; drag.minimumY: 0
                        drag.maximumX: infoPop.parent.width - infoPop.width; drag.maximumY: infoPop.parent.height - infoPop.height }
            Rectangle {
                x: 8; anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; radius: 5.5
                color: hudX.containsMouse ? Theme.close : Qt.rgba(1, 1, 1, 0.28)
                Text { anchors.centerIn: parent; visible: hudX.containsMouse; text: "×"; color: Qt.rgba(0, 0, 0, 0.6); font.pixelSize: 10; font.weight: Font.Black }
                MouseArea { id: hudX; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; onClicked: infoPop.shown = false }
            }
            Text { anchors.centerIn: parent; text: qsTr("Información"); color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
        }
        Column {
            id: infoCol; x: 14; y: hudBar.height + 10; width: parent.width - 28; spacing: 6
            Repeater {
                model: win.info ? [ [qsTr("Nombre"), win.info.name], [qsTr("Tipo"), win.info.mime], [qsTr("Tamaño"), win.info.size],
                                    [qsTr("Dimensiones"), img.status === Image.Ready ? img.implicitWidth + " × " + img.implicitHeight : "—"], [qsTr("Modificado"), win.info.modified] ] : []
                Row { required property var modelData; spacing: 8
                      Text { width: 80; text: modelData[0]; color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.fontFamily; font.pixelSize: 11; horizontalAlignment: Text.AlignRight }
                      Text { width: infoCol.width - 88; text: modelData[1]; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 11; wrapMode: Text.WrapAnywhere } }
            }
        }
    }

    Item {
        focus: true
        Keys.onRightPressed: win.step(1); Keys.onDownPressed: win.step(1)
        Keys.onLeftPressed: win.step(-1); Keys.onUpPressed: win.step(-1)
        Keys.onPressed: (e) => { if (e.text === "+") win.act("in"); else if (e.text === "-") win.act("out"); else if (e.text === "0") win.zoom = 0 }
    }
    Shortcut { sequence: "Ctrl+R"; onActivated: win.act("rot") }
    Shortcut { sequence: "Ctrl+I"; onActivated: win.act("info") }
    Connections { target: AppActions; function onActionInvoked(a) { if (a === "close") win.closeRequested() } }
}
