pragma Singleton
import QtQuick

// Estado compartido del panel (las superficies layer-shell son ventanas distintas del mismo proceso).
QtObject {
    id: ui
    // Pantalla principal (barra completa, widgets): la digital más grande (HDMI/DP/eDP antes que VGA/DVI analógicos);
    // a igualdad, la primera que anuncia el compositor
    readonly property var scr: Qt.application ? _principal(Qt.application.screens) : null
    function _principal(l) {
        let best = null, bs = -1
        for (let i = 0; i < l.length; ++i) {
            const s = l[i], n = (s.name || "").toUpperCase()
            const score = (/^(VGA|DVI-A)/.test(n) ? 0 : 1e9) + s.width * s.height
            if (score > bs) { bs = score; best = s }
        }
        return best
    }
    // El resto de pantallas (barra de menús y Dock propios en cada una)
    readonly property var otherScreens: {
        const l = Qt.application ? Qt.application.screens : [], r = []
        for (let i = 0; i < l.length; ++i) if (l[i] !== scr) r.push(l[i])
        return r
    }
    property real sw: scr ? scr.width : 1280
    property real sh: scr ? scr.height : 800
    property bool splashing: false
    property real arrive: 0            // entrada al escritorio: 0 = barra y Dock fuera, 1 = en su sitio (Splash.qml)
    // Hueco que deja el Dock a un lado (los widgets e iconos del escritorio se apartan); lo fija Panel.qml
    property real dockLeftInset: 0
    property real dockRightInset: 0
    property int genieId: -1             // ventana en pleno efecto genio (su miniatura espera a que llegue)
    property var minShots: ({})          // id de ventana minimizada → captura (miniatura en el Dock)
    property rect trashRect: Qt.rect(0, 0, 0, 0)   // Papelera del Dock en coordenadas de pantalla (soltar archivos)
    property bool trashHover: false
    property bool quickOpen: false     // Vista rápida abierta
    property bool quickDesk: false     // la abrió el escritorio
    signal quickLook(var paths, int index, rect from, bool full)
    signal quickKey(string key)
    property bool desktopKeyboard: false // el escritorio pide teclado (renombrar un icono)
    signal command(string kind, string arg)
    readonly property real u: Math.max(0.6, Math.min(1.25, Math.min(sw / 1586, sh / 992)))
    property bool classic: false                // sesión «BC clásico» (escritorio anterior); la fija Panel.qml
    readonly property real gs: Math.max(0.7, Math.min(2.0, sh / 1080))
    readonly property int barH: classic ? 41 : 2 * Math.round(15 * gs)     // par: a 150 % no acaba en medio píxel

    property string style: "mac"               // "mac" (barra superior + Dock) o "win" (barra de tareas + menú Inicio)
    readonly property bool win: style === "win"
    readonly property bool minimal: style === "minimal"
    property bool welcomeOpen: false
    readonly property int taskH: 48
    readonly property int topInset: win ? 0 : barH
    property bool startOpen: false
    property bool clipboardOpen: false
    property string mode: ""                 // "", "relax", "focus" o "night"
    property bool widgets: true
    readonly property var pinned: [
        { kind: "archivos", name: qsTr("Archivos") }, { kind: "ajustes", name: qsTr("Ajustes del Sistema") },
        { kind: "monitor", name: qsTr("Monitor") }, { kind: "terminal", name: qsTr("Terminal") },
        { kind: "tienda", name: qsTr("Tienda") }, { kind: "navegador", name: qsTr("Navegador") },
        { kind: "musica", name: qsTr("Música") }, { kind: "papelera", name: qsTr("Papelera") }
    ]
    property bool centerOpen: false
    property string centerPanel: ""          // subpanel del Control Center abierto («wifi», «bluetooth», «focus»)
    property bool notifCenterOpen: false
    property bool cityEdit: false            // Centro de notificaciones: eligiendo la ciudad del Tiempo
    property bool spotlightOpen: false
    property bool assistantOpen: false
    property bool missionOpen: false
    property bool switcherOpen: false
    property bool stackOpen: false
    property bool menuSearch: false
    // menú Ayuda abierto con su campo de búsqueda (la capa toma el teclado)
    property bool widgetGalleryOpen: false
    property bool mediaWidget: false        // hay un widget de Música a la vista en el escritorio
    property var contextItems: []
    // Popover del botón verde (macOS 27): { x, y } en pantalla; nulo si está cerrado
    property var tilePop: null
    property point contextPos: Qt.point(0, 0)
    property real barDim: 0             // cuánto se oscurece la barra con el diálogo de apagar
    readonly property bool dockMenuOpen: contextItems.length > 0 || stackOpen
    property bool launcherOpen: false
    property string menu: ""          // "", "system" o "m<índice>" (menús de la barra)
    property real menuX: 12
    property bool locked: false
    property string powerAction: ""
    property string aboutApp: ""         // «Acerca de…» de una app (su app_id)
    property bool forceQuitOpen: false   // «Forzar salida de las aplicaciones»
    property bool emojiOpen: false       // «Emoji y símbolos»
    property bool screenshotOpen: false  // panel de capturas (⌘⇧5)
    property bool stageManager: false
    property string missionApp: ""     // Exposé de app: Mission Control solo con las ventanas de esta app
    onMissionOpenChanged: if (!missionOpen) missionApp = ""    // Organizador visual (Stage Manager), solo con Hyprland
    property string shotMode: "seleccion"  // último modo del panel de capturas
    property bool screensaver: false     // salvapantallas (bc-idle → bc-ctl screensaver)
    onLockedChanged: if (locked) screensaver = false
    property bool recording: false       // grabación de pantalla en curso (botón ⏹ en la barra)
    readonly property bool popupOpen: !locked && (centerOpen || launcherOpen || startOpen || clipboardOpen || menu !== "" || powerAction !== ""
                                                  || notifCenterOpen || spotlightOpen || assistantOpen || stackOpen || widgetGalleryOpen || contextItems.length > 0 || tilePop !== null || forceQuitOpen || aboutApp !== "" || emojiOpen || screenshotOpen)
    // Lo que necesita el teclado para él solo
    readonly property bool typing: (centerOpen && centerPanel === "wifi") || (notifCenterOpen && cityEdit) || launcherOpen || clipboardOpen || startOpen || spotlightOpen || assistantOpen || emojiOpen || screenshotOpen || forceQuitOpen || aboutApp !== "" || powerAction !== "" || menuSearch
    property string frontApp: ""         // la app de la barra de menús (la pone el panel)
    // Con un menú abierto el teclado lo tiene el panel (lo dice él): lo que haya que pulsar en la app espera a que lo recupere
    property bool panelKeys: false
    property var later: []
    onPanelKeysChanged: if (!panelKeys) flush()
    readonly property Timer _late: Timer { interval: 800; onTriggered: ui.flush() }      // y si no lo suelta, se hace igual
    function whenBack(f) { if (!panelKeys) { f(); return } later = later.concat([f]); _late.restart() }
    function flush() { _late.stop(); const l = later; later = []; for (const f of l) f() }
    readonly property bool dim: launcherOpen || powerAction !== ""

    function closePopups() { centerOpen = false; centerPanel = ""; launcherOpen = false; startOpen = false; clipboardOpen = false; menu = ""; powerAction = ""
                             notifCenterOpen = false; spotlightOpen = false; assistantOpen = false; stackOpen = false; widgetGalleryOpen = false; contextItems = []; tilePop = null; forceQuitOpen = false; aboutApp = ""; emojiOpen = false; screenshotOpen = false }
    function toggleNotifCenter() { if (locked) return; const o = notifCenterOpen; closePopups(); notifCenterOpen = !o }
    function openCenterPanel(name) { if (locked) return; closePopups(); centerOpen = true; centerPanel = name }
    function toggleSpotlight() { if (locked) return; const o = spotlightOpen; closePopups(); spotlightOpen = !o }
    function toggleAssistant() { if (locked) return; const o = assistantOpen; closePopups(); assistantOpen = !o }
    function toggleLaunchpad() { toggleLauncher() }
    function toggleStack() { if (locked) return; const o = stackOpen; closePopups(); stackOpen = !o }
    function toggleMission() { if (locked) return; closePopups(); missionOpen = !missionOpen }
    function openContextMenu(items, p) { if (locked) return; closePopups(); contextPos = p; contextItems = items }
    function toggleLauncher() {
        if (locked) return
        if (win) { const o = startOpen; closePopups(); startOpen = !o; return }
        const o = launcherOpen; closePopups(); launcherOpen = !o
    }
    function toggleClipboard() { if (locked) return; const o = clipboardOpen; closePopups(); clipboardOpen = !o }
    function toggleCenter() { if (locked) return; const o = centerOpen; closePopups(); centerOpen = !o }
    function openMenu(name, x) { if (locked) return; const same = menu === name; closePopups(); if (!same) { menu = name; menuX = x } }
    function openPower(action) { if (locked) return; closePopups(); powerAction = action }

    // cmd: "sway:<orden>" (sobre la ventana enfocada), "app:<acción>" (app de BC enfocada),
    //      "bc:<acción>" (panel): launcher, lock, center, tiling, about, power:<acción>.
    // Lo atiende Panel.qml (así este singleton no depende del resto del módulo).
    signal dictationAsked()
    function run(cmd) {
        const i = cmd.indexOf(":")
        const kind = cmd.substring(0, i), arg = cmd.substring(i + 1)
        if (kind === "bc") {
            if (arg === "launcher") toggleLauncher()
            else if (arg === "lock") { closePopups(); locked = true }
            else if (arg === "center") toggleCenter()
            else if (arg === "mission") toggleMission()
            else if (arg.indexOf("expose:") === 0) { closePopups(); missionApp = arg.substring(7); missionOpen = true }
            else if (arg === "spotlight") toggleSpotlight()
            else if (arg === "assistant") toggleAssistant()
            else if (arg === "clipboard") toggleClipboard()
            else if (arg === "widgetGallery") { closePopups(); widgetGalleryOpen = true }
            else if (arg.indexOf("aboutApp:") === 0) { closePopups(); aboutApp = arg.substring(9) }
            else if (arg === "forcequit") { closePopups(); forceQuitOpen = true }
            else if (arg === "dictation") { closePopups(); dictationAsked() }
            else if (arg === "emoji") { const o = emojiOpen; closePopups(); emojiOpen = !o }
            else if (arg.indexOf("power:") === 0) openPower(arg.substring(6))
            else command(kind, arg)
        } else command(kind, arg)
    }
}
