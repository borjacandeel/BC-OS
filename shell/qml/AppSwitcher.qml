import QtQuick
import BCShell

// Selector de aplicaciones (Alt+Tab / Súper+Tab, como ⌘Tab): placa de vidrio centrada con los iconos de las apps
// abiertas. Cada pulsación avanza; al soltar Alt (o Intro, clic, o tras una pausa) se activa la elegida.
Item {
    id: sw
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    property var apps: []
    property int index: 0
    // macOS 27: iconos de 104 cada 134 pt, placa muy redondeada de 176 de alto, nombre bajo el elegido
    readonly property real cell: px(134)
    width: Math.max(px(176), apps.length * cell + px(36))
    height: px(176)
    signal done()
    // Aparece y se va con un fundido corto (la ventana elegida ya está delante mientras se apaga)
    opacity: UiState.switcherOpen ? 1 : 0
    Behavior on opacity { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tPress : Theme.tBase; easing.type: Easing.OutQuad } }

    function build() {
        const seen = {}, out = []
        const g = Sway.windows.find(w => w.focused), f = g && g.dialog ? Sway.windows.find(w => w.appId === g.owner) : g
        const ordered = f ? [f].concat(Sway.windows.filter(w => w !== f)) : Sway.windows
        for (const w of ordered) {
            if (!w.appId || w.dialog || seen[w.appId]) continue
            seen[w.appId] = true
            const info = Apps.infoFor(w.appId)
            out.push({ appId: w.appId, id: w.id, name: info.name || AppMenus.nameFor(w.appId), icon: info.iconPath || "",
                       kind: ({ "bc-files": "archivos", "bc-settings": "ajustes", "bc-monitor": "monitor", "bc-store": "tienda", "bc-notes": "notas", "bc-calculator": "calculadora", "bc-preview": "vista", "bc-music": "musica", "bc-photos": "fotos", "bc-backup": "copias", "bc-passwords": "contrasenas", "bc-camera": "camara", "bc-mail": "correo", "bc-contacts": "contactos" })[w.appId] || "" })
        }
        apps = out
    }
    function step(d) {
        if (!UiState.switcherOpen) { build(); if (apps.length === 0) return; index = apps.length > 1 ? (d > 0 ? 1 : apps.length - 1) : 0; UiState.switcherOpen = true }
        else index = (index + d + apps.length) % apps.length
        commitTimer.restart()
        keys.forceActiveFocus()
    }
    function commit() {
        commitTimer.stop()
        if (!UiState.switcherOpen) return
        const a = apps[index]
        UiState.switcherOpen = false
        if (a) Sway.focusApp(a.appId)
        done()
    }
    Timer { id: commitTimer; interval: 1100; onTriggered: sw.commit() }

    Glass { anchors.fill: parent; radius: px(44); tintBoost: 0.30 }
    Item {
        id: keys
        focus: true
        Keys.onReleased: (e) => { if (e.key === Qt.Key_Alt || e.key === Qt.Key_Meta || e.key === Qt.Key_Super_L) sw.commit() }
        Keys.onReturnPressed: sw.commit()
        Keys.onEscapePressed: { commitTimer.stop(); UiState.switcherOpen = false; sw.done() }
        Keys.onRightPressed: sw.step(1)
        Keys.onLeftPressed: sw.step(-1)
        Keys.onTabPressed: sw.step(1)
    }
    // El recuadro de la elegida corre de un icono a otro
    Rectangle {
        x: px(18) + sw.index * sw.cell + (sw.cell - width) / 2; y: line.y + px(6); width: px(124); height: px(124); radius: px(26); color: Qt.rgba(0, 0, 0, Theme.mix(0.30, 0.16))
        Behavior on x { enabled: UiState.switcherOpen && sw.opacity > 0; NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
    }
    Row {
        id: line
        x: px(18); anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: sw.apps
            delegate: Item {
                required property var modelData
                required property int index
                width: sw.cell; height: px(156)
                AppIcon { visible: modelData.kind !== ""; kind: modelData.kind; size: px(104); anchors.horizontalCenter: parent.horizontalCenter; y: px(16) }
                Image { visible: modelData.kind === ""; width: px(104); height: width; anchors.horizontalCenter: parent.horizontalCenter; y: px(16)
                        source: modelData.icon ? Theme.app(modelData.icon) : (Theme.app(":/BCShell/apps/application-default.svg")); sourceSize: Qt.size(208, 208); smooth: true; mipmap: true }
                LiveIcon { visible: live && modelData.kind === ""; width: px(104); height: width; anchors.horizontalCenter: parent.horizontalCenter; y: px(16); appId: modelData.appId }
                Text { opacity: index === sw.index ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                       anchors.horizontalCenter: parent.horizontalCenter; y: px(134); width: parent.width - px(4)
                       horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: modelData.name; color: Theme.label
                       font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold }
                MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: sw.index = index; onClicked: sw.commit() }
            }
        }
    }
}
