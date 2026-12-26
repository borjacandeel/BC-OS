import QtQuick
import QtQuick.Window
import BCShell

// Ajustes del Sistema como en macOS 27: barra lateral de 275 con símbolos en teselas oscuras, «General» con tarjeta y
// subpáginas, y buscador que también encuentra ajustes sueltos. Medidas: docs/escritorio/REFERENCIA-MACOS27.md.
AppWindow {
    id: win
    sidebarWidth: 275
    width: 876 + 2 * sh
    height: 625 + 2 * sh
    title: qsTr("Ajustes del Sistema")
    property int page: 0
    property bool ready: false   // ya se sabe con qué panel se abre
    // Historial para los botones atrás/adelante de la barra de herramientas (como en macOS 27)
    property var back: []
    property var fwd: []
    property bool nav: false
    onPageChanged: {
        // Transición como macOS: la página que estaba se apaga y la nueva entra con un leve desplazamiento lateral (hacia
        // la izquierda al ir adelante, a la derecha con «atrás»). Solo opacidad y traslación: la GPU no redibuja nada.
        const dir = nav && fwd.length > 0 && fwd[0] === prevPage ? -1 : 1
        if (!nav) { back = back.concat([prevPage]).slice(-20); fwd = [] } prevPage = page
        popMenu.up = false
        if (ready) pageSw.run(dir); else drawn = page
        if (page === 1) Quick.scanAudio()
        else if (page === 23) Fingerprints.refresh()
        else if (page === 18) Quick.scanStorage()
        else if (page === 26) Firewall.refresh()
        if (page === 2 || page === 25) Vpn.refresh()
    }
    property int prevPage: page
    property bool wantDict: AppConfig.openArg === "dictado"
    property int drawn: 0        // la que se ve: `page` cambia al pulsar; esta, cuando la anterior ya se ha apagado
    function goBack() { if (!back.length) return; nav = true; fwd = [page].concat(fwd); const p = back[back.length - 1]; back = back.slice(0, -1); page = p; nav = false }
    function goFwd() { if (!fwd.length) return; nav = true; back = back.concat([page]); const p = fwd[0]; fwd = fwd.slice(1); page = p; nav = false }
    readonly property string pageName: { const f = pages.concat(subs).find(x => x.idx === drawn); return f ? f.name : "" }
    // Página de la barra lateral a la que pertenece la actual (las subpáginas marcan «General»)
    readonly property int sidePage: { const s = subs.find(x => x.idx === page); return s ? s.up || 0 : page }
    // Barra de herramientas: cápsula ‹ › y título de la sección, a la derecha de la barra lateral
    titlebarContent: [
        Item {
            visible: Theme.gg
            x: win.sidebarWidth + 7; anchors.verticalCenter: parent ? parent.verticalCenter : undefined; width: 400; height: 36
            Rectangle {
                id: navCap; width: 73; height: 36; radius: 18; color: Theme.toolFill
                border.width: 1; border.color: Theme.toolRim
                component NavBtn: Item {
                    id: nb
                    property string icon; property bool on: true; signal go()
                    width: 36; height: 36
                    Rectangle { anchors.fill: parent; anchors.margins: 3; radius: height / 2; color: nbM.pressed ? Theme.fillPressed : Theme.fillHover; Behavior on color { ColorAnimation { duration: Theme.cPress } } opacity: nbM.containsMouse && nb.on ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    Icon { anchors.centerIn: parent; name: nb.icon; size: 20; color: Theme.textPrimary; opacity: nb.on ? 1 : 0.38; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                    MouseArea { id: nbM; anchors.fill: parent; hoverEnabled: true; onClicked: if (nb.on) nb.go() }
                }
                NavBtn { icon: "pan-start-symbolic"; on: win.back.length > 0; onGo: win.goBack() }
                Line { vertical: true; x: 36; y: 9; height: 18 }
                NavBtn { x: 37; icon: "pan-end-symbolic"; on: win.fwd.length > 0; onGo: win.goFwd() }
            }
            // Si la página empieza con su tarjeta, el título ya está en ella: aquí solo aparece al desplazarla, como en macOS
            Text { x: 85; anchors.verticalCenter: parent.verticalCenter; text: win.pageName; color: Theme.textPrimary
                   font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                   property real seen: win.carded(win.drawn) && pageFlick.contentY < 100 ? 0 : 1
                   Behavior on seen { enabled: !pageSw.running; NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                   opacity: seen * pageFlick.opacity }
        }
    ]
    function carded(i) { return [0, 15, 23, 24, 25, 26, 29, 30, 32, 33, 34].indexOf(i) >= 0 || (i === 28 && !Backup.configured) }
    readonly property var keys: ({ dictado: 13, about: 5, acerca: 5, red: 2, sonido: 1, energia: 3, usuarios: 4, aspecto: 6, dock: 7, fondo: 8, notificaciones: 9, general: 0,
                  wifi: 10, bluetooth: 11, pantallas: 12, teclado: 13, fecha: 14, accesibilidad: 15, barra: 16, actualizacion: 17,
                  almacenamiento: 18, idioma: 19, inicio: 20, instantaneas: 21, rendimiento: 22, huella: 23, envio: 24, vpn: 25, cortafuegos: 26, impresoras: 27, copias: 28, cuentas: 29, uso: 30, actividad: 31, limites: 32, inactividad: 33, permitidas: 34 })
    Component.onCompleted: {
        Monitor.active = Qt.binding(() => win.visible && (win.page === 5 || win.page === 18))
        const o = keys[AppConfig.openArg]
        if (o !== undefined) win.page = o
        win.drawn = win.page; ready = true
        // Al abrir directamente en una subpágina, «atrás» lleva a la suya
        win.back = win.sidePage !== win.page ? [win.sidePage] : []
        if (AppConfig.demo === "ajustes-menu") demoT.start()
        else if (AppConfig.demo === "ajustes-buscar") q.text = "col"
    }
    signal demoMenu()
    Timer { id: demoT; interval: 700; onTriggered: win.demoMenu() }
    Connections {
        target: AppActions
        function onOpenAsked(o) { if (win.keys[o] === undefined) return; win.page = win.keys[o]; win.wantDict = o === "dictado" }
        function onActionInvoked(a) { if (a.indexOf("page") === 0) win.page = parseInt(a.substring(4)) }
    }

    // Secciones de la barra lateral, en el orden de macOS. c: color del símbolo; g: glifo dibujado aquí
    readonly property string grey: "#A8A8AD"
    readonly property var pages: [
        { idx: 10, name: qsTr("Wi-Fi"), icon: "network-wireless-signal-excellent-fill-symbolic", c: Theme.blue },
        { idx: 11, name: qsTr("Bluetooth"), icon: "bluetooth-active-symbolic", c: Theme.blue },
        { idx: 2, name: qsTr("Red"), icon: "preferences-locale-symbolic", c: Theme.blue },
        { idx: 25, name: qsTr("VPN"), icon: "network-vpn-symbolic", c: Theme.blue },
        { idx: 3, name: qsTr("Batería"), icon: "battery-level-100-fill-symbolic", c: Theme.green },
        { sep: true },
        { idx: 0, name: qsTr("General"), icon: "emblem-system-symbolic", c: grey },
        { idx: 15, name: qsTr("Accesibilidad"), icon: "preferences-accessibility-symbolic", c: Theme.blue },
        { idx: 6, name: qsTr("Aspecto"), icon: "", g: "aspecto", c: "white" },
        { idx: 16, name: qsTr("Barra de menús"), icon: "control-center-symbolic", c: grey },
        { idx: 7, name: qsTr("Escritorio y Dock"), icon: "", g: "dock", c: "#F2F2F7" },
        { idx: 8, name: qsTr("Fondo de pantalla"), icon: "", g: "fondo", c: "#32D3E6" },
        { idx: 12, name: qsTr("Pantallas"), icon: "brightness-high-symbolic", c: Theme.blue },
        { sep: true },
        { idx: 9, name: qsTr("Notificaciones"), icon: "notification-fill-symbolic", c: Theme.red },
        { idx: 1, name: qsTr("Sonido"), icon: "audio-volume-high-fill-symbolic", c: Theme.pink },
        { idx: 30, name: qsTr("Tiempo de uso"), icon: "hourglass-symbolic", c: Theme.violet },
        { sep: true },
        { idx: 13, name: qsTr("Teclado"), icon: "input-keyboard-symbolic", c: grey },
        { idx: 23, name: qsTr("Huella y contraseña"), icon: "fingerprint-symbolic", c: Theme.pink },
        { idx: 4, name: qsTr("Usuarios"), icon: "system-users-symbolic", c: Theme.blue },
        { idx: 29, name: qsTr("Cuentas de internet"), icon: "at-symbol-symbolic", c: Theme.blue },
        { idx: 27, name: qsTr("Impresoras"), icon: "printer-symbolic", c: grey }
    ]
    // Subpáginas de «General» (g0, g1…: a qué tarjeta de enlaces pertenecen)
    readonly property var subs: [
        { idx: 5, grp: 0, name: qsTr("Información"), icon: "about-computer-symbolic", c: grey },
        { idx: 17, grp: 0, name: qsTr("Actualización de software"), icon: "software-update-symbolic", c: grey },
        { idx: 18, grp: 0, name: qsTr("Almacenamiento"), icon: "drive-harddisk-symbolic", c: grey },
        { idx: 24, grp: 0, name: qsTr("Envío cercano"), icon: "nearby-share-symbolic", c: Theme.blue },
        { idx: 28, grp: 1, name: qsTr("Copias de seguridad"), icon: "document-revert-symbolic", c: Theme.green },
        { idx: 21, grp: 1, name: qsTr("Instantáneas del sistema"), icon: "backup-symbolic", c: Theme.blue },
        { idx: 22, grp: 1, name: qsTr("Rendimiento"), icon: "power-profile-performance-symbolic", c: Theme.blue },
        { idx: 14, grp: 2, name: qsTr("Fecha y hora"), icon: "", g: "reloj", c: Theme.blue },
        { idx: 19, grp: 2, name: qsTr("Idioma y región"), icon: "preferences-locale-symbolic", c: Theme.blue },
        { idx: 20, grp: 2, name: qsTr("Inicio de sesión"), icon: "login-items-symbolic", c: grey },
        { idx: 26, grp: 9, up: 2, name: qsTr("Cortafuegos"), icon: "firewall-symbolic", c: Theme.orange },
        { idx: 31, grp: 9, up: 30, name: qsTr("Actividad"), icon: "view-app-grid-symbolic", c: Theme.blue },
        { idx: 33, grp: 9, up: 30, name: qsTr("Tiempo de inactividad"), icon: "focus-moon-fill-symbolic", c: Theme.violet },
        { idx: 32, grp: 9, up: 30, name: qsTr("Límites de uso"), icon: "hourglass-symbolic", c: Theme.orange },
        { idx: 34, grp: 9, up: 30, name: qsTr("Siempre permitidas"), icon: "object-select-symbolic", c: Theme.green }
    ]
    // Ajustes sueltos que encuentra el buscador, con la página donde están
    readonly property var finds: [
        [6, qsTr("Color de énfasis")], [6, qsTr("Color de resaltado del texto")], [6, qsTr("Liquid Glass")], [6, qsTr("Modo oscuro")], [6, qsTr("Estilo de los widgets")],
        [6, qsTr("Barras de desplazamiento")], [15, qsTr("Reducir transparencia")], [15, qsTr("Aumentar contraste")], [15, qsTr("Reducir movimiento")], [15, qsTr("Tamaño del puntero")], [15, qsTr("Color del puntero")],
        [16, qsTr("Formato de 24 horas")], [16, qsTr("Porcentaje de batería")], [16, qsTr("Spotlight en la barra de menús")], [16, qsTr("Fuente de entrada")],
        [7, qsTr("Tamaño del Dock")], [7, qsTr("Posición del Dock")], [7, qsTr("Ampliación del Dock")], [7, qsTr("Ocultar el Dock")], [7, qsTr("Efecto genio")],
        [7, qsTr("Widgets")], [7, qsTr("Esquinas activas")], [7, qsTr("Mission Control")], [8, qsTr("Salvapantallas")], [12, qsTr("Resolución")],
        [12, qsTr("Tamaño de la interfaz")], [12, qsTr("Frecuencia de actualización")], [12, qsTr("Turno de noche")], [12, qsTr("Calidad gráfica")], [9, qsTr("No molestar")],
        [1, qsTr("Volumen")], [1, qsTr("Salida de sonido")], [1, qsTr("Efectos de sonido")], [3, qsTr("Apagar la pantalla")], [3, qsTr("Reposo")],
        [4, qsTr("Pista de la contraseña")], [23, qsTr("Cambiar la contraseña")], [23, qsTr("Lector de huellas")], [24, qsTr("Recibir archivos de otros equipos")], [24, qsTr("Nombre de este equipo")], [5, qsTr("Versión")], [5, qsTr("Procesador y memoria")], [18, qsTr("Espacio en disco")], [21, qsTr("Restaurar una versión anterior")],
        [22, qsTr("Motor gráfico")], [22, qsTr("Terminal")], [22, qsTr("Esquinas redondeadas")], [20, qsTr("Escritorio al iniciar sesión")], [20, qsTr("Asistente de bienvenida")],
        [25, qsTr("WireGuard")], [25, qsTr("OpenVPN")], [26, qsTr("Bloquear todas las conexiones entrantes")], [26, qsTr("Modo oculto")], [26, qsTr("Puertos permitidos")],
        [28, qsTr("Disco de copias")], [28, qsTr("Frecuencia de las copias")], [28, qsTr("Recuperar archivos")], [28, qsTr("Carpetas que no se copian")],
        [29, qsTr("iCloud")], [29, qsTr("Google")], [29, qsTr("Nextcloud")], [29, qsTr("Suscribirse a un calendario")], [29, qsTr("Añadir una cuenta")],
        [30, qsTr("Informe semanal")], [30, qsTr("Código de Tiempo de uso")], [31, qsTr("Uso de las apps")], [31, qsTr("Avisos recibidos")], [32, qsTr("Limitar una app")], [33, qsTr("Hora de descansar")], [34, qsTr("Apps siempre permitidas")],
        [27, qsTr("Añadir impresora")], [27, qsTr("Impresora predeterminada")], [27, qsTr("Nivel de tinta")], [27, qsTr("Cola de impresión")], [13, qsTr("Dictado")], [13, qsTr("Escribir con la voz")], [13, qsTr("Puntuación automática")]
    ]
    property string query: ""
    function norm(x) { return x.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    // Lo que se ve en la barra lateral: las secciones o, buscando, las páginas que coinciden y debajo sus ajustes
    readonly property var shown: {
        const s = norm(query.trim())
        if (s === "") return pages
        const out = []
        for (const p of pages.concat(subs)) {
            if (p.sep) continue
            const hits = finds.filter(f => f[0] === p.idx && norm(f[1]).indexOf(s) >= 0)
            if (norm(p.name).indexOf(s) < 0 && !hits.length) continue
            out.push(p)
            for (const h of hits) out.push({ hit: true, idx: p.idx, name: h[1] })
        }
        return out
    }

    // Lo dibujado en la barra: al empezar o dejar de buscar cambia con un fundido; escribiendo, al momento
    property var rows: pages
    property bool finding: false
    Swap { id: sideSw; target: sideFlick; onSwap: { win.finding = win.query.trim() !== ""; win.rows = win.shown; glide.stop(); sideFlick.contentY = 0; revealT.restart() } }

    component Label: Text {
        color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15
    }
    component LabelF: TextFade { align: Text.AlignLeft; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15 }      // cambia fundiéndose
    component Hint: Text {
        leftPadding: Theme.gg && parent && parent.objectName !== "grp" && x === 0 ? 10 : 0
        color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 12 : 13; wrapMode: Text.WordWrap
    }
    // Grupo de filas en una tarjeta con separadores finos (como en Ajustes de macOS 27)
    component Group: Rectangle {
        default property alias content: gcol.data
        width: parent.width; height: gcol.height; radius: 12; color: Theme.gg ? Theme.cardBg : Theme.tileFill
        Column { id: gcol; width: parent.width; objectName: "grp" }
    }
    component Row2: Rectangle {
        id: r2
        property string label
        property string value
        readonly property bool grouped: !!parent && parent.objectName === "grp"
        // Separador salvo en la primera fila visible del grupo
        readonly property bool firstVis: { if (!grouped) return true; const ch = parent.children
            for (let i = 0; i < ch.length; i++) if (ch[i] === r2 || (ch[i].visible && ch[i].height > 0)) return ch[i] === r2; return true }
        // Una fila que aparece o se va se despliega o se pliega: `shown` en vez de visible y `rowH` en vez de height
        // (con `arrive`, nace plegada: filas nuevas de un Repeater con Keyed)
        property bool shown: true
        property bool arrive: false
        property real rowH: Theme.gg ? 38 : 44
        property bool born: false
        property bool live: false
        property real t: shown && (born || !arrive) ? 1 : 0
        Behavior on t { enabled: r2.live && r2.parent !== null && r2.parent.visible; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
        Component.onCompleted: { live = true; born = true }
        width: parent ? parent.width : 0; height: Math.round(rowH * t); visible: t > 0.001; opacity: Math.min(1, t * 1.15); clip: t < 1
        radius: Theme.gg ? 10 : 12; color: grouped ? "transparent" : Theme.tileFill
        Line { visible: r2.grouped && !r2.firstVis; x: 10; width: parent.width - 20 }
        // La etiqueta usa el sitio que deja libre el control de la derecha y, si no cabe, pasa a una segunda línea
        readonly property real free: { let m = width - 10 - (value ? Math.min(r2v.implicitWidth, width * 0.6) + 14 : 0)
            for (let i = 0; i < children.length; i++) { const c = children[i]
                if (c !== r2l && c !== r2v && c.visible && c.width > 0 && c.width < width - 40 && c.x > width * 0.3) m = Math.min(m, c.x - 8) }
            return m }
        TextFade { id: r2l; x: Theme.gg ? 10 : 14; anchors.verticalCenter: parent.verticalCenter; text: parent.label; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15
                width: Math.min(implicitWidth, Math.max(60, r2.free - x)); height: implicitHeight; align: Text.AlignLeft; wrap: Text.Wrap; lines: 2; elide: Text.ElideRight }
        TextFade { id: r2v; width: Math.min(implicitWidth, r2.width * 0.6); height: implicitHeight; align: Text.AlignRight; elide: Text.ElideMiddle; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15; anchors.right: parent.right; anchors.rightMargin: Theme.gg ? 10 : 14; anchors.verticalCenter: parent.verticalCenter
                text: parent.value; color: Theme.textSecondary }
    }
    // Deslizador como el de macOS 27: pista fina y tirador en cápsula blanca con sombra
    component GSlider: Item {
        id: gs
        opacity: enabled ? 1 : 0.38   // deshabilitado: atenuado, como macOS
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        property real value: 0
        property int dots: 0           // puntos de referencia bajo la pista, sin encajar (deslizador de Liquid Glass)
        property real at: Math.max(0, Math.min(1, value))
        property bool drag: false      // arrastrando sigue al dedo; un clic en la pista lo lleva hasta ahí
        Behavior on at { enabled: gs.ticks > 1 || !gs.drag; NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutQuad } }
        property int ticks: 0          // marcas de graduación bajo la pista (como macOS); con marcas, el valor encaja en ellas
        signal moved(real v)
        height: 22
        Repeater {
            model: gs.ticks
            Rectangle { required property int index
                        x: 11 + index * (gs.width - 22) / Math.max(1, gs.ticks - 1) - 0.5; y: gs.height / 2 + 7; width: 1; height: 5
                        color: Theme.tone(Qt.rgba(1, 1, 1, 0.32), Qt.rgba(0, 0, 0, 0.28)) }
        }
        Repeater {
            model: gs.dots
            Rectangle { required property int index
                        x: 11 + index * (gs.width - 22) / Math.max(1, gs.dots - 1) - 1; y: gs.height / 2 + 7; width: 2; height: 2; radius: 1
                        color: Theme.tone(Qt.rgba(1, 1, 1, 0.35), Qt.rgba(0, 0, 0, 0.30)) }
        }
        Rectangle { id: gtr; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2
                    color: Theme.tone(Qt.rgba(1, 1, 1, 0.16), Qt.rgba(0, 0, 0, 0.10))
            Rectangle { width: gs.at * parent.width; height: parent.height; radius: 2; color: Theme.accent } }
        Rectangle { x: gs.at * (gs.width - width); anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 16; radius: 8; color: "white"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
                    Rectangle { z: -1; x: 0; y: 1; width: parent.width; height: parent.height; radius: 8; color: Qt.rgba(0, 0, 0, 0.12) } }
        MouseArea { anchors.fill: parent; anchors.margins: -6
                    function upd(m) { let v = Math.max(0, Math.min(1, (m.x - 6 - 11) / (gs.width - 22)))
                                      if (gs.ticks > 1) v = Math.round(v * (gs.ticks - 1)) / (gs.ticks - 1)
                                      gs.moved(v) }
                    property real x0: 0
                    onPressed: (m) => { x0 = m.x; upd(m) }
                    onPositionChanged: (m) => { if (!pressed) return; if (Math.abs(m.x - x0) > 2) gs.drag = true; upd(m) }
                    onReleased: gs.drag = false; onCanceled: gs.drag = false }
    }
    // Botón emergente de macOS: valor (con punto de color opcional) y botón redondo ⌃⌄; al pulsar abre el menú con la opción elegida encima
    component PopSel: Item {
        id: pb
        property var options: []
        property int current: 0
        property string placeholder: "—"
        property var dots: []              // color de cada opción (opcional)
        signal picked(int i)
        function open() { popMenu.show(pb, options, current, (i) => pb.picked(i)) }
        opacity: enabled ? 1 : 0.38
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        width: pbR.width + 28; height: 26
        Row { id: pbR; anchors.right: pbC.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
              Rectangle { visible: pb.dots.length > 0; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: pb.dots[Math.max(0, pb.current)] || "transparent" }
              TextFade { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, Math.max(80, (pb.parent ? pb.parent.width : 600) * 0.6 - 28)); height: implicitHeight; wrap: Text.Wrap; lines: 2; elide: Text.ElideRight; align: Text.AlignRight
                     text: pb.current >= 0 && pb.current < pb.options.length ? pb.options[pb.current] : pb.placeholder
                     color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13 } }
        Rectangle { id: pbC; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 10
                    color: pbM.pressed ? Theme.fillPressed : Theme.tone(Qt.rgba(1, 1, 1, pbM.containsMouse ? 0.16 : 0.10), Qt.rgba(0, 0, 0, pbM.containsMouse ? 0.10 : 0.06))
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
            Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 1; name: "pan-up-symbolic"; size: 11; color: Theme.textPrimary }
            Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 8; name: "pan-down-symbolic"; size: 11; color: Theme.textPrimary } }
        // Como en macOS: se puede pulsar y soltar (el menú se queda) o pulsar, arrastrar hasta la opción y soltar ahí
        MouseArea { id: pbM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; preventStealing: true   // la página no se queda el arrastre
                    property bool moved: false
                    onPressed: { moved = false; pb.open() }
                    onPositionChanged: (m) => { if (!pressed) return
                        const p = mapToItem(popM, m.x, m.y), i = p.x >= 0 && p.x <= popM.width ? popM.rowAt(p.y - popM.pad) : -1
                        if (i !== popM.current) moved = true
                        if (moved) popM.pick(i) }
                    onReleased: if (moved) { if (popM.current >= 0) popM.trigger(popM.current); else popMenu.up = false } }
        KeyFocus { radius: 8; role: Accessible.ComboBox; name: pb.options[pb.current] || pb.placeholder; onPress: pb.open() }
    }
    // Hora con flechas ⌃⌄, como los campos de hora de macOS: de 15 en 15 minutos; manteniendo pulsado, sigue
    component TimeStep: Rectangle {
        id: ts
        property string time: "00:00"
        property string name: ""
        signal picked(string t)
        function by(n) { const p = time.split(":"), m = (((+p[0]) * 60 + (+p[1]) + n * 15) % 1440 + 1440) % 1440
                         picked(String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0")) }
        width: Settings.clock24 ? 72 : 102; height: 24; radius: 6; color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white"); border.width: 1; border.color: Theme.hairline
        LabelF { x: 9; anchors.verticalCenter: parent.verticalCenter; text: Theme.hour(ts.time); tabular: true }
        Repeater {
            model: [1, -1]
            Rectangle {
                required property int modelData; required property int index
                x: ts.width - 21; y: 2 + index * 10; width: 18; height: 10; radius: 4
                color: tsM.pressed ? Theme.fillPressed : tsM.containsMouse ? Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(0, 0, 0, 0.08)) : Theme.clear
                Behavior on color { ColorAnimation { duration: Theme.cPress } }
                Icon { anchors.centerIn: parent; name: index ? "pan-down-symbolic" : "pan-up-symbolic"; size: 11; color: Theme.textPrimary }
                MouseArea { id: tsM; anchors.fill: parent; hoverEnabled: true; onPressed: { ts.by(modelData); tsR.interval = 400; tsR.start() } onReleased: tsR.stop(); onCanceled: tsR.stop() }
                Timer { id: tsR; repeat: true; onTriggered: { interval = 70; ts.by(modelData) } }
            }
        }
        KeyFocus { radius: 6; role: Accessible.SpinBox; name: ts.name + " " + ts.time; onPress: ts.by(1); Keys.onUpPressed: ts.by(1); Keys.onDownPressed: ts.by(-1) }
    }
    // Hoja de cuentas de internet: se crea al entrar en su página
    readonly property Item accSheet: accL.item
    Loader { id: accL; anchors.fill: parent; z: 80; active: false; readonly property bool want: win.page === 29; onWantChanged: if (want) active = true
             Component.onCompleted: if (want) active = true
             sourceComponent: Component { AccountSheet { topInset: win.titlebarHeight } } }
    // Hojas de Tiempo de uso: código, límites y apps permitidas. Al salir de sus páginas, el código se vuelve a pedir
    readonly property Item useSheet: useL.item
    readonly property bool usePart: win.page >= 30 && win.page <= 34
    onUsePartChanged: if (useL.item) useL.item.key = ""
    Loader { id: useL; anchors.fill: parent; z: 80; active: false; readonly property bool want: win.usePart; onWantChanged: if (want) active = true
             Component.onCompleted: { if (want) active = true; Usage.watch(); if (AppConfig.demo.indexOf("uso") === 0) Usage.demo() }
             sourceComponent: Component { UsageSheet { topInset: win.titlebarHeight } } }
    Item {
        id: popMenu
        property bool up: false
        property var cb: null
        property point anchor: Qt.point(0, 0)
        property int cur: 0
        parent: win.contentItem; anchors.fill: parent; z: 900; visible: popM.opacity > 0.01
        function show(src, options, current, f) {
            cb = f
            popM.items = options.map((o, i) => ({ label: o, checked: i === current, cmd: String(i) }))
            anchor = src.mapToItem(popMenu, src.width, src.height / 2); cur = Math.max(0, current)
            up = true; popM.current = cur; popM.forceActiveFocus()
        }
        // Como en macOS: se cierra al cambiar de página o de tamaño, o al pasar a otra app (se quedaba flotando, lejos de su botón)
        onWidthChanged: up = false
        onHeightChanged: up = false
        Connections { target: win; function onActiveChanged() { if (!win.active) popMenu.up = false } }
        MouseArea { anchors.fill: parent; enabled: popMenu.up; acceptedButtons: Qt.AllButtons; onPressed: popMenu.up = false; onWheel: (w) => w.accepted = true }
        // La opción elegida queda justo sobre el botón; sin salirse nunca de la ventana
        MenuPopup { id: popM; solid: true
                    enabled: popMenu.up; opacity: popMenu.up ? 1 : 0
                    Behavior on opacity { id: bh1; NumberAnimation { duration: Theme.d(bh1.targetValue === 1 ? Theme.durMenuOpen : Theme.durMenuClose) } }
                    x: Math.max(win.sh + 8, Math.min(popMenu.width - win.sh - 8 - width, popMenu.anchor.x + 8 - width))
                    y: Math.max(win.sh + 8, Math.min(popMenu.height - win.sh - 8 - height, popMenu.anchor.y - pad - (popMenu.cur + 0.5) * itemH))
                    onActivated: (c) => { popMenu.up = false; if (popMenu.cb) popMenu.cb(parseInt(c)) }
                    Keys.onEscapePressed: popMenu.up = false }
    }
    // Marca de la opción elegida
    component Tick: Icon {
        property bool on: false
        opacity: on ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        name: "object-select-symbolic"; size: 16; color: Theme.accent
    }
    // Aviso de error: se despliega al llegar y se pliega, aún con su texto, al irse
    component Fault: Desplegable {
        property string text: ""
        open: text !== ""
        onTextChanged: if (text !== "") ftT.text = text
        Hint { id: ftT; width: parent.width; color: Theme.red }
    }
    // Título de sección sobre un grupo (como en Ajustes de macOS)
    component Section: Text {
        id: sec
        // La primera de la página va pegada arriba; las demás dejan el aire de macOS (57 entre tarjetas)
        readonly property bool firstVis: {
            for (let me = sec, p = parent, n = 0; p && n < 2; n++) {
                const ch = p.children; let f = null
                for (let i = 0; i < ch.length && !f; i++) if (ch[i].visible) f = ch[i]
                if (f !== me) return false
                if (p.objectName !== "plegable") return true
                me = p.parent; p = me.parent
            }
            return false
        }
        leftPadding: 10; topPadding: firstVis ? 4 : 21
        color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold
    }
    // Botón pequeño gris de macOS («Abrir…», «Restaurar»)
    component SmallBtn: Rectangle {
        id: sb
        property string text
        signal clicked()
        width: sbT.now.implicitWidth + 22; height: 24; radius: 6
        Behavior on width { enabled: sb.live; NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
        property bool live: false; Component.onCompleted: Qt.callLater(() => { live = true })
        color: sbM.pressed ? Theme.fillPressed : Theme.tone(Qt.rgba(1, 1, 1, sbM.containsMouse ? 0.17 : 0.12), (sbM.containsMouse ? "#F4F4F6" : "white"))
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 1; border.color: Theme.tone(Qt.rgba(0, 0, 0, 0), Qt.rgba(0, 0, 0, 0.1)); visible: border.color.a > 0 }
        TextFade { id: sbT; anchors.centerIn: parent; text: sb.text; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12 }
        scale: sbM.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: Theme.tPress; easing.type: Easing.OutCubic } }
        MouseArea { id: sbM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sb.clicked() }
        KeyFocus { name: sb.text; onPress: sb.clicked() }
    }
    // Tesela casi negra con el símbolo en color, como los iconos de Ajustes de macOS 27
    component SymTile: Rectangle {
        id: st
        property var m: ({})
        property int size: 20
        readonly property real k: size / 20
        width: size; height: size; radius: size * 0.27
        color: Theme.tone("#121214", "#1B1B1D")
        Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.09), Qt.rgba(1, 1, 1, 0)); visible: border.color.a > 0 }
        Icon { visible: !st.m.g; anchors.centerIn: parent; name: st.m.icon || ""; size: Math.round(16 * st.k); color: st.m.c || win.grey }
        // Aspecto: círculo con media luna; Fondo: flor de ocho pétalos; Fecha y hora: reloj; Escritorio y Dock: pantalla con Dock
        Rectangle { visible: st.m.g === "aspecto"; anchors.centerIn: parent; width: 13 * st.k; height: width; radius: width / 2; color: "white"
            Rectangle { anchors.centerIn: parent; width: 7 * st.k; height: width; radius: width / 2; color: st.color
                Item { x: parent.width / 2; width: parent.width / 2; height: parent.height; clip: true
                       Rectangle { x: -parent.width; width: parent.width * 2; height: width; radius: width / 2; color: "white" } } } }
        Item { visible: st.m.g === "fondo"; anchors.centerIn: parent; width: 14 * st.k; height: width
            Repeater { model: st.m.g === "fondo" ? 8 : 0
                Rectangle { required property int index; x: parent.width / 2 - width / 2; y: 0; width: 4.2 * st.k; height: 5 * st.k; radius: width / 2
                            color: "transparent"; border.width: 1.1 * st.k; border.color: st.m.c || "white"
                            transform: Rotation { origin.x: 2.1 * st.k; origin.y: 7 * st.k; angle: index * 45 } } } }
        Rectangle { visible: st.m.g === "reloj"; anchors.centerIn: parent; width: 13 * st.k; height: width; radius: width / 2
                    color: "transparent"; border.width: 1.4 * st.k; border.color: st.m.c || "white"
            Rectangle { x: 5.8 * st.k; y: 2.8 * st.k; width: 1.4 * st.k; height: 4.4 * st.k; radius: width / 2; color: st.m.c || "white" }
            Rectangle { x: 5.8 * st.k; y: 5.8 * st.k; width: 4 * st.k; height: 1.4 * st.k; radius: height / 2; color: st.m.c || "white" } }
        Rectangle { visible: st.m.g === "dock"; anchors.centerIn: parent; width: 14 * st.k; height: 11 * st.k; radius: 2.5 * st.k
                    color: "transparent"; border.width: 1.3 * st.k; border.color: st.m.c || "white"
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 2.3 * st.k
                        width: 9 * st.k; height: 2.4 * st.k; radius: 1 * st.k; color: st.m.c || "white" } }
    }
    // Tarjeta de cabecera: icono de 48, título de 22 y descripción centrada (General, Accesibilidad…)
    component HeaderCard: Rectangle {
        id: hc
        property var m: ({}); property string text
        width: parent.width; height: Math.max(130, hcT.y + hcT.height + 19); radius: 12; color: Theme.cardBg
        SymTile { anchors.horizontalCenter: parent.horizontalCenter; y: 26; size: 48; m: hc.m }
        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 85; text: hc.m.name || ""; color: Theme.textPrimary
               font.family: Theme.fontFamily; font.pixelSize: 22; font.letterSpacing: Theme.track(22); font.weight: Font.Bold }
        Text { id: hcT; x: 20; y: 115; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: hc.text; color: Theme.textSecondary
               font.family: Theme.fontFamily; font.pixelSize: 13; font.letterSpacing: Theme.letterSpacing; lineHeightMode: Text.FixedHeight; lineHeight: 17 }
    }
    // Fila que lleva a otra página: tesela de 22, nombre y flecha
    component LinkRow: Rectangle {
        id: lr
        property var m: ({})
        property string note
        readonly property bool first: { const ch = parent ? parent.children : []; for (let i = 0; i < ch.length; i++) if (ch[i] === lr || (ch[i].visible && ch[i].height > 0)) return ch[i] === lr; return true }
        width: parent ? parent.width : 0; height: 49; radius: 12; color: lrM.pressed ? Theme.fillHover : Theme.clear
        Behavior on color { ColorAnimation { duration: Theme.cPress } }
        Line { visible: !lr.first; x: 10; width: parent.width - 20 }
        SymTile { x: 13; anchors.verticalCenter: parent.verticalCenter; size: 22; m: lr.m }
        Label { x: 48; anchors.verticalCenter: parent.verticalCenter; text: lr.m.name || "" }
        Label { anchors.right: lrC.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: lr.note; color: Theme.textSecondary }
        Icon { id: lrC; anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 15; color: Theme.textSecondary; opacity: 0.7 }
        MouseArea { id: lrM; anchors.fill: parent; onClicked: win.page = lr.m.idx }
        KeyFocus { gap: -3; name: lr.m.name || ""; onPress: win.page = lr.m.idx }
    }
    // Tiempo de uso: cuánto ha cambiado respecto a la semana anterior
    component UseTrend: Row {
        id: ut
        property var rep: ({})
        property real room: 9999            // si la frase no cabe, solo el porcentaje
        readonly property int p: rep.percent || 0
        spacing: 5; visible: !!rep.known && p !== 0
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: Theme.textSecondary
                    Icon { anchors.centerIn: parent; name: ut.p > 0 ? "go-up-symbolic" : "go-down-symbolic"; size: 11; color: Theme.cardBg } }
        Label { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; color: Theme.textSecondary; text: utL.implicitWidth + 21 <= ut.room ? utL.text : qsTr("%1 %").arg(Math.abs(ut.p)) }
        Label { id: utL; visible: false; font.pixelSize: 12; text: qsTr("%1 % respecto a la semana anterior").arg(Math.abs(ut.p)) }
    }
    component SwRow: Row2 {
        id: swr
        property bool on: false
        signal toggled(bool v)
        value: ""
        Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: swr.on; enabled: swr.enabled; onToggled: (v) => swr.toggled(v) }
    }

    // Barra lateral (de borde a borde; los semáforos quedan dentro)
    Item {
        id: side
        width: win.sidebarWidth; height: parent.height
        Rectangle { visible: !Theme.gg; anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.16, 0.45) }
        SidebarGlass { anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; active: win.active; z: -1 }
        // Búsqueda
        Rectangle {
            x: 9; y: 9; width: parent.width - 20; height: 28; radius: 14; color: Theme.tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(1, 1, 1, 0.45))
            border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(0, 0, 0, 0.13))
            Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 15; color: Theme.textSecondary }
            FieldInset { radius: parent.radius; focused: q.activeFocus }   // hundido y anillo de foco, como macOS
            TextInput {
                id: q
                cursorDelegate: TextCursor {}
                x: 28; width: parent.width - 54; anchors.verticalCenter: parent.verticalCenter; color: Theme.textPrimary; clip: true
                font.family: Theme.fontFamily; font.pixelSize: 13; onTextChanged: { const was = win.query.trim() !== ""; win.query = text; if (was !== (text.trim() !== "")) sideSw.run(0); else { win.rows = win.shown; glide.stop(); sideFlick.contentY = 0 } }
                selectByMouse: true; selectionColor: Theme.textSelection; selectedTextColor: color
                Keys.onEscapePressed: text = ""
                Keys.onReturnPressed: if (win.query.trim() !== "" && win.shown.length) win.page = win.shown[0].idx
                FieldHint { x: 1; text: qsTr("Buscar"); color: Theme.textSecondary; font: parent.font }
            }
            Icon { visible: opacity > 0; opacity: q.text !== "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                   anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; name: "process-stop-symbolic"; size: 14; color: Theme.textSecondary
                   MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: q.text = "" } }
        }
        Flickable {
            id: sideFlick
            x: 9; y: 48; width: Settings.scrollAlways && contentHeight > height ? 238 : 255; height: parent.height - y - 1; clip: true   // con el carril de desplazamiento a la vista, le deja su sitio
            onHeightChanged: revealT.restart()
            Timer { id: revealT; interval: 30 }   // con las medidas ya asentadas
            NumberAnimation { id: glide; target: sideFlick; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth }
            contentHeight: sideCol.height + 10; boundsBehavior: Flickable.DragAndOvershootBounds
            Column {
                id: sideCol
                width: parent.width
                // Cuenta: avatar, nombre y tipo de cuenta
                Rectangle {
                    id: acc
                    opacity: Theme.edge(sideFlick, y, height)
                    visible: !win.finding
                    width: parent.width; height: 48; radius: 8
                    color: um.pressed ? Theme.tileFill : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.cPress } }
                    readonly property var me: Users.users.find(u => u.name === Sessions.currentUserName()) || Users.users[0]
                    Avatar { x: 6; y: 1; user: acc.me ? acc.me.name : ""; display: acc.me ? acc.me.display : "" }
                    Label { x: 52; y: 4; width: parent.width - 58; elide: Text.ElideRight; text: acc.me ? acc.me.display : ""; font.weight: Font.Bold }
                    Text { x: 52; y: 22; text: qsTr("Cuenta de BC OS"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    MouseArea { id: um; anchors.fill: parent; onClicked: win.page = 4 }
                }
                Item { width: 1; height: win.finding ? 4 : 9 }
                Repeater {
                    model: win.rows
                    Item {
                        id: sr
                        opacity: Theme.edge(sideFlick, y, height)
                        required property var modelData
                        function reveal() { if (!sel) return
                            const fits = (c) => y >= c && y + height + 8 <= c + sideFlick.height
                            let c = sideFlick.contentY
                            if (y + height + 8 > c + sideFlick.height) c = Math.min(sideFlick.contentHeight - sideFlick.height, y + height + 8 - sideFlick.height)
                            else if (y < c) c = Math.max(0, y - 57)
                            // Nunca a medio esconder la cuenta: dejaba un hueco vacío bajo el buscador
                            if (c > 0 && c < 57 && !win.finding) c = fits(0) ? 0 : Math.min(57, sideFlick.contentHeight - sideFlick.height)
                            if (Math.abs(c - sideFlick.contentY) < 1) return
                            if (win.ready && win.visible && !win.resizing) { glide.to = c; glide.restart() } else sideFlick.contentY = c }
                        Connections { target: revealT; function onTriggered() { sr.reveal() } }
                        onSelChanged: revealT.restart()
                        readonly property bool sel: !modelData.sep && !modelData.hit && modelData.idx === (win.finding ? win.page : win.sidePage)
                        width: parent.width; height: modelData.sep ? 13 : modelData.hit ? 26 : 32
                        Rectangle {
                            visible: !modelData.sep
                            anchors.fill: parent; radius: 8
                            color: parent.sel ? (win.active ? Theme.accent : Theme.tileFill) : modelData.hit && ma.containsMouse ? Theme.tileFill : win.active ? Theme.off(Theme.accent) : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            SymTile { visible: !modelData.hit; x: 9; anchors.verticalCenter: parent.verticalCenter; m: modelData }
                            TextFade { x: 36; width: parent.width - 42; align: Text.AlignLeft; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: modelData.name || ""; font.family: Theme.fontFamily
                                    font.pixelSize: modelData.hit ? 12 : 13; font.weight: parent.parent.sel ? Font.DemiBold : modelData.hit ? Font.Normal : Font.Medium
                                    color: parent.parent.sel && win.active ? "white" : modelData.hit ? Theme.textSecondary : Theme.textPrimary
                                    Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onPressed: win.page = modelData.idx }
                        }
                    }
                }
                Label { visible: win.rows.length === 0; width: parent.width; topPadding: 24; horizontalAlignment: Text.AlignHCenter; text: qsTr("Sin resultados"); color: Theme.textSecondary }
            }
        }
        OverlayScroll { flick: sideFlick; edge: Settings.scrollAlways ? -24 : -7; insetTop: 0; insetBottom: 3 }
    }

    Swap { id: pageSw; target: pageFlick; shift: 18
           onSwap: { win.drawn = win.page; pageFlick.cancelFlick(); pageFlick.contentY = 0 } }      // si seguía el impulso, la página nueva se abría ya desplazada
    // Cada panel se crea la primera vez que se entra en él y después se conserva (antes se creaban los 25 al abrir)
    // Abierta desde otra app en una sección concreta: la página baja hasta ella
    // Algo que se acaba de desplegar y no cabe: la página baja lo justo para verlo entero
    function uncover(it) { const y = it.mapToItem(pageFlick.contentItem, 0, 0).y, to = Math.min(y - 14, y + it.height + 14 - pageFlick.height); if (to > pageFlick.contentY + 1) { toSect.to = Math.max(0, Math.min(pageFlick.contentHeight - pageFlick.height, to)); toSect.restart() } }
    function revealIn(it) { const y = it.mapToItem(pageFlick.contentItem, 0, 0).y; toSect.to = Math.max(0, Math.min(pageFlick.contentHeight - pageFlick.height, y - 14)); toSect.restart() }
    NumberAnimation { id: toSect; target: pageFlick; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth }
    component Page: Loader {
        property int idx
        readonly property bool want: win.ready && win.page === idx
        x: 2; y: 11; width: parent ? parent.width - 4 : 0   // los bordes de los controles de los lados no se recortan
        visible: win.drawn === idx
        active: false
        onWantChanged: if (want) active = true
    }
    Flickable {
        id: pageFlick
        EdgeFade { flick: pageFlick }
        x: win.sidebarWidth + 18; y: 1; width: parent.width - x - 18; height: parent.height - y - 1
        // Alto de la página visible (todas las páginas son hijas directas): así cualquier página larga se desplaza
        contentHeight: { let h = height; const ch = contentItem.children; for (let i = 0; i < ch.length; i++) if (ch[i].visible) h = Math.max(h, ch[i].y + ch[i].height + 20); return h }
        clip: true

        // 0 General: tarjeta y enlaces a sus subpáginas, como en macOS
        Page { idx: 0; sourceComponent: Column {
            spacing: 10
            HeaderCard { m: win.pages.find(x => x.idx === 0)
                         text: qsTr("Gestiona la configuración y las preferencias generales de BC OS, como las actualizaciones de software, el idioma, la fecha y hora, etc.") }
            Repeater {
                model: 3
                Group {
                    id: lg
                    required property int index
                    Repeater { model: win.subs.filter(x => x.grp === lg.index)
                               LinkRow { required property var modelData; m: modelData
                                         note: modelData.idx === 17 && Quick.rebootPending() ? qsTr("Reinicio pendiente") : modelData.idx === 28 && !Backup.configured ? qsTr("Sin configurar") : "" } }
                }
            }
        } }

        // 6 Aspecto (medidas de macOS 27)
        Page { idx: 6; sourceComponent: Column {
            id: pageCol6
            Connections { target: win; function onDemoMenu() { hlSel.open() } }
            spacing: 10
            // Miniatura del escritorio: fondo, menú resaltado con el color de énfasis y una ventana asomando
            component Desk: Item {
                id: dk
                property bool night: false
                width: 68; height: 46
                RoundGrad { anchors.fill: parent; radius: 8; from: dk.night ? "#3B31B0" : "#9FC3FA"; to: dk.night ? "#0B0A35" : "#2C50C9" }
                Rectangle { x: 5; y: 3; width: 4; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.85) }
                Rectangle { x: 5; y: 10; width: 36; height: 6; radius: 2; color: Theme.accent }
                Rectangle { x: 20; y: 25; width: 48; height: 21; radius: 8; color: dk.night ? "#161618" : "#FFFFFF"
                    Rectangle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: 9; height: 9; color: parent.color }
                    Row { x: 8; y: 8; spacing: 4; Repeater { model: [Theme.close, Theme.minimize, Theme.zoom]
                          Rectangle { required property color modelData; width: 6; height: 6; radius: 3; color: modelData } } } }
            }
            Group {
                Item {
                    width: parent.width; height: 86
                    Label { x: 10; y: 11; text: qsTr("Aspecto") }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 12; y: 12; spacing: 14
                        Repeater {
                            model: [ { v: "light", t: qsTr("Claro") }, { v: "dark", t: qsTr("Oscuro") }, { v: "auto", t: qsTr("Automático") } ]
                            Item {
                                id: ap
                                required property var modelData
                                readonly property bool sel: Settings.appearance === modelData.v
                                width: 68; height: 66
                                Rectangle { opacity: ap.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: -3; y: -3; width: 74; height: 52; radius: 12; color: Theme.accent }
                                Desk { night: ap.modelData.v === "dark" }
                                Item { visible: ap.modelData.v === "auto"; x: 34; width: 34; height: 46; clip: true; Desk { x: -34; night: true } }
                                TextFade { anchors.horizontalCenter: parent.horizontalCenter; y: 50; text: ap.modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                                       font.weight: ap.sel ? Font.DemiBold : Font.Normal; color: ap.sel ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                MouseArea { anchors.fill: parent; onClicked: Settings.appearance = ap.modelData.v }
                            }
                        }
                    }
                }
                // Liquid Glass: vista previa sobre el fondo con barra de cristal y deslizador transparente ↔ tintado
                Item {
                    width: parent.width; height: 232
                    Line { x: 10; width: parent.width - 20 }
                    Label { x: 10; y: 12; text: qsTr("Liquid Glass") }
                    Rectangle {
                        id: lgPrev
                        anchors.right: parent.right; anchors.rightMargin: 10; y: 11; width: 284; height: 180; radius: 12; color: "#33415C"
                        PicFade { anchors.fill: parent; px: Qt.size(284, 180)   // Qt lo multiplica por la escala de la pantalla
                                source: win.drawn !== 6 ? "" : "image://redonda/12@284/50/" + (Settings.wallpaper !== "" ? Settings.wallpaper : ":/BCShell/assets/wallpaper-default.png") }
                        component Pill: Rectangle {
                            // Tinta del cristal: oscura si el cristal está tintado o el aspecto es claro (fondo claro detrás)
                            readonly property color ink: Theme.tone("white", Theme.ink)
                            y: 8; height: 36; radius: 18
                            property real tn: Settings.glassTint; Behavior on tn { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
                            color: Theme.tone(Qt.rgba(0.10, 0.10, 0.15, 0.30 + 0.60 * tn), Qt.rgba(1, 1, 1, 0.18 + 0.62 * tn))
                            border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.28), Qt.rgba(1, 1, 1, 0.7))
                        }
                        Pill { x: 8; width: 74
                               Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: "document-send-symbolic"; size: 18; color: parent.ink }
                               Icon { x: 45; anchors.verticalCenter: parent.verticalCenter; name: "view-more-symbolic"; size: 18; color: parent.ink } }
                        Pill { x: 89; width: 36
                               Icon { anchors.centerIn: parent; name: "edit-copy-symbolic"; size: 18; color: parent.ink } }
                        Pill { x: 132; width: 145
                               Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: 15; color: parent.ink; opacity: 0.75 }
                               Text { x: 31; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar"); color: parent.ink; opacity: 0.6; font.family: Theme.fontFamily; font.pixelSize: 13 } }
                        Rectangle { x: parent.width - 14; y: 54; width: 10; height: 21; radius: 5; color: Qt.rgba(0, 0, 0, 0.55) }
                        Item { anchors.bottom: parent.bottom; width: parent.width; height: 28; clip: true
                               Rectangle { y: -30; width: parent.width; height: 58; radius: 12; color: Theme.tone("#1E1E21", "#E6DFD8") }
                               Text { x: 16; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Bienvenido a BC OS"); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold } }
                    }
                    GSlider { x: lgPrev.x + 31; y: 201; width: 222; dots: 3
                              value: Settings.glassTint; onMoved: (v) => Settings.glassTint = v }
                    // Dos hojas superpuestas: en contorno (transparente) y rellenas (tintado)
                    Item { x: lgPrev.x + 10; y: 205; width: 16; height: 13
                           Rectangle { width: 12; height: 9; radius: 3; color: "transparent"; border.width: 1; border.color: Theme.textSecondary }
                           Rectangle { x: 3; y: 3; width: 12; height: 9; radius: 3; color: Theme.cardBg; border.width: 1; border.color: Theme.textSecondary } }
                    Item { x: lgPrev.x + 258; y: 205; width: 16; height: 13
                           Rectangle { width: 12; height: 9; radius: 3; color: Theme.textSecondary }
                           Rectangle { x: 2; y: 2; width: 14; height: 11; radius: 4; color: Theme.cardBg }
                           Rectangle { x: 3; y: 3; width: 12; height: 9; radius: 3; color: Theme.textSecondary } }
                }
            }
            Section { text: qsTr("Tema") }
            // Colores de énfasis de macOS; «o»: el tono que guardaban las versiones anteriores
            readonly property var accents: [ { c: "#007AFF", o: Theme.blue, n: qsTr("Azul") }, { c: "#953D96", o: Theme.purple, n: qsTr("Morado") }, { c: "#F74F9E", o: Theme.pink, n: qsTr("Rosa") },
                                     { c: "#E0383E", o: Theme.red, n: qsTr("Rojo") }, { c: "#F7821B", o: Theme.orange, n: qsTr("Naranja") }, { c: "#FFC726", o: Theme.yellow, n: qsTr("Amarillo") },
                                     { c: "#62BA46", o: Theme.green, n: qsTr("Verde") }, { c: "#8C8C8C", o: Theme.gray, n: qsTr("Grafito") } ]
            function which(v) { const u = v.toUpperCase(); return accents.findIndex(a => a.c === u || a.o === u) }
            Group {
                Item {
                    width: parent.width; height: 63
                    Label { x: 10; y: 11; text: qsTr("Color") }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 10; y: 10; spacing: 12
                        component Swatch: Item {
                            id: sc
                            property bool sel: false; property string name; property color ring
                            default property alias face: scF.data
                            signal clicked()
                            width: 24; height: 46
                            Rectangle { opacity: sc.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } x: -4; y: -4; width: 32; height: 32; radius: 16; color: "transparent"; border.width: 3; border.color: sc.ring }
                            Item { id: scF; width: 24; height: 24; scale: sc.sel ? 0.92 : 1; Behavior on scale { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
                            Text { opacity: sc.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: 28; text: sc.name; color: Theme.textSecondary
                                   font.family: Theme.fontFamily; font.pixelSize: 11 }
                            MouseArea { anchors.fill: parent; onClicked: sc.clicked() }
                        }
                        // Multicolor (el azul de BC OS); al pulsarlo se puede elegir cualquier otro color con el selector
                        Swatch {
                            id: customAccent
                            sel: pageCol6.which(Settings.accent) < 0; ring: Settings.accent
                            name: Settings.accent.toUpperCase() === "#2F7BF5" ? qsTr("Multicolor") : qsTr("Personalizado")
                            onClicked: { if (!sel) Settings.accent = "#2F7BF5"; accentPop.toggle(customAccent) }
                            Canvas {
                                anchors.fill: parent
                                onPaint: { const c = getContext("2d"), r = width / 2; c.reset()
                                           const g = c.createConicalGradient(r, r, 0); for (let i = 0; i <= 6; ++i) g.addColorStop(i / 6, Qt.hsva((i / 6) % 1, 0.85, 1, 1))
                                           c.fillStyle = g; c.beginPath(); c.arc(r, r, r, 0, 2 * Math.PI); c.fill() }
                            }
                            Popover { id: accentPop; ColorPicker { value: Settings.accent; onPicked: (c) => Settings.accent = hex(c) } }
                        }
                        Repeater {
                            model: pageCol6.accents
                            Swatch { required property var modelData; required property int index
                                     sel: pageCol6.which(Settings.accent) === index; name: modelData.n; ring: modelData.c; onClicked: Settings.accent = modelData.c
                                     Rectangle { anchors.fill: parent; radius: 12; color: modelData.c } }
                        }
                    }
                }
                Row2 { label: qsTr("Color de resaltado del texto"); value: ""
                       PopSel { id: hlSel; anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                options: [qsTr("Color de énfasis")].concat(pageCol6.accents.map(a => a.n)); dots: [String(Theme.accent)].concat(pageCol6.accents.map(a => a.c))
                                current: Settings.highlight === "" ? 0 : pageCol6.which(Settings.highlight) + 1
                                onPicked: (i) => Settings.highlight = i === 0 ? "" : pageCol6.accents[i - 1].c } }
            }
            Group {
                // Estilo de los iconos: dos muestras con el icono de Archivos
                Item {
                    width: parent.width; height: 70
                    Label { x: 10; y: 11; text: qsTr("Estilo de los iconos") }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 10; y: 12; spacing: 16
                        Repeater {
                            model: [ { v: "", t: qsTr("Por omisión") }, { v: "tintado", t: qsTr("Tintado") } ]
                            Item {
                                id: is
                                required property var modelData
                                readonly property bool sel: Settings.iconStyle === modelData.v
                                width: isT.implicitWidth; height: 52
                                Rectangle { opacity: is.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: -4; width: 38; height: 38; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.accent }
                                Image { anchors.horizontalCenter: parent.horizontalCenter; y: -2; width: 34; height: 34; sourceSize: Qt.size(34, 34); smooth: true; mipmap: true
                                        source: Quick.mini(":/BCShell/apps/system-file-manager.svg", is.modelData.v === "" ? "" : "" + AppConfig.accent) }
                                TextFade { id: isT; y: 36; text: is.modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                                       font.weight: is.sel ? Font.DemiBold : Font.Normal; color: is.sel ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: Settings.iconStyle = is.modelData.v }
                                KeyFocus { radius: 8; role: Accessible.RadioButton; on: is.sel; name: is.modelData.t; onPress: Settings.iconStyle = is.modelData.v }
                            }
                        }
                    }
                }
                Desplegable { open: Settings.iconStyle === "tintado"; Hint { padding: 10; topPadding: 0; text: qsTr("Los iconos toman el color de énfasis.") } }
            }
            Group {
                // Estilo de los widgets: cuatro miniaturas, como «Estilo de los iconos y widgets»
                Item {
                    width: parent.width; height: 70
                    Label { x: 10; y: 11; text: qsTr("Estilo de los widgets") }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 10; y: 12; spacing: 16
                        Repeater {
                            model: [ { v: "", t: qsTr("Por omisión"), a: "#3E9BFF", b: "#1459D6", s: Theme.yellow, n: "white" }, { v: "oscuro", t: qsTr("Oscuro"), a: "#2C2C30", b: "#0E0E10", s: "#FFC21F", n: "#EDEDF0" },
                                     { v: "traslucido", t: qsTr("Traslúcido"), a: "#5A5A60", b: "#2B2B2F", s: "#C9C9CE", n: "#F2F2F5" }, { v: "tintado", t: qsTr("Tintado"), a: "#1B1F2A", b: "#0B0D14", s: "", n: "" } ]
                            Item {
                                id: ws
                                required property var modelData
                                readonly property bool sel: Settings.widgetStyle === modelData.v
                                readonly property color sun: modelData.s || Qt.darker(Theme.accent, 1.5)
                                readonly property color cloud: modelData.n || Theme.accent
                                width: wsT.implicitWidth; height: 52
                                Rectangle { opacity: ws.sel ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.horizontalCenter: parent.horizontalCenter; y: -4; width: 38; height: 38; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.accent }
                                RoundGrad { anchors.horizontalCenter: parent.horizontalCenter; width: 30; height: 30; radius: 8; from: ws.modelData.a; to: ws.modelData.b
                                    Rectangle { x: 14; y: 7; width: 9; height: 9; radius: 4.5; color: ws.sun }
                                    Rectangle { x: 6; y: 15; width: 18; height: 8; radius: 4; color: ws.cloud }
                                    Rectangle { x: 9; y: 11; width: 10; height: 10; radius: 5; color: ws.cloud } }
                                TextFade { id: wsT; y: 36; text: ws.modelData.t; font.family: Theme.fontFamily; font.pixelSize: 11
                                       font.weight: ws.sel ? Font.DemiBold : Font.Normal; color: ws.sel ? Theme.textPrimary : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: Settings.widgetStyle = ws.modelData.v }
                            }
                        }
                    }
                }
            }
            Group {
                Row2 { label: qsTr("Mostrar barras de desplazamiento"); value: ""
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                readonly property var vals: ["auto", "desplazar", "siempre"]
                                options: [qsTr("Según el ratón o el trackpad"), qsTr("Al desplazarse"), qsTr("Siempre")]
                                current: Math.max(0, vals.indexOf(Settings.scrollBars)); onPicked: (i) => Settings.scrollBars = vals[i] } }
            }
        } }

        // 15 Accesibilidad
        Page { idx: 15; sourceComponent: Column {
            spacing: 10
            HeaderCard { m: win.pages.find(x => x.idx === 15); text: qsTr("Ajusta lo que se ve y cómo se mueve para que BC OS te resulte más cómodo.") }
            Section { text: qsTr("Visión") }
            Group {
                SwRow { label: qsTr("Reducir transparencia"); on: Settings.reduceTransparency; onToggled: (v) => Settings.reduceTransparency = v }
                SwRow { label: qsTr("Aumentar contraste"); on: Settings.increaseContrast; onToggled: (v) => Settings.increaseContrast = v }
                SwRow { label: qsTr("Reducir movimiento"); on: Settings.reducedMotion; onToggled: (v) => Settings.reducedMotion = v }
            }
            Section { text: qsTr("Puntero") }
            Group {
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
                Row2 { label: qsTr("Tamaño del puntero"); rowH: 46
                       Row { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                             Hint { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Normal") }
                             GSlider { width: 190; ticks: ptr.sizes.length; value: { let b = 0; for (let i = 0; i < ptr.sizes.length; i++) if (ptr.sizes[i] <= Pointer.size) b = i; return b / (ptr.sizes.length - 1) }
                                       onMoved: (v) => Pointer.size = ptr.sizes[Math.round(v * (ptr.sizes.length - 1))] }
                             Hint { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Grande") } } }
                Row2 { label: qsTr("Color del contorno")
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; options: ptr.inkNames; dots: ptr.inks; current: Math.max(0, ptr.inks.indexOf(Pointer.outline || "#FFFFFF")); onPicked: (i) => Pointer.outline = ptr.inks[i] } }
                Row2 { label: qsTr("Color del relleno")
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; options: ptr.inkNames; dots: ptr.inks; current: Math.max(0, ptr.inks.indexOf(Pointer.fill || "#000000")); onPicked: (i) => Pointer.fill = ptr.inks[i] } }
                Row2 { shown: Pointer.custom; label: qsTr("Volver al puntero normal"); SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Restaurar"); onClicked: Pointer.reset() } }
                SwRow { shown: Quick.realBlur; label: qsTr("Agitar el puntero del ratón para localizarlo"); on: Settings.shakeCursor; onToggled: (v) => Settings.shakeCursor = v }
            }
        } }

        // 16 Barra de menús
        Page { idx: 16; sourceComponent: Column {
            spacing: 10
            Group {
                SwRow { label: qsTr("Mostrar Spotlight"); on: Settings.barSpotlight; onToggled: (v) => Settings.barSpotlight = v }
                SwRow { label: qsTr("Mostrar la fuente de entrada"); on: Settings.barLayout; onToggled: (v) => Settings.barLayout = v }
                SwRow { shown: SystemStatus.hasBattery; label: qsTr("Mostrar el porcentaje de la batería"); on: Settings.barPercent; onToggled: (v) => Settings.barPercent = v }
            }
            Section { text: qsTr("Reloj") }
            Group {
                SwRow { label: qsTr("Formato de 24 horas"); on: Settings.clock24; onToggled: (v) => Settings.clock24 = v }
            }
            Hint { width: parent.width; text: qsTr("Los módulos del Centro de control se eligen dentro de él, con «Editar controles».") }
        } }

        // 7 Escritorio y Dock
        Page { idx: 7; sourceComponent: Column {
            id: pageCol7
            spacing: 10
            Section { visible: Theme.gg; text: qsTr("Dock") }
            Group {
                Item {
                    width: parent.width; height: 74
                    Label { x: 10; y: 10; text: qsTr("Tamaño") }
                    GSlider { x: 10; y: 30; width: parent.width - 20; value: (Settings.dockSize - 32) / 64; ticks: 9
                              onMoved: (v) => Settings.dockSize = Math.round(32 + 64 * v) }
                    Hint { x: 10; y: 54; text: qsTr("Pequeño"); font.pixelSize: 11 }
                    Hint { anchors.right: parent.right; anchors.rightMargin: 10; y: 54; text: qsTr("Grande"); font.pixelSize: 11 }
                }
            }
            Group {
                Row2 { label: qsTr("Posición en la pantalla"); value: ""
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                 readonly property var vals: ["left", "bottom", "right"]
                                 options: [qsTr("Izquierda"), qsTr("Abajo"), qsTr("Derecha")]
                                 current: Math.max(0, vals.indexOf(Settings.dockPosition))
                                 onPicked: (i) => Settings.dockPosition = vals[i] } }
                Row2 { label: qsTr("Al minimizar, usar"); value: ""
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                 options: [qsTr("Efecto genio"), qsTr("Efecto escala")]
                                 current: Settings.minimizeEffect === "escala" ? 1 : 0
                                 onPicked: (i) => Settings.minimizeEffect = i === 1 ? "escala" : "genio" } }
                Row2 { label: qsTr("Arrastrar ventanas a los bordes de la pantalla para organizarlas en mosaico"); value: ""; shown: Quick.realBlur
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.edgeTiling; onToggled: (v) => Settings.edgeTiling = v } }
                Row2 { label: qsTr("Ampliación"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.dockMagnify; onToggled: (v) => Settings.dockMagnify = v } }
                Row2 { label: qsTr("Ocultar y mostrar el Dock automáticamente"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.dockAutohide; onToggled: (v) => Settings.dockAutohide = v } }
                Row2 { label: qsTr("Mostrar apps recientes en el Dock"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.dockShowRecent; onToggled: (v) => Settings.dockShowRecent = v } }
                Row2 { label: qsTr("Restablecer las apps del Dock"); value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Restablecer"); onClicked: Settings.dockApps = [] } }
            }
            Section { text: qsTr("Widgets") }
            Group {
                Row2 { label: qsTr("Mostrar widgets en el escritorio"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.widgets; onToggled: (v) => Settings.widgets = v } }
                Row2 { label: qsTr("Volver a colocar los widgets en su columna"); value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Colocar")
                                  onClicked: { let l = {}; try { l = JSON.parse(Settings.widgetLayout || "{}") } catch (e) {}
                                                                                 for (const k of ["baterias", "app", "recordatorios", "tiempo", "calendario", "reloj", "musica", "fotos"]) delete l[k]; Settings.widgetLayout = JSON.stringify(l) } } }
            }
            Hint { width: parent.width; text: qsTr("Otras apps pueden añadir su widget dejando un archivo JSON en ~/.local/share/bc/widgets/.") }
            Section { text: qsTr("Esquinas activas") }
            Group {
                Repeater {
                    model: [qsTr("Arriba a la izquierda"), qsTr("Arriba a la derecha"), qsTr("Abajo a la izquierda"), qsTr("Abajo a la derecha")]
                    Row2 {
                        required property string modelData
                        required property int index
                        readonly property var opts: [ { v: "", t: "—" }, { v: "mission", t: qsTr("Mission Control") }, { v: "desktop", t: qsTr("Escritorio") },
                                                      { v: "launchpad", t: qsTr("Aplicaciones") }, { v: "notifications", t: qsTr("Notificaciones") },
                                                      { v: "notes", t: qsTr("Nota rápida") }, { v: "lock", t: qsTr("Bloquear pantalla") } ]
                        readonly property int cur: Math.max(0, opts.findIndex(o => o.v === (Settings.hotCorners[index] || "")))
                        label: modelData; value: ""
                        PopSel { id: hcSel; anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                 options: parent.opts.map(o => o.t); current: parent.cur
                                 onPicked: (i) => { const l = Settings.hotCorners.slice(); l[parent.index] = parent.opts[i].v; Settings.hotCorners = l } }
                    }
                }
            }
            Section { text: qsTr("Mission Control") }
            Group {
                Row2 { label: qsTr("Agrupar ventanas por aplicación"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.missionGroup; onToggled: (v) => Settings.missionGroup = v } }
            }
            Hint { width: parent.width; text: qsTr("Ctrl+↑ o F3, o desliza tres dedos hacia arriba. Ctrl+←/→ cambia de escritorio.") }
        } }

        // 8 Fondo de pantalla
        Page { idx: 8; sourceComponent: Column {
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
                    Section { text: wallSet.modelData.t }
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
                                            border.color: Theme.gg && !win.active ? Theme.windowBgInactive : Theme.windowFill }
                                // Elegido: anillo del color de acento separado de la foto, como macOS
                                Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border.width: 3; border.color: Theme.accent; visible: opacity > 0; opacity: parent.pick }
                                MouseArea { anchors.fill: parent; onClicked: Settings.wallpaper = (modelData === "liquid-abismo.jpg" ? "" : parent.path) }
                            }
                        }
                    }
                }
            }
            Section { text: qsTr("Salvapantallas") }
            Group {
                EnergyRow { label: qsTr("Iniciar el salvapantallas tras"); key: "salvapantallas"; def: 5; mins: [1, 2, 5, 10, 20, 0] }
                Row2 { label: qsTr("Fondo en movimiento en el salvapantallas y la pantalla de bloqueo"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.animatedWallpaper; onToggled: (v) => Settings.animatedWallpaper = v } }
            }
            Hint { width: parent.width; text: qsTr("El salvapantallas muestra tu fondo de pantalla acercándose despacio, con la hora. Se quita al mover el ratón o pulsar una tecla. El movimiento necesita aceleración gráfica.") }
        } }

        // 10 Wi-Fi
        Page { idx: 10; sourceComponent: Column {
            spacing: 10
            onVisibleChanged: if (visible) Quick.scanWifi()
            Component.onCompleted: Quick.scanWifi()
            Group {
                Row2 { label: qsTr("Wi-Fi"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                enabled: SystemStatus.hasWifi; on: SystemStatus.wifiEnabled; onToggled: (v) => { SystemStatus.setWifi(v); if (v) Quick.scanWifi() } } }
            }
            Hint { visible: !SystemStatus.hasWifi; text: qsTr("Este equipo no tiene adaptador Wi-Fi.") }
            Section { visible: SystemStatus.hasWifi; text: qsTr("Redes conocidas y cercanas") }
            Desplegable { open: SystemStatus.hasWifi && SystemStatus.wifiEnabled
            Rectangle {
                width: parent.width; height: Math.max(44, wl.height + 8); radius: 12; color: Theme.cardBg
                Column {
                    id: wl; x: 4; y: 4; width: parent.width - 8
                    Keyed { id: kWifi; list: Quick.networks; key: "ssid"; linger: Theme.tSlow }
                    Repeater {
                        model: kWifi.model
                        Desplegable { id: wd; required property string k; required property bool out; open: !out; arrive: !kWifi.quiet
                        Rectangle {
                            readonly property var modelData: kWifi.map[wd.k]
                            width: wl.width; height: 36; radius: 8; color: wm.containsMouse ? Theme.fillHover : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 16; color: Theme.textPrimary
                                   name: Icons.networkIcon(true, false, SystemStatus.signalBars(modelData.signal)) }
                            TextFade { x: 36; align: Text.AlignLeft; anchors.verticalCenter: parent.verticalCenter; text: modelData.ssid; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15; font.weight: modelData.active ? Font.DemiBold : Font.Normal }
                            Hint { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                   text: modelData.active ? qsTr("Conectado") : "" }
                            Icon { visible: modelData.secure && !modelData.active; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: Icons.lock; size: 14; color: Theme.textSecondary }
                            MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true
                                        onClicked: if (!modelData.active) { if (modelData.secure) { wpw.ssid = modelData.ssid; wpw.open = true; wpwIn.forceActiveFocus() } else Quick.connectWifi(modelData.ssid) } }
                        } }
                    }
                    Desplegable { open: Quick.networks.length === 0; Hint { padding: 10; text: Quick.busy ? qsTr("Buscando redes…") : qsTr("No se encontraron redes") } }
                }
            } }
            Desplegable { id: wpw; open: false; property string ssid
            Rectangle {
                width: parent.width; height: 40; radius: 12; color: Theme.cardBg; border.width: 2; border.color: Theme.accent
                TextInput {
                    cursorDelegate: TextCursor {}
                    id: wpwIn; anchors.fill: parent; anchors.leftMargin: 12; verticalAlignment: TextInput.AlignVCenter; echoMode: TextInput.Password
                            color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13
                            onAccepted: { Quick.connectWifi(wpw.ssid, text); text = ""; wpw.open = false }
                            FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Contraseña de «%1»").arg(wpw.ssid); color: Theme.textSecondary; font: parent.font } }
            } }
        } }

        // 11 Bluetooth
        Page { idx: 11; sourceComponent: Column {
            spacing: 10
            onVisibleChanged: if (visible && SystemStatus.bluetoothOn) Quick.scanBluetooth()
            Component.onCompleted: if (SystemStatus.bluetoothOn) Quick.scanBluetooth()
            Group {
                Row2 { label: qsTr("Bluetooth"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                enabled: SystemStatus.bluetoothAvailable; on: SystemStatus.bluetoothOn; onToggled: (v) => { SystemStatus.setBluetooth(v); if (v) Quick.scanBluetooth() } } }
            }
            Hint { visible: !SystemStatus.bluetoothAvailable; text: qsTr("Este equipo no tiene adaptador Bluetooth.") }
            Desplegable { open: SystemStatus.bluetoothOn
            Section { text: qsTr("Dispositivos") }
            Rectangle {
                width: parent.width; height: Math.max(44, bl.height + 8); radius: 12; color: Theme.cardBg
                Column {
                    id: bl; x: 4; y: 4; width: parent.width - 8
                    Keyed { id: kBt; list: Quick.btDevices; key: "mac"; linger: Theme.tSlow }
                    Repeater {
                        model: kBt.model
                        Desplegable { id: bd; required property string k; required property bool out; open: !out; arrive: !kBt.quiet
                        Rectangle {
                            readonly property var modelData: kBt.map[bd.k]
                            width: bl.width; height: 36; radius: 8; color: bm2.containsMouse ? Theme.fillHover : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: "bluetooth-active-symbolic"; size: 16; color: modelData.connected ? Theme.accent : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                            Label { x: 36; anchors.verticalCenter: parent.verticalCenter; text: modelData.name }
                            SmallBtn { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                       text: modelData.connected ? qsTr("Desconectar") : qsTr("Conectar"); onClicked: Quick.toggleBluetoothDevice(modelData.mac, !modelData.connected) }
                            MouseArea { id: bm2; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                        } }
                    }
                    Desplegable { open: Quick.btDevices.length === 0; Hint { padding: 10; text: Quick.busy ? qsTr("Buscando dispositivos…") : qsTr("No hay dispositivos") } }
                }
            } }
        } }

        // 12 Pantallas (como macOS: monitor con el fondo actual y la resolución en una lista agrupada)
        Page { idx: 12; sourceComponent: Column {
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
            Hint { visible: dispPage.fixedRes; width: parent.width
                   text: qsTr("Esta pantalla usa el framebuffer de la UEFI y su resolución la fija la máquina virtual. En VirtualBox, con la máquina apagada: VBoxManage setextradata \"BC OS\" VBoxInternal2/EfiGraphicsResolution 1920x1080") }
            Section { visible: !dispPage.fixedRes; text: qsTr("Resolución") }
            Group {
                visible: !dispPage.fixedRes
                Repeater {
                    model: ["auto"].concat(Quick.displayModes.length ? Quick.displayModes.slice(0, 10) : ["1280x800", "1440x900", "1600x900", "1920x1080", "2560x1440"])
                    delegate: Row2 {
                        required property string modelData
                        label: modelData === "auto" ? qsTr("Automática (recomendada)") : modelData.replace("x", " × ")
                        value: ""
                        Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                               on: dispPage.chosen === modelData }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { Quick.setDisplayMode(modelData); dispPage.chosen = modelData; hzTimer.restart() } }
                    }
                }
            }
            // Las de los MacBook como las pone macOS: la resolución Retina REAL del panel y la escala que da su tamaño
            // «aparente» por defecto (p. ej. Air 13″ M2–M4: 2560 × 1664 a 174 % = parece 1470 × 956). Así se ve igual que
            // en el MacBook (VirtualBox a pantalla completa en el Mac, con «Use Unscaled HiDPI Output»).
            Section { visible: !dispPage.fixedRes; text: qsTr("Como en un MacBook") }
            Group {
                visible: !dispPage.fixedRes
                Repeater {
                    model: [ { m: "2560x1664", l: "1470x956", e: "1.741", t: qsTr("MacBook Air 13″") },
                             { m: "3024x1964", l: "1512x982", e: "2", t: qsTr("MacBook Pro 14″") },
                             { m: "2880x1864", l: "1710x1112", e: "1.684", t: qsTr("MacBook Air 15″") },
                             { m: "3456x2234", l: "1728x1117", e: "2", t: qsTr("MacBook Pro 16″") } ]
                    delegate: Row2 {
                        required property var modelData
                        readonly property bool on: dispPage.chosen === modelData.m && dispPage.esc === modelData.e
                        label: modelData.t
                        value: ""
                        Text { anchors.right: parent.right; anchors.rightMargin: parent.on ? 36 : 14; Behavior on anchors.rightMargin { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } } anchors.verticalCenter: parent.verticalCenter
                               text: qsTr("parece %1 · %2").arg(modelData.l.replace("x", " × ")).arg(modelData.m.replace("x", " × "))
                               color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                               on: parent.on }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { dispPage.esc = modelData.e; Quick.setUiScale(modelData.e)
                                                 Quick.setDisplayMode(modelData.m); dispPage.chosen = modelData.m; hzTimer.restart() } }
                    }
                }
            }
            Hint { visible: !dispPage.fixedRes; width: parent.width
                   text: qsTr("Resolución Retina real con la escala de macOS: textos e iconos del mismo tamaño que en el MacBook y nítidos. Sin aceleración 3D pinta muchos más píxeles; si va lento, elige una resolución de la lista de arriba.") }
            Section { text: qsTr("Tamaño de la interfaz") }
            Group {
                Row2 {
                    label: qsTr("Texto e iconos"); value: ""
                    PopSel {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        readonly property var vals: ["auto", "1", "1.25", "1.5", "2"]
                        options: [qsTr("Auto"), "100 %", "125 %", "150 %", "200 %"]
                        current: vals.indexOf(dispPage.esc)   // escala de un MacBook (1.741…): ninguna marcada
                        onPicked: (i) => { dispPage.esc = vals[i]; Quick.setUiScale(vals[i]) }
                    }
                }
            }
            Hint { width: parent.width; text: qsTr("«Auto» elige el tamaño según la densidad real de la pantalla (como macOS en una Retina); más grande, más legible; más pequeño, más espacio.") }
            Section { text: qsTr("Frecuencia de actualización") }
            Group {
                Row2 {
                    label: qsTr("Frecuencia"); value: ""
                    PopSel {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        readonly property var rates: ["auto"].concat(Quick.refreshRates.slice(0, 5))
                        options: rates.map(r => r === "auto" ? qsTr("Máxima") : r + " Hz")
                        current: Math.max(0, rates.indexOf(dispPage.hz))
                        onPicked: (i) => { dispPage.hz = rates[i]; Quick.setRefreshRate(rates[i]) }
                    }
                }
            }
            Timer { id: hzTimer; interval: 1500; onTriggered: Quick.listDisplayModes() }
            Hint { width: parent.width; text: qsTr("La resolución y la frecuencia elegidas se recuerdan y se aplican en cada inicio. «Automática» usa la nativa del monitor (o el tamaño de la ventana de la máquina virtual); «Máxima», la frecuencia más alta que admita.") }
            // Turno de noche (Night Shift): horario y temperatura
            Section { text: qsTr("Turno de noche") }
            Group {
                Row2 {
                    label: qsTr("Programar"); value: ""
                    PopSel {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        options: [qsTr("Desactivado"), qsTr("Del atardecer al amanecer"), qsTr("Personalizado")]
                        current: Settings.nightSchedule === "" ? 0 : Settings.nightSchedule === "sol" ? 1 : 2
                        onPicked: (i) => Settings.nightSchedule = ["", "sol", "22:00-07:00"][i]
                    }
                }
                Row2 {
                    id: nightHours
                    readonly property var now: Settings.nightSchedule.split("-")
                    property var h: ["22:00", "07:00"]                                // al plegarse, sigue la última
                    onNowChanged: if (now.length === 2) h = now
                    shown: now.length === 2; label: qsTr("Horario"); value: ""
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                        Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Desde"); color: Theme.textSecondary }
                        TimeStep { name: qsTr("Desde"); time: nightHours.h[0] || "22:00"; onPicked: (t) => Settings.nightSchedule = t + "-" + nightHours.h[1] }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Hasta"); color: Theme.textSecondary }
                        TimeStep { name: qsTr("Hasta"); time: nightHours.h[1] || "07:00"; onPicked: (t) => Settings.nightSchedule = nightHours.h[0] + "-" + t }
                    }
                }
                SwRow { label: qsTr("Activar ahora"); on: Settings.mode === "night"; onToggled: (v) => Settings.mode = v ? "night" : "" }
                Row2 {
                    label: qsTr("Temperatura de color"); value: ""
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Menos cálida"); color: Theme.textSecondary; font.pixelSize: 11 }
                        GSlider { width: 160; value: (5500 - Settings.nightTemp) / 2800; onMoved: (v) => Settings.nightTemp = Math.round((5500 - v * 2800) / 50) * 50 }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Más cálida"); color: Theme.textSecondary; font.pixelSize: 11 }
                    }
                }
            }
            Hint { width: parent.width; text: qsTr("El turno de noche pasa los colores de la pantalla a tonos más cálidos cuando oscurece. El atardecer y el amanecer se calculan con la ciudad del widget del Tiempo.") }
            // BC Adaptive Renderer: un único nivel de calidad para todo el sistema (panel, apps, login y compositor)
            Section { text: qsTr("Calidad gráfica") }
            Group {
                Row2 {
                    label: qsTr("Calidad"); value: ""
                    PopSel {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        readonly property var vals: ["auto", "ultra", "alto", "equilibrado", "eficiente", "minimo"]
                        options: [qsTr("Automática"), qsTr("Ultra"), qsTr("Alta"), qsTr("Equilibrada"), qsTr("Eficiente"), qsTr("Mínima")]
                        current: Math.max(0, vals.indexOf(Render.quality))
                        onPicked: (i) => Render.setQuality(vals[i])
                    }
                }
                Row2 { label: qsTr("Nivel en uso"); value: Render.tierName }
                Row2 { label: qsTr("Gráficos"); value: Render.software ? Render.gpuSummary : Render.gpuSummary + " · " + (Render.backend === "vulkan" ? "Vulkan" : "OpenGL") }
            }
            Hint { width: parent.width; text: qsTr("«Automática» ajusta los efectos (cristal, desenfoque, sombras, animaciones) al equipo, a la batería y a la temperatura, y baja un nivel si se pierden fotogramas. Sin aceleración 3D no se puede subir por encima de «Eficiente».") }
        } }

        // 13 Teclado
        Page { idx: 13; sourceComponent: Column {
            id: kbPage
            spacing: 10
            property string current: Quick.keyboardLayout()
            Section { text: qsTr("Fuentes de entrada") }
            Group {
                Repeater {
                    model: [ { k: "es", t: qsTr("Español") }, { k: "latam", t: qsTr("Español (Latinoamérica)") }, { k: "us", t: qsTr("Inglés (EE. UU.)") },
                             { k: "gb", t: qsTr("Inglés (Reino Unido)") }, { k: "fr", t: qsTr("Francés") }, { k: "de", t: qsTr("Alemán") },
                             { k: "it", t: qsTr("Italiano") }, { k: "pt", t: qsTr("Portugués") } ]
                    Row2 {
                        id: klR
                        required property var modelData
                        label: modelData.t; value: ""
                        Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; on: kbPage.current === klR.modelData.k }
                        MouseArea { anchors.fill: parent; onClicked: if (Quick.setKeyboardLayout(klR.modelData.k)) kbPage.current = klR.modelData.k }
                    }
                }
            }
            Hint { width: parent.width; text: qsTr("La distribución se aplica al momento y se recuerda al iniciar sesión. Atajos: Súper+F1.") }
            // Dictado
            Section { id: dictS; text: qsTr("Dictado")
                      // Abierta desde el propio dictado: la página baja hasta aquí
                      Timer { interval: 60; running: win.wantDict; onTriggered: { win.wantDict = false; win.revealIn(dictS) } } }
            Group {
                Row2 { label: qsTr("Escribir con la voz"); shown: Dictation.supported
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: Dictation.on; onToggled: (v) => Dictation.on = v } }
                Row2 { label: qsTr("Dictado no está instalado en este equipo"); shown: !Dictation.supported }
                Row2 { label: qsTr("Idioma"); shown: Dictation.supported
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                options: Dictation.langs.map(l => l.name); current: Dictation.langs.findIndex(l => l.id === Dictation.lang); onPicked: (i) => Dictation.lang = Dictation.langs[i].id } }
                Row2 { label: Dictation.progress < 0 ? qsTr("Preparando el idioma…") : qsTr("Descargando el idioma…"); shown: Dictation.loading !== ""
                       Rectangle { id: dBar; anchors.right: dStop.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; width: 150; height: 6; radius: 3; color: Theme.fill
                                   Rectangle { height: 6; radius: 3; color: Theme.accent; width: Math.max(6, parent.width * (Dictation.progress < 0 ? 1 : Dictation.progress)); opacity: Dictation.progress < 0 ? 0.55 : 1
                                               Behavior on width { NumberAnimation { duration: Theme.tBase; easing.type: Easing.OutQuad } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } } } }
                       PushBtn { id: dStop; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cancelar"); enabled: Dictation.progress >= 0; onClicked: Dictation.stopInstall() } }
                Row2 { label: qsTr("Micrófono"); shown: Dictation.supported && Dictation.on
                       PopSel { id: dMic; property var list: []; Component.onCompleted: list = Dictation.microphones(); anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                options: list.map(m => m.name); current: Math.max(0, list.findIndex(m => m.id === Dictation.mic)); onPicked: (i) => Dictation.mic = list[i].id } }
                Row2 { label: qsTr("Empezar al pulsar Control dos veces"); shown: Dictation.supported && Dictation.on
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: Dictation.doubleControl; onToggled: (v) => Dictation.doubleControl = v } }
                Row2 { label: qsTr("Puntuación automática"); shown: Dictation.supported && Dictation.on
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: Dictation.punctuation; onToggled: (v) => Dictation.punctuation = v } }
                // Idiomas descargados que no se usan: ocupan sitio
                Keyed { id: dHave; list: Dictation.langs.filter(l => l.installed && l.id !== Dictation.lang); key: "id" }
                Repeater { model: dHave.model
                    Row2 { required property var r; required property bool out; arrive: !dHave.quiet; shown: !out; label: r.name; value: ""
                           Label { anchors.right: dDel.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Descargado"); color: Theme.textSecondary }
                           PushBtn { id: dDel; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Eliminar"); onClicked: Dictation.remove(r.id) } } }
            }
            Fault { width: parent.width; text: Dictation.problem === "red" ? qsTr("No se ha podido descargar. Comprueba la conexión.") : Dictation.problem === "sitio" ? qsTr("No hay sitio suficiente en el disco.") : Dictation.problem === "archivo" ? qsTr("La descarga ha llegado dañada. Vuelve a intentarlo.") : "" }
            Hint { width: parent.width; text: qsTr("Escribe en cualquier app donde tengas el cursor. Lo que dices no sale de este equipo ni se guarda: solo se descarga el idioma, una vez (unos %1 MB). También se empieza con Súper+F5 o en Edición ▸ Empezar a dictar.").arg((Dictation.langs.find(l => l.id === Dictation.lang) || { mb: 40 }).mb) }
            Section { text: qsTr("Signos que puedes decir"); visible: Dictation.supported }
            Flow {
                width: parent.width; spacing: 6; visible: Dictation.supported
                Repeater {
                    // Un solo ejemplo de cada signo, el más corto, y los de uso diario delante
                    model: { const c = Dictation.commands(), say = {}, order = [".", ",", "?", "¿", "!", "¡", ":", ";", "…", "\n", "\n\n", "(", ")", "«", "»"]
                             for (let i = 0; i + 1 < c.length; i += 2) { const k = c[i + 1] === ".\n" ? "" : c[i + 1]; if (k !== "" && (!say[k] || c[i].length < say[k].length - 4)) say[k] = c[i] }
                             return order.concat(Object.keys(say).filter(k => order.indexOf(k) < 0)).filter(k => say[k]).map(k => ({ say: say[k], mark: k === "\n" ? "↵" : k === "\n\n" ? "¶" : k })) }
                    Rectangle { required property var modelData; width: sm.x + sm.width + 12; height: 28; radius: 14; color: Theme.gg ? Theme.cardBg : Theme.tileFill
                                Label { id: ss; x: 12; anchors.verticalCenter: parent.verticalCenter; text: modelData.say }
                                Label { id: sm; x: ss.x + ss.width + 8; anchors.verticalCenter: parent.verticalCenter; text: modelData.mark; color: Theme.accent; font.weight: Font.DemiBold } }
                }
            }
        } }

        // 14 Fecha y hora
        Page { idx: 14; sourceComponent: Column {
            spacing: 10
            Group {
                Row2 { label: qsTr("Formato de 24 horas"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.clock24; onToggled: (v) => Settings.clock24 = v } }
                Row2 { label: qsTr("Hora y fecha automáticas"); value: qsTr("Activado (systemd-timesyncd)") }
            }
            Hint { width: parent.width; text: qsTr("La barra de menús muestra la fecha y la hora como en macOS («Dom 15 nov 12:19 a.m.»); con 24 horas, «Dom 15 nov 0:19».") }
        } }

        // 9 Notificaciones
        Page { idx: 9; sourceComponent: Column {
            spacing: 10
            Group {
                Row2 { label: qsTr("No molestar"); value: ""
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: Settings.mode === "focus"; onToggled: (v) => Settings.mode = v ? "focus" : "" } }
            }
            Hint { width: parent.width; text: qsTr("Con «No molestar» las notificaciones se guardan en el Centro de notificaciones sin mostrarse. Ábrelo pulsando la fecha y la hora.") }
        } }

        // 1 Sonido
        Page { idx: 1; sourceComponent: Column {
            spacing: 10
            Section { text: qsTr("Efectos de sonido") }
            Group {
                SwRow { label: qsTr("Reproducir efectos de sonido de la interfaz"); on: Settings.sounds; onToggled: (v) => Settings.sounds = v }
            }
            Section { text: qsTr("Salida") }
            Hint { visible: !SystemStatus.audioAvailable; width: parent.width
                   text: qsTr("No se detecta ningún dispositivo de audio (PipeWire).") }
            Group {
                visible: SystemStatus.audioAvailable
                Keyed { id: kOut; list: Quick.audioOutputs; linger: Theme.tSlow }
                Repeater {
                    model: kOut.model
                    Row2 { id: ao; required property string k; required property bool out; readonly property var modelData: kOut.map[k]; shown: !out; arrive: !kOut.quiet; label: ""; value: ""
                           Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: ao.modelData.icon; size: 16; color: Theme.textPrimary }
                           Label { x: 38; width: parent.width - 80; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: ao.modelData.name }
                           Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; on: ao.modelData.active }
                           MouseArea { anchors.fill: parent; onClicked: Quick.setAudioOutput(ao.modelData.id) } }
                }
                Row2 { shown: Quick.audioOutputs.length === 0; label: qsTr("No hay salidas de audio"); value: "" }
            }
            Group {
                visible: SystemStatus.audioAvailable
                Row2 { label: qsTr("Volumen de salida"); value: ""
                       Icon { anchors.right: volS.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; name: "audio-volume-low-symbolic"; size: 16; color: Theme.textSecondary }
                       GSlider { id: volS; anchors.right: parent.right; anchors.rightMargin: 38; anchors.verticalCenter: parent.verticalCenter; width: 220; enabled: !SystemStatus.muted
                                 value: SystemStatus.volume; onMoved: (v) => SystemStatus.setVolume(v) }
                       Icon { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: "audio-volume-high-symbolic"; size: 16; color: Theme.textSecondary } }
                SwRow { label: qsTr("Silenciar"); on: SystemStatus.muted; onToggled: SystemStatus.toggleMute() }
            }
            Desplegable { open: Quick.audioApps.length > 0
            Section { text: qsTr("Volumen de las apps") }
            Group {
                Keyed { id: kApps; list: Quick.audioApps; linger: Theme.tSlow }
                Repeater {
                    model: kApps.model                   // por clave: al arrastrar no se rehace la fila
                    Row2 { id: sa; required property string k; required property bool out; readonly property var a: kApps.map[k]; shown: !out; arrive: !kApps.quiet
                           label: ""; value: ""
                           NotifIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 22; app: sa.a.name; icon: sa.a.icon }
                           Label { x: 40; width: parent.width - 340; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: sa.a.name; textFormat: Text.PlainText }
                           GSlider { anchors.right: parent.right; anchors.rightMargin: 38; anchors.verticalCenter: parent.verticalCenter; width: 220; value: sa.a.muted ? 0 : sa.a.volume; onMoved: (v) => Quick.setAppVolume(sa.a.id, v) }
                           IconFade { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; size: 16; color: Theme.textSecondary
                                  name: sa.a.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                                  MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: Quick.toggleAppMute(sa.a.id) }
                                  KeyFocus { name: (sa.a.muted ? qsTr("Activar el sonido de %1") : qsTr("Silenciar %1")).arg(sa.a.name); onPress: Quick.toggleAppMute(sa.a.id) } } }
                }
            } }
        } }

        // 2 Red
        Page { idx: 2; sourceComponent: Column {
            spacing: 10
            Group {
                Row2 { label: qsTr("Estado"); value: SystemStatus.online ? qsTr("Conectado") : qsTr("Sin conexión") }
                Row2 { label: qsTr("Conexión"); value: SystemStatus.connection !== "" ? SystemStatus.connection : "—" }
                Row2 { label: qsTr("Tipo"); value: SystemStatus.wired ? qsTr("Ethernet") : (SystemStatus.hasWifi ? qsTr("Wi-Fi") : "—") }
                Row2 { shown: SystemStatus.hasWifi; label: qsTr("Intensidad de señal"); value: SystemStatus.signal >= 0 ? SystemStatus.signal + " %" : "—" }
            }
            NetInfo { id: netInfo; active: win.visible && win.page === 2 }
            Keyed { id: kNet; list: netInfo.list; key: "device"; linger: Theme.tSlow }
            Repeater {
                model: kNet.model
                delegate: Desplegable {
                    id: ng
                    required property string k; required property bool out
                    readonly property var modelData: kNet.map[k]
                    open: !out; arrive: !kNet.quiet
                    Keyed { id: kRows; list: netInfo.rows(ng.modelData); key: "k"; linger: Theme.tSlow }
                    Section { text: ng.modelData.wired ? qsTr("Ethernet") : qsTr("Wi-Fi") }
                    Group { Repeater { model: kRows.model
                                       Row2 { id: nrow; required property string k; required property bool out; readonly property var modelData: kRows.map[k]; shown: !out; arrive: !kRows.quiet; label: modelData.k; value: nc.running ? qsTr("Copiado") : modelData.v
                                              Timer { id: nc; interval: 1200 }
                                              MouseArea { anchors.fill: parent; onClicked: { Quick.copyText(nrow.modelData.v); nc.restart() } } } } }
                }
            }
            Group { visible: SystemStatus.hasWifi; SwRow { label: qsTr("Wi-Fi"); on: SystemStatus.wifiEnabled; onToggled: (v) => SystemStatus.setWifi(v) } }
            Item { width: 1; height: 8 }
            Group {
                LinkRow { m: win.pages.find((x) => x.idx === 25); note: { const a = Vpn.list.find((v) => v.active); return a ? a.name : Vpn.list.length ? qsTr("Sin conexión") : "" } }
                LinkRow { visible: Firewall.available; m: win.subs.find((x) => x.idx === 26); note: Firewall.on ? qsTr("Activado") : qsTr("Desactivado") }
            }
        } }

        // 25 VPN: WireGuard y OpenVPN con el archivo del proveedor
        Page { idx: 25; sourceComponent: Column {
            id: vpnP
            spacing: 10
            Component.onCompleted: Vpn.refresh()
            property var ask: null                    // {uuid, name}: pide usuario y contraseña
            property string gone: ""                  // VPN que se pide confirmar para borrar
            property var asked: null                  // la última por la que se preguntó: su nombre sigue mientras se pliega
            property string goneName: ""
            onAskChanged: if (ask) asked = ask
            onGoneChanged: if (gone !== "") goneName = (Vpn.list.find((v) => v.uuid === gone) || {}).name || ""
            Keyed { id: kVpn; list: Vpn.list; key: "uuid"; linger: Theme.tSlow }
            Connections { target: Vpn; function onNeedCredentials(uuid, name, user) { vpnP.ask = { uuid: uuid, name: name }; vUser.text = user; vPass.text = ""; (user === "" ? vUser : vPass).input.forceActiveFocus() } }
            HeaderCard { m: win.pages.find((x) => x.idx === 25); text: qsTr("Conéctate a la red del trabajo o navega con un proveedor de VPN. Solo hace falta el archivo que te den: .conf (WireGuard) u .ovpn (OpenVPN).") }
            Desplegable { open: Vpn.list.length > 0
            Group {
                Repeater {
                    model: kVpn.model
                    Row2 {
                        id: vr
                        required property string k; required property bool out
                        readonly property var modelData: kVpn.map[k]
                        shown: !out; arrive: !kVpn.quiet; rowH: 52; label: ""
                        Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 4.5; color: vr.modelData.active ? Theme.green : Theme.fillPressed; Behavior on color { ColorAnimation { duration: Theme.cBase } } }
                        Column { x: 32; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 210
                                 Label { text: vr.modelData.name; width: parent.width; elide: Text.ElideRight }
                                 Text { text: vr.modelData.kind + " · " + (vr.modelData.busy ? qsTr("Conectando…") : vr.modelData.active ? qsTr("Conectado") : qsTr("Sin conexión")); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11 } }
                        Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                              Spinner { size: 16; visible: vr.modelData.busy === true; anchors.verticalCenter: parent.verticalCenter }
                              SmallBtn { id: vMore; text: "⋯"; anchors.verticalCenter: parent.verticalCenter
                                         onClicked: popMenu.show(vMore, [vr.modelData.auto ? qsTr("No conectar al iniciar sesión") : qsTr("Conectar al iniciar sesión")].concat(vr.modelData.kind === "OpenVPN" ? [qsTr("Usuario y contraseña…")] : [], [qsTr("Eliminar…")]), -1, (i) => {
                                             const last = vr.modelData.kind === "OpenVPN" ? 2 : 1
                                             if (i === 0) Vpn.setAuto(vr.modelData.uuid, !vr.modelData.auto)
                                             else if (i === last) vpnP.gone = vr.modelData.uuid
                                             else { vpnP.ask = vr.modelData; vUser.text = ""; vPass.text = ""; vUser.input.forceActiveFocus() } }) }
                              Switch { anchors.verticalCenter: parent.verticalCenter; readonly property string label: vr.modelData.name; on: vr.modelData.active; onToggled: (v) => Vpn.toggle(vr.modelData.uuid, v) } }
                    }
                }
            } }
            // Borrar pide confirmación en la misma página
            Desplegable { open: vpnP.gone !== ""
            Group { Row2 { rowH: 44; label: qsTr("¿Eliminar «%1»?").arg(vpnP.goneName)
                           Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                 SmallBtn { text: qsTr("Cancelar"); onClicked: vpnP.gone = "" }
                                 SmallBtn { text: qsTr("Eliminar"); onClicked: { Vpn.remove(vpnP.gone); vpnP.gone = "" } } } } } }
            Desplegable { open: vpnP.ask !== null
            Section { text: qsTr("Entrar en «%1»").arg(vpnP.asked ? vpnP.asked.name : "") }
            Rectangle {
                width: parent.width; height: vAsk.height + 24; radius: 12; color: Theme.cardBg
                Column { id: vAsk; x: 12; y: 12; width: parent.width - 24; spacing: 8
                         SheetField { id: vUser; labelW: 110; label: qsTr("Usuario"); onAccepted: vPass.input.forceActiveFocus(); onRejected: vpnP.ask = null }
                         SheetField { id: vPass; labelW: 110; label: qsTr("Contraseña"); input.echoMode: TextInput.Password; onAccepted: vGo.clicked(); onRejected: vpnP.ask = null }
                         Row { anchors.right: parent.right; spacing: 8
                               SmallBtn { text: qsTr("Cancelar"); onClicked: vpnP.ask = null }
                               SmallBtn { id: vGo; text: qsTr("Conectar"); onClicked: if (vUser.text !== "" && vpnP.ask) { Vpn.setCredentials(vpnP.ask.uuid, vUser.text, vPass.text); vPass.text = ""; vpnP.ask = null } } } }
            } }
            Fault { text: Vpn.error }
            Row { anchors.right: parent.right; spacing: 8; SmallBtn { text: qsTr("Añadir con un archivo…"); onClicked: Vpn.chooseFile(qsTr("Archivo de la VPN")) } }
            Hint { width: parent.width; text: qsTr("Mientras está conectada, aparece un símbolo en la barra de menús. Las contraseñas se guardan en el equipo y solo las lee el sistema.") }
        } }

        // 26 Cortafuegos
        Page { idx: 26; sourceComponent: Column {
            id: fwP
            spacing: 10
            HeaderCard { m: win.subs.find((x) => x.idx === 26); text: qsTr("Decide qué puede entrar en este equipo desde la red. Lo que tú abres (webs, descargas, juegos) funciona siempre.") }
            Group { SwRow { enabled: !Firewall.busy && !Firewall.custom; label: qsTr("Cortafuegos"); on: Firewall.on; onToggled: (v) => Firewall.set("on", v) } }
            Hint { visible: Firewall.custom; width: parent.width; text: qsTr("Este equipo tiene reglas propias en /etc/nftables.conf: BC OS no las cambia.") }
            Desplegable { open: Firewall.on && !Firewall.custom
            Group {
                SwRow { enabled: !Firewall.busy; label: qsTr("Bloquear todas las conexiones entrantes"); on: Firewall.blockAll; onToggled: (v) => Firewall.set("blockAll", v) }
                SwRow { enabled: !Firewall.busy; label: qsTr("Modo oculto (no responde a quien busque equipos en la red)"); on: Firewall.stealth; onToggled: (v) => Firewall.set("stealth", v) }
            } }
            Desplegable { open: Firewall.on && !Firewall.custom && !Firewall.blockAll
            Section { text: qsTr("Permitir conexiones a") }
            Group {
                Repeater {
                    model: [["envio", qsTr("Envío cercano"), qsTr("solo desde tu red")], ["ssh", qsTr("Inicio de sesión remoto (SSH)"), ""], ["red", qsTr("Impresoras y equipos de la red local"), ""]]
                    SwRow { required property var modelData; enabled: !Firewall.busy; label: modelData[1] + (modelData[2] ? " (" + modelData[2] + ")" : ""); on: Firewall.services.indexOf(modelData[0]) >= 0; onToggled: (v) => Firewall.setService(modelData[0], v) }
                }
            }
            Section { text: qsTr("Puertos permitidos") }
            Group {
                Keyed { id: kPort; list: Firewall.ports; key: ""; linger: Theme.tSlow }
                Repeater {
                    model: kPort.model
                    Row2 { id: pr; required property string k; required property bool out; readonly property string modelData: k; shown: !out; arrive: !kPort.quiet; label: modelData.split("/")[0] + "  ·  " + modelData.split("/")[1].toUpperCase()
                           SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Quitar"); onClicked: Firewall.removePort(pr.modelData) } }
                }
                Row2 { rowH: 46; label: qsTr("Añadir puerto")
                       Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                             SheetField { id: pField; width: 120; hint: "8080"; onAccepted: pAdd.clicked() }
                             PopSel { id: pKind; anchors.verticalCenter: parent.verticalCenter; options: ["TCP", "UDP"]; current: 0; onPicked: (i) => current = i }
                             SmallBtn { id: pAdd; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir"); onClicked: if (Firewall.addPort(pField.text, pKind.current ? "udp" : "tcp")) pField.text = "" } } }
            } }
            Hint { width: parent.width; text: qsTr("Los cambios piden la contraseña de administrador. Un rango se escribe con guion: 5000-5010.") }
        } }

        // 27 Impresoras
        Page { idx: 27; sourceComponent: Column {
            id: prP
            spacing: 10
            Binding { target: Printers; property: "watching"; value: win.visible && win.page === 27 }
            property string open: ""                  // la que enseña sus detalles
            property string gone: ""
            property bool adding: false
            Component.onCompleted: { Printers.refresh(); if (AppConfig.demo === "impresora-nueva") { adding = true; Printers.scan() } }
            onVisibleChanged: if (!visible) adding = false
            Connections { target: Printers; function onAdded(name) { prP.adding = false; prP.open = name } }
            Hint { visible: !Printers.available; width: parent.width; text: qsTr("El servicio de impresión no está en marcha. Actualiza el sistema con «sudo bc-actualizar» y reinicia.") }
            Section { visible: Printers.available; text: qsTr("Impresoras") }
            Desplegable { open: Printers.available && !Printers.list.length
            Rectangle {
                width: parent.width; height: 132; radius: 12; color: Theme.cardBg
                Icon { anchors.horizontalCenter: parent.horizontalCenter; y: 26; name: "printer-symbolic"; size: 40; color: Theme.textSecondary }
                Label { anchors.horizontalCenter: parent.horizontalCenter; y: 82; text: qsTr("No hay impresoras"); font.weight: Font.DemiBold }
                Hint { anchors.horizontalCenter: parent.horizontalCenter; y: 102; text: qsTr("Las de tu red y las USB se añaden con un clic.") }
            } }
            Keyed { id: kPr; list: Printers.list; key: "name"; linger: Theme.tSlow }
            Repeater {
                model: kPr.model
                Desplegable { id: pd; required property string k; required property bool out; open: !out; arrive: !kPr.quiet
                Group {
                    id: pg
                    readonly property var modelData: kPr.map[pd.k]
                    readonly property var m: modelData
                    readonly property bool wide: prP.open === m.name
                    Row2 {
                        rowH: 58; label: ""
                        Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "printer-symbolic"; size: 28; color: Theme.textPrimary }
                        Column { x: 56; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 200; spacing: 2
                                 Label { text: pg.m.title; width: parent.width; elide: Text.ElideRight; font.weight: Font.Medium }
                                 Text { width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11; color: pg.m.state === "parada" ? Theme.orange : Theme.textSecondary
                                        text: [pg.m.note, pg.m.jobs > 0 ? qsTr("%n documento(s) en cola", "", pg.m.jobs) : "", pg.m.location].filter((x) => x !== "").join(" · ") } }
                        Label { anchors.right: prC.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; visible: pg.m.isDefault; text: qsTr("Predeterminada"); color: Theme.textSecondary; font.pixelSize: 12 }
                        Icon { id: prC; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 15; color: Theme.textSecondary; rotation: pg.wide ? 90 : 0
                               Behavior on rotation { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } } }
                        MouseArea { anchors.fill: parent; onClicked: prP.open = pg.wide ? "" : pg.m.name }
                        KeyFocus { name: pg.m.title; onPress: prP.open = pg.wide ? "" : pg.m.name }
                    }
                    Row2 { shown: pg.wide && pg.m.model !== "" && pg.m.model !== pg.m.title; label: qsTr("Modelo"); value: pg.m.model }
                    // Tinta o tóner: una barra por color
                    Row2 { shown: pg.wide && pg.m.inks.length > 0; rowH: 64; label: qsTr("Nivel de tinta")
                           Row { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                                 Repeater { model: pg.m.inks
                                            Item { id: ink; required property var modelData; width: 14; height: 48
                                                   Rectangle { width: 14; height: 34; radius: 5; color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), Qt.rgba(0, 0, 0, 0.08)); border.width: 1; border.color: Theme.hairline
                                                       Rectangle { x: 2; width: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; height: Math.max(3, 30 * ink.modelData.level / 100); radius: 3; color: ink.modelData.color
                                                                   border.width: ink.modelData.color.toUpperCase() === "#000000" ? 1 : 0; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.35), "black") } }
                                                   Text { anchors.horizontalCenter: parent.horizontalCenter; y: 37; text: ink.modelData.level; color: ink.modelData.level <= 10 ? Theme.red : Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 9 }
                                                   Tip { text: ink.modelData.name } } } } }
                    Keyed { id: kJob; list: pg.wide ? Printers.jobs.filter((j) => j.printer === pg.m.name) : []; linger: Theme.tSlow }
                    Repeater { model: kJob.model
                               Row2 { id: jr; required property string k; required property bool out; readonly property var modelData: kJob.map[k]; shown: !out; arrive: !kJob.quiet; label: modelData.title || qsTr("Documento")
                                      Label { anchors.right: jx.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: jr.modelData.state; color: Theme.textSecondary }
                                      SmallBtn { id: jx; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cancelar"); onClicked: Printers.cancelJob(jr.modelData.id) } } }
                    Row2 { shown: pg.wide; rowH: 46; label: prP.gone === pg.m.name ? qsTr("¿Eliminar esta impresora?") : ""
                           Row { visible: opacity > 0; opacity: prP.gone !== pg.m.name ? 1 : 0; enabled: opacity === 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                 SmallBtn { visible: !pg.m.isDefault; text: qsTr("Usar como predeterminada"); onClicked: Printers.setDefault(pg.m.name) }
                                 SmallBtn { text: qsTr("Página de prueba"); onClicked: Printers.testPage(pg.m.name) }
                                 SmallBtn { text: pg.m.state === "parada" ? qsTr("Reanudar") : qsTr("Pausar"); onClicked: Printers.setPaused(pg.m.name, pg.m.state !== "parada") }
                                 SmallBtn { text: qsTr("Eliminar…"); onClicked: prP.gone = pg.m.name } }
                           Row { visible: opacity > 0; opacity: prP.gone === pg.m.name ? 1 : 0; enabled: opacity === 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                 SmallBtn { text: qsTr("Cancelar"); onClicked: prP.gone = "" }
                                 SmallBtn { text: qsTr("Eliminar"); onClicked: { Printers.remove(pg.m.name); prP.gone = "" } } } }
                } }
            }
            Desplegable { open: Printers.available && !prP.adding
            Row { anchors.right: parent.right; SmallBtn { text: qsTr("Añadir impresora…"); onClicked: { prP.adding = true; Printers.scan() } } } }
            // Añadir: las que se encuentran en la red y por USB, o la dirección a mano
            Desplegable { open: prP.adding
            Section { text: qsTr("Impresoras cercanas") }
            Group {
                Keyed { id: kNew; list: Printers.found; key: "title"; linger: Theme.tSlow }
                Repeater {
                    model: kNew.model
                    Row2 { id: fr; required property string k; required property bool out; readonly property var modelData: kNew.map[k]; shown: !out; arrive: !kNew.quiet; rowH: 48; label: ""
                           Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: fr.modelData.usb ? "drive-removable-media-usb-symbolic" : "printer-symbolic"; size: 20; color: Theme.textPrimary }
                           Column { x: 44; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 150
                                    Label { width: parent.width; elide: Text.ElideRight; text: fr.modelData.title }
                                    Text { width: parent.width; elide: Text.ElideRight; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; text: [fr.modelData.usb ? qsTr("USB") : qsTr("Red"), fr.modelData.location || ""].filter((x) => x !== "").join(" · ") } }
                           Spinner { anchors.right: parent.right; anchors.rightMargin: 22; anchors.verticalCenter: parent.verticalCenter; size: 16; visible: Printers.adding === fr.modelData.title }
                           SmallBtn { visible: Printers.adding !== fr.modelData.title; opacity: Printers.adding === "" ? 1 : 0.4; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir"); onClicked: Printers.add(fr.modelData) } }
                }
                Row2 { shown: Printers.scanning; label: qsTr("Buscando impresoras…"); Spinner { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; size: 16 } }
                Row2 { shown: !Printers.scanning && !Printers.found.length; label: qsTr("No se ha encontrado ninguna"); SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar otra vez"); onClicked: Printers.scan() } }
                Row2 { rowH: 46; label: qsTr("Dirección IP o nombre")
                       Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                             SheetField { id: ipF; width: 190; hint: "192.168.1.50"; onAccepted: Printers.addAddress(text) }
                             SmallBtn { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir"); onClicked: Printers.addAddress(ipF.text) } } }
            } }
            Fault { text: Printers.error }
            Hint { visible: Printers.available; width: parent.width; text: qsTr("Con Ctrl+P se imprime desde Archivos, Vista previa y Notas. Casi todas las impresoras de los últimos diez años funcionan sin instalar nada.") }
        } }

        // 28 Copias de seguridad en un disco externo
        Page { idx: 28; sourceComponent: Column {
            id: bkP
            spacing: 10
            property bool adding: false
            property var wipe: null                    // disco que se va a borrar, esperando el sí
            property var doomed: null                  // el último: la tarjeta se pliega aún con su nombre
            onWipeChanged: { if (wipe) { doomed = wipe; opening = null; enc.on = true } ek1.text = ""; ek2.text = ""; if (wipe) ek1.input.forceActiveFocus() }
            // Disco cifrado que se quiere abrir para usarlo sin borrarlo
            property var opening: null
            property string opened: ""
            property bool badKey: false
            property bool trying: false
            onOpeningChanged: { if (opening) { opened = opening.name; wipe = null } okey.text = ""; badKey = false; trying = false; if (opening) okey.input.forceActiveFocus() }
            function openDisk() { if (!opening || okey.text === "" || trying) return; badKey = false; trying = true; Volumes.unlock(opening.id, okey.text, true) }
            Connections { target: Volumes; enabled: bkP.opening !== null
                          function onPasswordNeeded(id, name, wrong) { if (wrong && id === bkP.opening.id) { bkP.trying = false; bkP.badKey = true; okey.input.selectAll(); okey.input.forceActiveFocus() } }
                          function onUnlocked(id) { bkP.opening = null }
                          function onGone(id) { bkP.opening = null } }
            // Contraseña nueva: ocho letras o más y dos veces igual
            readonly property bool keyOk: !enc.on || (ek1.text.length >= 8 && ek1.text === ek2.text)
            function wipeNow() { if (!wipe || !keyOk) return; const id = wipe.id, key = enc.on ? ek1.text : ""; Backup.erase(id, key); wipe = null }
            property bool leaving: false
            readonly property var every: ["hora", "dia", "semana", "manual"]
            Binding { target: Backup; property: "watching"; value: win.visible && win.page === 28 && (bkP.adding || !Backup.configured || Backup.preparing !== "") }
            Component.onCompleted: if (AppConfig.demo === "copias-borrar") demoW.start()
            Timer { id: demoW; interval: 900; onTriggered: { const d = Backup.disks.find((x) => !x.ready); if (d) bkP.wipe = d } }
            Connections { target: Backup; function onChanged() { if (Backup.configured) { bkP.adding = false; bkP.wipe = null } }
                          // Si se desconecta el disco del que se estaba hablando, su tarjeta se pliega
                          function onDisksChanged() { const here = d => d === null || Backup.disks.some(x => x.id === d.id); if (!here(bkP.wipe)) bkP.wipe = null; if (!here(bkP.opening)) bkP.opening = null } }

            Desplegable { open: !Backup.configured
              HeaderCard { m: win.subs.find((x) => x.idx === 28)
                         text: qsTr("Guarda una copia automática de tus archivos y ajustes en un disco externo. Si borras o cambias algo sin querer, podrás volver a como estaba.") } }
            // El disco elegido: cuánto ocupa, última copia y, copiando, cómo va
            Desplegable { open: Backup.configured
            Rectangle {
                id: bkD; width: parent.width; height: Math.max(84, bkC.height + 28); radius: 12; color: Theme.cardBg; clip: bkH.running
                property bool live: false; Component.onCompleted: Qt.callLater(() => { live = true })
                Behavior on height { enabled: bkD.live && bkD.visible; NumberAnimation { id: bkH; duration: Theme.tSlow; easing: Theme.springSmooth } }
                Image { x: 16; y: 16; width: 52; height: 52; sourceSize: Qt.size(104, 104); source: "qrc:/BCShell/apps/bc-backup.svg"; opacity: Backup.present ? 1 : 0.55; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                Column {
                    id: bkC; x: 82; y: 16 + Math.max(0, Math.round((52 - height) / 2)); width: parent.width - 98; spacing: 4
                    Label { width: parent.width - 150; elide: Text.ElideRight; text: Backup.diskName; font.pixelSize: 15; font.weight: Font.Bold }
                    Text { width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 12; text: Backup.summary
                           color: Backup.state.estado === "error" && !Backup.running ? Theme.orange : Theme.textSecondary }
                    Item { visible: Backup.running; width: parent.width; height: 14
                           Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.tone(Qt.rgba(1, 1, 1, 0.13), Qt.rgba(0, 0, 0, 0.09))
                                       Rectangle { height: 6; radius: 3; color: Theme.accent; width: Math.max(6, parent.width * (Backup.state.pct || 0) / 100); Behavior on width { NumberAnimation { duration: Theme.tSlow; easing.type: Easing.OutCubic } } } } }
                    Text { visible: !Backup.running && Backup.present && Backup.state.total > 0; width: parent.width; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary
                           text: qsTr("%1 disponibles de %2").arg(Monitor.formatBytes(Backup.state.libre || 0)).arg(Monitor.formatBytes(Backup.state.total || 0)) }
                    Text { visible: !Backup.present && Backup.lastText !== "" && Backup.state.estado !== "error"; width: parent.width; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary; text: qsTr("El disco no está conectado.") }
                    Text { visible: !Backup.running && Backup.oldestText !== ""; width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary
                           text: qsTr("%n copia(s)", "", Backup.state.n || 0) + " · " + qsTr("la más antigua: %1").arg(Backup.oldestText) }
                }
                SmallBtn { visible: Backup.present || Backup.running; anchors.right: parent.right; anchors.rightMargin: 14; y: 16; text: Backup.running ? qsTr("Parar") : qsTr("Hacer copia ahora"); onClicked: Backup.running ? Backup.stop() : Backup.start() }
            }
            Group {
                Row2 { label: qsTr("Hacer copia"); value: ""
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                options: [qsTr("Cada hora"), qsTr("Cada día"), qsTr("Cada semana"), qsTr("A mano")]; current: Math.max(0, bkP.every.indexOf(Backup.every)); onPicked: (i) => Backup.every = bkP.every[i] } }
                SwRow { visible: SystemStatus.hasBattery; label: qsTr("Copiar también con batería"); on: Backup.onBattery; onToggled: (v) => Backup.onBattery = v }
            }
            Group {
                    Row2 { rowH: 46; label: qsTr("Recuperar archivos de una copia")
                           SmallBtn { enabled: Backup.present; opacity: enabled ? 1 : 0.4; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Explorar copias…"); onClicked: Launcher.run("bc-shell", ["--app", "backup"]) } } }

            // Lo que no se copia
            Section { text: qsTr("No copiar") }
            Group {
                Keyed { id: kEx; list: Backup.excluded; key: ""; linger: Theme.tSlow }
                Repeater {
                    model: kEx.model
                    Row2 { id: exR; required property string k; required property bool out; readonly property string modelData: k; shown: !out; arrive: !kEx.quiet; label: ""
                           Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "folder-symbolic"; size: 16; color: Theme.textSecondary }
                           Label { x: 38; width: parent.width - 130; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: exR.modelData.replace(Files.placePath("home") + "/", "") }
                           SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Quitar"); onClicked: Backup.exclude(exR.modelData, false) } }
                }
                Row2 { rowH: 44; label: Backup.excluded.length ? "" : qsTr("Se copia toda la carpeta personal")
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir carpeta…"); onClicked: Backup.chooseExcluded(qsTr("Carpetas que no se copian")) } }
            }
            Hint { width: parent.width; text: qsTr("La papelera y los archivos temporales de las apps nunca se copian. Se guardan todas las copias del último día, una al día del último mes y una por semana de lo anterior, hasta que se llene el disco.") }
            }

            // Elegir disco
            Desplegable { open: !Backup.configured || bkP.adding
            Section { text: qsTr("Elige un disco") }
            Group {
                Keyed { id: kDk; list: Backup.disks; key: "id"; linger: Theme.tSlow }
                Repeater {
                    model: kDk.model
                    Row2 { id: dk; required property string k; required property bool out; readonly property var modelData: kDk.map[k]; shown: !out; arrive: !kDk.quiet; rowH: 54; label: ""
                           Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: dk.modelData.locked === true ? Icons.lock : "drive-removable-media-usb-symbolic"; size: 24; color: Theme.textPrimary }
                           Column { x: 50; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 210; spacing: 1
                                    Label { width: parent.width; elide: Text.ElideRight; text: dk.modelData.name; font.weight: Font.Medium }
                                    Text { width: parent.width; elide: Text.ElideRight; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 11; text: dk.modelData.note } }
                           Spinner { opacity: Backup.preparing === dk.modelData.id ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter; size: 16 }
                           Row { enabled: Backup.preparing === ""; opacity: enabled ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                 SmallBtn { visible: dk.modelData.locked === true; text: qsTr("Abrir…"); onClicked: bkP.opening = dk.modelData }
                                 SmallBtn { text: dk.modelData.ready ? qsTr("Usar") : qsTr("Borrar y usar…"); onClicked: dk.modelData.ready ? Backup.use(dk.modelData.id) : bkP.wipe = dk.modelData } } }
                }
                Row2 { shown: !Backup.disks.length; rowH: 54; label: ""
                       Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "drive-removable-media-usb-symbolic"; size: 24; color: Theme.textSecondary }
                       Label { x: 50; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Conecta un disco externo o un USB"); color: Theme.textSecondary } }
            }
            }
            Desplegable { id: opCard; open: bkP.opening !== null; onMovingChanged: if (open && !moving) win.uncover(opCard)
            Rectangle {
                width: parent.width; height: opC.height + 28; radius: 12; color: Theme.cardBg; border.width: 1; border.color: Theme.hairline
                Column {
                    id: opC; x: 16; y: 14; width: parent.width - 32; spacing: 10
                    Label { width: parent.width; wrapMode: Text.WordWrap; font.weight: Font.Bold; text: qsTr("«%1» está cifrado").arg(bkP.opened) }
                    SheetField { id: okey; labelW: 110; label: qsTr("Contraseña"); caps: true; input.readOnly: bkP.trying; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onEdited: bkP.badKey = false; onAccepted: bkP.openDisk(); onRejected: bkP.opening = null }
                    Item { width: parent.width; height: 24
                           Text { anchors.verticalCenter: parent.verticalCenter; x: 110; opacity: bkP.badKey ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                  text: qsTr("No es esa. Prueba otra vez."); color: Theme.red; font.family: Theme.fontFamily; font.pixelSize: 12 }
                           Row { anchors.right: parent.right; spacing: 8
                                 Spinner { anchors.verticalCenter: parent.verticalCenter; size: 14; opacity: bkP.trying ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                                 SmallBtn { text: qsTr("Cancelar"); onClicked: bkP.opening = null }
                                 SmallBtn { text: qsTr("Abrir"); enabled: okey.text !== "" && !bkP.trying; opacity: enabled ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } onClicked: bkP.openDisk() } } }
                }
            }
            }
            // Borrar un disco: con su nombre y su tamaño, y en rojo
            Desplegable { id: wpCard; open: bkP.wipe !== null && Backup.preparing === ""; onMovingChanged: if (open && !moving) win.uncover(wpCard)
            Rectangle {
                width: parent.width; height: wpC.height + 28; radius: 12; color: Theme.cardBg; border.width: 1; border.color: Theme.red
                Column {
                    id: wpC; x: 16; y: 14; width: parent.width - 32; spacing: 8
                    Label { width: parent.width; wrapMode: Text.WordWrap; font.weight: Font.Bold; text: bkP.doomed ? qsTr("¿Borrar todo lo que hay en «%1»?").arg(bkP.doomed.name) : "" }
                    Text { width: parent.width; wrapMode: Text.WordWrap; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12
                           text: bkP.doomed ? qsTr("Se perderán los archivos de este disco (%1) y no se podrán recuperar. Quedará preparado solo para las copias.").arg(bkP.doomed.sizeText) : "" }
                    Item { width: parent.width; height: 28
                           Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cifrar las copias") }
                           Switch { id: enc; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; on: true; onToggled: (v) => on = v; Accessible.name: qsTr("Cifrar las copias") } }
                    Desplegable { open: enc.on
                        Column { width: parent.width; spacing: 8
                            SheetField { id: ek1; labelW: 110; label: qsTr("Contraseña"); hint: qsTr("Ocho letras o más"); caps: true; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onAccepted: ek2.input.forceActiveFocus(); onRejected: bkP.wipe = null }
                            SheetField { id: ek2; labelW: 110; label: qsTr("Repítela"); caps: true; input.echoMode: TextInput.Password; input.passwordCharacter: "•"; onAccepted: bkP.wipeNow(); onRejected: bkP.wipe = null }
                            // Mientras no valga, dice por qué; en la misma línea
                            Item { id: ekN; width: parent.width; height: ekT.height; readonly property bool off: ek2.text !== "" && !ek1.text.startsWith(ek2.text)
                                Text { width: parent.width; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.red; text: qsTr("Las dos contraseñas no son iguales.")
                                       opacity: ekN.off ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                                Text { id: ekT; width: parent.width; wrapMode: Text.WordWrap; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.textSecondary
                                       opacity: ekN.off ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                       text: qsTr("Sin ella nadie podrá abrir las copias, tampoco tú: guárdala bien. En este equipo se queda en el llavero y no hay que volver a escribirla.") } }
                        } }
                    Row { anchors.right: parent.right; spacing: 8
                          SmallBtn { text: qsTr("Cancelar"); onClicked: bkP.wipe = null }
                          Rectangle { opacity: bkP.keyOk ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } width: wpT.implicitWidth + 22; height: 24; radius: 6; color: wpM.pressed ? Qt.darker(Theme.red, 1.2) : Theme.red; Behavior on color { ColorAnimation { duration: Theme.cPress } }
                                      Text { id: wpT; anchors.centerIn: parent; text: qsTr("Borrar el disco"); color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium }
                                      MouseArea { id: wpM; anchors.fill: parent; enabled: bkP.keyOk; onClicked: bkP.wipeNow() }
                                      KeyFocus { name: wpT.text; enabled: bkP.keyOk; onPress: bkP.wipeNow() } } }
                }
            }
            }
            Fault { text: Backup.error }
            Desplegable { open: Backup.preparing !== ""; Hint { width: parent.width; text: qsTr("Preparando el disco. No lo desconectes.") } }
            Desplegable { open: !Backup.configured && Backup.preparing === ""; Hint { width: parent.width; text: qsTr("Mejor un disco solo para esto y, como mínimo, el doble de grande que lo que quieres guardar.") } }

            Desplegable { open: Backup.configured
            Group {
                    Row2 { rowH: 46; label: bkP.leaving ? qsTr("¿Dejar de usar «%1»? Las copias no se borran.").arg(Backup.diskName) : ""
                           Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                 SmallBtn { visible: bkP.leaving; text: qsTr("Cancelar"); onClicked: bkP.leaving = false }
                                 SmallBtn { visible: bkP.leaving; text: qsTr("Dejar de usarlo"); onClicked: { bkP.leaving = false; Backup.forget() } }
                                 SmallBtn { visible: !bkP.leaving; text: bkP.adding ? qsTr("Cancelar") : qsTr("Cambiar de disco…"); onClicked: bkP.adding = !bkP.adding }
                                 SmallBtn { visible: !bkP.leaving && !bkP.adding; text: qsTr("Dejar de usar este disco…"); onClicked: bkP.leaving = true } } } } }
        } }

        // 29 Cuentas de internet: calendarios y recordatorios de iCloud, Google, Nextcloud… (AccountSheet: entrar y elegir)
        Page { idx: 29; sourceComponent: Column {
            id: acP
            spacing: 10
            function services(a) { const o = []; if (a.calendars) o.push(qsTr("Calendarios")); if (a.reminders) o.push(qsTr("Recordatorios")); if (a.contacts) o.push(qsTr("Contactos")); if (a.mail) o.push(qsTr("Correo")); return o.length ? o.join(", ") : qsTr("Inactiva") }
            function ago(iso) { const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000); return m < 1 ? qsTr("ahora mismo") : m < 60 ? qsTr("hace %1 min").arg(m) : m < 1440 ? qsTr("hace %1 h").arg(Math.floor(m / 60)) : new Date(iso).toLocaleDateString(Qt.locale(AppConfig.language), Locale.ShortFormat) }
            Component.onCompleted: { Accounts.refresh(); if (AppConfig.demo.indexOf("cuenta-") === 0) demoA.start() }
            Timer { id: demoA; interval: 300; onTriggered: if (AppConfig.demo === "cuenta-uso") { if (Accounts.list.length) accSheet.show(Accounts.list[0].id) } else { accSheet.create(); if (AppConfig.demo === "cuenta-datos") accSheet.choose("icloud") } }
            HeaderCard { m: win.pages.find((x) => x.idx === 29); text: qsTr("Tus calendarios, recordatorios, contactos y correo de iCloud, Google, Nextcloud y otros servicios, siempre al día en sus apps. Las contraseñas se guardan cifradas en el llavero.") }
            Group {
                visible: Accounts.list.length > 0
                Repeater {
                    model: Accounts.list
                    Row2 {
                        id: ar
                        required property var modelData
                        readonly property var m: modelData
                        height: 58; label: ""
                        AccountTile { x: 13; anchors.verticalCenter: parent.verticalCenter; type: ar.m.type }
                        Column { x: 58; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 96; spacing: 2
                                 Label { text: ar.m.name + (ar.m.user ? "  ·  " + ar.m.user : ""); width: parent.width; elide: Text.ElideRight; font.weight: Font.Medium }
                                 Text { width: parent.width; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11; color: ar.m.error ? Theme.orange : Theme.textSecondary
                                        text: ar.m.error ? Accounts.errorText(ar.m.error) : acP.services(ar.m) + (ar.m.last ? "  ·  " + acP.ago(ar.m.last) : "") } }
                        Icon { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: "pan-end-symbolic"; size: 15; color: Theme.textSecondary }
                        MouseArea { anchors.fill: parent; onClicked: accSheet.show(ar.m.id) }
                        KeyFocus { name: ar.m.name; onPress: accSheet.show(ar.m.id) }
                    }
                }
            }
            Item { width: parent.width; height: 26
                   Spinner { anchors.right: acS.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; size: 16; opacity: Accounts.syncing ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } } }
                   SmallBtn { id: acS; visible: Accounts.list.length > 0; anchors.right: acA.left; anchors.rightMargin: 8; text: qsTr("Sincronizar ahora"); onClicked: Accounts.sync() }
                   SmallBtn { id: acA; anchors.right: parent.right; text: qsTr("Añadir cuenta…"); onClicked: accSheet.create() } }
            Hint { width: parent.width; text: qsTr("Se sincroniza al cambiar algo, al abrir las apps y cada quince minutos. Sin internet se sigue trabajando igual: los cambios suben cuando vuelve la conexión.") }
        } }

        // 30 Tiempo de uso: resumen de la semana, límites y código
        Page { idx: 30; sourceComponent: Column {
            id: usP
            spacing: 10
            property bool sure: false
            readonly property var rep: { Usage.rev; return Usage.report("uso", new Date(), true) }
            Component.onCompleted: if (AppConfig.demo === "uso-codigo") Qt.callLater(() => win.useSheet.newCode())
            HeaderCard { m: win.pages.find((x) => x.idx === 30); text: qsTr("Mira cuánto usas cada app y ponte límites. Todo se queda en este equipo: nada sale a internet.") }
            Desplegable { open: !Usage.on
                Item { width: parent.width; height: 44; PushBtn { anchors.centerIn: parent; primary: true; text: qsTr("Activar Tiempo de uso"); onClicked: Usage.on = true } } }
            Desplegable { open: Usage.on
                Group {
                    Item {
                        width: parent.width; height: 214
                        Label { x: 14; y: 12; text: qsTr("Media diaria"); color: Theme.textSecondary; font.pixelSize: 12 }
                        Row { x: 14; y: 28; spacing: 12
                              Text { id: usV; text: Usage.span(usP.rep.average); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.DemiBold }
                              UseTrend { anchors.verticalCenter: parent.verticalCenter; rep: usP.rep; room: usP.width - 28 - usV.width - 12 } }
                        UsageChart { x: 14; y: 74; width: parent.width - 24; height: 128; rep: usP.rep; small: true }
                        MouseArea { anchors.fill: parent; onClicked: win.page = 31 }
                    }
                    LinkRow { m: win.subs.find((x) => x.idx === 31); note: usP.rep.today >= 0 && usP.rep.bars ? qsTr("Hoy: %1").arg(Usage.span(usP.rep.bars[usP.rep.today].total)) : "" }
                }
                Group {
                    LinkRow { m: win.subs.find((x) => x.idx === 33); note: Usage.downtime.on ? Theme.hour(Usage.downtime.from) + " – " + Theme.hour(Usage.downtime.to) : qsTr("Desactivado") }
                    LinkRow { m: win.subs.find((x) => x.idx === 32); note: Usage.limits.length ? qsTr("%n límite(s)", "", Usage.limits.length) : qsTr("Ninguno") }
                    LinkRow { m: win.subs.find((x) => x.idx === 34); note: Usage.allowed.length ? qsTr("%n app(s)", "", Usage.allowed.length) : "" }
                }
                Group {
                    SwRow { label: qsTr("Informe semanal"); on: Usage.weekly; onToggled: (v) => Usage.weekly = v }
                    Row2 { height: 46; label: qsTr("Código de Tiempo de uso")
                           Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                 SmallBtn { visible: Usage.hasCode; text: qsTr("Quitar"); onClicked: win.useSheet.guard(() => { Usage.setCode(win.useSheet.key, ""); win.useSheet.key = "" }) }
                                 SmallBtn { text: Usage.hasCode ? qsTr("Cambiar…") : qsTr("Poner un código…"); onClicked: win.useSheet.guard(() => win.useSheet.newCode()) } } }
                }
                Hint { width: parent.width; text: qsTr("Los lunes llega un aviso con la media de la semana anterior. El código evita saltarse los límites o cambiarlos sin querer.") }
                Item { width: parent.width; height: 26
                       TextFade { align: Text.AlignLeft; x: 10; anchors.verticalCenter: parent.verticalCenter; text: usP.sure ? qsTr("¿Borrar todo lo apuntado?") : ""; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                       Row { anchors.right: parent.right; spacing: 8
                             SmallBtn { visible: usP.sure; text: qsTr("Cancelar"); onClicked: usP.sure = false }
                             SmallBtn { text: usP.sure ? qsTr("Borrar") : qsTr("Borrar el historial…"); onClicked: if (usP.sure) { Usage.clear(); usP.sure = false } else usP.sure = true }
                             SmallBtn { visible: !usP.sure; text: qsTr("Desactivar Tiempo de uso"); onClicked: win.useSheet.guard(() => { Usage.on = false }) } } }
            }
        } }

        // 31 Actividad: horas de uso, avisos y consultas, por semanas y por días
        Page { idx: 31; sourceComponent: Column {
            id: acT
            spacing: 10
            property string what: AppConfig.demo === "uso-avisos" ? "avisos" : "uso"
            property bool week: AppConfig.demo !== "uso-dia"
            property date day: new Date()
            property bool all: false
            readonly property var rep: { Usage.rev; return Usage.report(what, day, week) }
            readonly property date first: Usage.weekStart(Usage.oldest())
            readonly property bool back: week ? rep.from > first : day > Usage.oldest()
            readonly property bool ahead: { const n = new Date(day); n.setDate(n.getDate() + (week ? 7 : 1)); return (week ? Usage.weekStart(n) : n) <= new Date() }
            function go(n) { const d = new Date(day); d.setDate(d.getDate() + n * (week ? 7 : 1)); const now = new Date(); day = d > now ? now : d; acSw.run(n) }
            function text(v) { return what === "uso" ? Usage.span(v) : String(v) }
            readonly property string title: { const n = new Date(), L = Qt.locale(AppConfig.language), d0 = Usage.weekStart(n), w = rep.from
                if (!week) { const k = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(day.getFullYear(), day.getMonth(), day.getDate())) / 864e5)
                             return k === 0 ? qsTr("Hoy") : k === 1 ? qsTr("Ayer") : day.toLocaleDateString(L, Theme.dfmt("dddd, d 'de' MMMM")).replace(/^./, (c) => c.toUpperCase()) }
                if (w.getTime() === d0.getTime()) return qsTr("Esta semana")
                const e = new Date(w); e.setDate(e.getDate() + 6); return w.toLocaleDateString(L, Theme.dfmt("d MMM")) + " – " + e.toLocaleDateString(L, Theme.dfmt("d MMM")) }
            // Lo que enseñan la leyenda y la lista: al cambiar de día o de dato se funde; con datos nuevos del mismo día, se actualiza al momento
            property var shown: rep
            property string kind: what
            property bool weekly: week
            onRepChanged: if (!acSw.leaving) { shown = rep; kind = what; weekly = week }
            Swap { id: acSw; target: acD; shift: 18; onSwap: { acT.shown = acT.rep; acT.kind = acT.what; acT.weekly = acT.week; acT.all = false } }
            Item { id: acH; readonly property bool tight: width < acA.width + acB.width + 12
                   width: parent.width; height: tight ? Theme.toolH * 2 + 8 : Theme.toolH
                   Segmented { id: acA; options: [{ k: "uso", t: qsTr("Uso") }, { k: "avisos", t: qsTr("Notificaciones") }, { k: "consultas", t: qsTr("Consultas") }]; current: acT.what; onPicked: (k) => { if (k !== acT.what) { acT.what = k; acSw.run(0) } } }
                   Segmented { id: acB; x: acH.tight ? 0 : parent.width - width - 1; y: acH.tight ? Theme.toolH + 8 : 0; options: [{ k: true, t: qsTr("Semana") }, { k: false, t: qsTr("Día") }]; current: acT.week; onPicked: (k) => { if (k !== acT.week) { acT.week = k; acSw.run(0) } } } }
            Rectangle {
                width: parent.width; height: 262; radius: 12; color: Theme.cardBg
                Row { anchors.right: parent.right; anchors.rightMargin: 10; y: 12; spacing: 6
                      ToolBtn { height: 26; iconSize: 15; icon: "pan-start-symbolic"; enabled: acT.back; onClicked: acT.go(-1) }
                      ToolBtn { height: 26; iconSize: 15; icon: "pan-end-symbolic"; enabled: acT.ahead; onClicked: acT.go(1) } }
                TextFade { align: Text.AlignLeft; x: 14; y: 13; text: acT.title; color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                Row { id: acN; x: 14; y: 30; spacing: 12
                      TextFade { id: acV; text: acT.text(acT.week ? acT.rep.average : acT.rep.total); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 24; font.letterSpacing: Theme.track(24); font.weight: Font.DemiBold }
                      Label { id: acU; visible: acT.weekly; anchors.verticalCenter: parent.verticalCenter; text: qsTr("al día"); color: Theme.textSecondary }
                      UseTrend { visible: acT.week && !!acT.rep.known && !!acT.rep.percent; anchors.verticalCenter: parent.verticalCenter; rep: acT.rep; room: acH.width - 28 - acV.width - acU.width - 24 } }
                UsageChart { x: 14; y: 80; width: parent.width - 24; height: 170; rep: acT.rep; week: acT.week; time: acT.what === "uso"
                             onPicked: (i) => { const d = new Date(acT.rep.from); d.setDate(d.getDate() + i); acT.day = d; acT.week = false; acSw.run(1) } }
            }
            Item {
                width: parent.width; height: acD.height; clip: hAn.running
                Behavior on height { NumberAnimation { id: hAn; duration: Theme.tSlow; easing: Theme.springSmooth } }
                Column {
                    id: acD
                    width: parent.width; spacing: 10
                    // Leyenda: las tres categorías con más tiempo y el resto
                    Flow { visible: acT.kind === "uso" && acT.shown.total > 0; x: 10; width: parent.width - 20; spacing: 16; topPadding: 2; bottomPadding: 2
                          Repeater { model: { const c = acT.shown.cats || [], t = acT.shown.top || [], o = []; let rest = 0
                                              for (const x of c) { const i = t.indexOf(x.id); if (i < 0) rest += x.v; else if (x.v >= 60) o.push({ i: i, n: Usage.catName(x.id), v: x.v }) }
                                              if (rest >= 60) o.push({ i: 3, n: qsTr("Otras"), v: rest }); return o.sort((a, b) => a.i - b.i) }
                              Row { required property var modelData; spacing: 7
                                    Rectangle { y: 4; width: 9; height: 9; radius: 3; color: inkOf.inks[modelData.i] }
                                    Column { spacing: 1; Label { text: modelData.n; font.pixelSize: 12 } Label { text: Usage.span(modelData.v); font.pixelSize: 12; color: Theme.textSecondary } } } }
                          UsageChart { id: inkOf; visible: false; width: 0; height: 0 } }
                    Section { visible: acT.shown.total > 0; text: acT.kind === "uso" ? qsTr("Apps más usadas") : acT.kind === "avisos" ? qsTr("Apps que más avisan") : qsTr("Lo primero que abres al volver al equipo") }
                    Group {
                        visible: acT.shown.total > 0
                        Repeater {
                            model: (acT.shown.apps || []).slice(0, acT.all ? 60 : 8)
                            Rectangle {
                                id: ar
                                required property var modelData
                                required property int index
                                readonly property var lim: { Usage.limits; return Usage.limitFor(modelData.id) }
                                width: parent.width; height: 44; radius: 12; color: Theme.clear
                                Line { visible: ar.index > 0; x: 48; width: parent.width - 58 }
                                UsageIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; app: ar.modelData.id; size: 26 }
                                Label { x: 48; y: 7; width: parent.width - 220; elide: Text.ElideRight; text: ar.modelData.name || ar.modelData.id }
                                Rectangle { x: 48; y: 28; width: parent.width - 220; height: 5; radius: 2.5; color: Theme.tileFill
                                            Rectangle { width: Math.max(5, parent.width * ar.modelData.v / Math.max(1, acT.shown.apps[0].v)); height: 5; radius: 2.5; color: acT.kind === "uso" ? inkOf.inks[Math.max(0, (acT.shown.top || []).indexOf(ar.modelData.cat)) + ((acT.shown.top || []).indexOf(ar.modelData.cat) < 0 ? 3 : 0)] : inkOf.inks[0] } }
                                Label { anchors.right: parent.right; anchors.rightMargin: hg.visible ? 48 : 14; anchors.verticalCenter: parent.verticalCenter; text: acT.kind === "uso" ? Usage.span(ar.modelData.v) : ar.modelData.v; color: Theme.textSecondary }
                                Rectangle { id: hg; visible: acT.kind === "uso"; readonly property bool has: !!ar.lim.id; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 13; color: hgM.pressed ? Theme.fillPressed : hgM.containsMouse ? Theme.fillHover : Theme.off(Theme.fillHover); Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                            Icon { anchors.centerIn: parent; name: "hourglass-symbolic"; size: 16; color: hg.has ? Theme.accent : Theme.textSecondary; Behavior on color { ColorAnimation { duration: Theme.cPress } } }
                                            MouseArea { id: hgM; anchors.fill: parent; hoverEnabled: true; onClicked: win.useSheet.guard(() => win.useSheet.limit(hg.has ? ar.lim : { apps: [ar.modelData.id], cats: [], min: [60] })) }
                                            Tip { text: hg.has ? qsTr("Cambiar su límite") : qsTr("Ponerle un límite") }
                                            KeyFocus { radius: 13; name: hg.has ? qsTr("Cambiar su límite") : qsTr("Ponerle un límite"); onPress: hgM.clicked(null) } }
                            }
                        }
                    }
                    SmallBtn { visible: (acT.shown.apps || []).length > 8; anchors.horizontalCenter: parent.horizontalCenter; text: acT.all ? qsTr("Ver menos") : qsTr("Ver todas"); onClicked: acT.all = !acT.all }
                    EmptyState { shown: !(acT.shown.total > 0); width: parent.width; height: 170; icon: "hourglass-symbolic"; title: Usage.on ? qsTr("Todavía no hay nada") : qsTr("Tiempo de uso está desactivado"); note: Usage.on ? qsTr("Aquí aparecerá lo que uses en este equipo.") : "" }
                }
            }
        } }

        // 32 Límites de uso
        Page { idx: 32; sourceComponent: Column {
            id: liP
            spacing: 10
            Component.onCompleted: if (AppConfig.demo === "uso-limite") Qt.callLater(() => win.useSheet.limit(Usage.limits[1]))
            function names(l) { const o = l.cats.map((c) => Usage.catName(c)).concat(l.apps.map((a) => Apps.infoFor(a).name || a)); return o.length < 3 ? o.join(qsTr(" y ")) : qsTr("%1 y %2 más").arg(o[0]).arg(o.length - 1) }
            function when(l) { const m = l.min, d = (new Date().getDay() + 6) % 7; return m.every((x) => x === m[0]) ? qsTr("%1 al día").arg(Usage.span(m[0] * 60)) : qsTr("Hoy, %1; cada día el suyo").arg(Usage.span(m[d] * 60)) }
            HeaderCard { m: win.subs.find((x) => x.idx === 32); text: qsTr("Pon un tope diario a las apps o a categorías enteras. Al llegar, la app se tapa; siempre puedes pedir un poco más. Se pone a cero a medianoche.") }
            Keyed { id: liK; list: Usage.limits; key: "id"; linger: Theme.tSlow }
            Desplegable { open: Usage.limits.length > 0
                Group {
                    Repeater {
                        model: liK.model
                        Row2 {
                            id: lr2
                            required property string k
                            required property bool out
                            readonly property var l: liK.map[k] || ({ apps: [], cats: [], min: [60], on: false })
                            readonly property int cap: l.min[l.min.length === 7 ? (new Date().getDay() + 6) % 7 : 0] * 60
                            readonly property int used: { Usage.rev; return Usage.usedToday(l) }
                            arrive: !liK.quiet; shown: !out; rowH: 62; label: ""
                            Item { x: 12; width: 34; height: parent.height
                                   Icon { visible: lr2.l.cats.length > 0; anchors.centerIn: parent; name: Icons.usage(lr2.l.cats[0] || ""); size: 22; color: Theme.textPrimary }
                                   Repeater { model: lr2.l.cats.length ? [] : lr2.l.apps.slice(0, 2); UsageIcon { required property string modelData; required property int index; readonly property bool two: lr2.l.apps.length > 1; app: modelData; size: two ? 22 : 30; x: two ? index * 11 : 2; y: (parent.height - height) / 2 + (two ? index * 8 - 4 : 0) } } }
                            Label { x: 58; y: 9; width: parent.width - 130; elide: Text.ElideRight; text: liP.names(lr2.l); font.weight: Font.Medium }
                            Text { x: 58; y: 26; width: parent.width - 130; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.textSecondary; text: liP.when(lr2.l) + "  ·  " + (lr2.used >= lr2.cap ? qsTr("se ha acabado por hoy") : qsTr("quedan %1").arg(Usage.span(lr2.cap - lr2.used))) }
                            Rectangle { x: 58; y: 46; width: parent.width - 130; height: 5; radius: 2.5; color: Theme.tileFill; opacity: lr2.l.on ? 1 : 0.4; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                        Rectangle { width: Math.max(5, parent.width * Math.min(1, lr2.used / Math.max(1, lr2.cap))); height: 5; radius: 2.5; color: lr2.used >= lr2.cap ? Theme.red : lr2.used >= lr2.cap * 0.8 ? Theme.orange : Theme.accent; Behavior on width { NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } } Behavior on color { ColorAnimation { duration: Theme.cBase } } } }
                            MouseArea { anchors.fill: parent; anchors.rightMargin: 64; onClicked: win.useSheet.guard(() => win.useSheet.limit(lr2.l)) }
                            KeyFocus { name: liP.names(lr2.l); onPress: win.useSheet.guard(() => win.useSheet.limit(lr2.l)) }
                            Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; on: lr2.l.on; onToggled: (v) => win.useSheet.guard(() => Usage.setLimit(Object.assign({}, lr2.l, { on: v }))) }
                        }
                    }
                }
            }
            Item { width: parent.width; height: 26; SmallBtn { anchors.right: parent.right; text: qsTr("Añadir límite…"); onClicked: win.useSheet.guard(() => win.useSheet.limit({})) } }
            Hint { visible: !Usage.on; width: parent.width; text: qsTr("Los límites funcionan con Tiempo de uso activado.") }
        } }

        // 33 Tiempo de inactividad
        Page { idx: 33; sourceComponent: Column {
            id: doP
            spacing: 10
            readonly property var d: Usage.downtime
            readonly property bool live: !!d.on
            readonly property var days: d.days && d.days.length === 7 ? d.days : [1, 1, 1, 1, 1, 1, 1]
            function put(o) { win.useSheet.guard(() => Usage.setDowntime(Object.assign({ on: false, from: "22:00", to: "07:00", days: doP.days }, doP.d, o))) }
            HeaderCard { m: win.subs.find((x) => x.idx === 33); text: qsTr("Un rato para dejar el equipo. Solo funcionan las apps que hayas permitido; cinco minutos antes llega un aviso.") }
            Group {
                SwRow { label: qsTr("Tiempo de inactividad"); on: doP.live; onToggled: (v) => doP.put({ on: v }) }
                Row2 { shown: doP.live; rowH: 44; label: qsTr("Desde"); TimeStep { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: qsTr("Desde"); time: doP.d.from || "22:00"; onPicked: (t) => doP.put({ from: t }) } }
                Row2 { shown: doP.live; rowH: 44; label: qsTr("Hasta"); value: ""; TimeStep { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: qsTr("Hasta"); time: doP.d.to || "07:00"; onPicked: (t) => doP.put({ to: t }) } }
                Row2 { shown: doP.live; rowH: 52; label: qsTr("Días")
                       Row { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                             Repeater { model: 7
                                 Rectangle { id: dy; required property int index; readonly property bool on: !!doP.days[index]; width: 28; height: 28; radius: 14; color: on ? Theme.accent : dyM.containsMouse ? Theme.fillHover : Theme.tileFill; Behavior on color { ColorAnimation { duration: Theme.cFast } }
                                             function flip() { const l = doP.days.slice(); l[index] = l[index] ? 0 : 1; doP.put({ days: l }) }
                                             Text { anchors.centerIn: parent; text: Theme.dayLetter(dy.index); color: dy.on ? "white" : Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium; Behavior on color { ColorAnimation { duration: Theme.cFast } } }
                                             MouseArea { id: dyM; anchors.fill: parent; hoverEnabled: true; onClicked: dy.flip() }
                                             KeyFocus { radius: 14; role: Accessible.CheckBox; on: dy.on; name: Theme.dayName(dy.index); onPress: dy.flip() } } } } }
            }
            Desplegable { open: doP.live || !Usage.on; Hint { width: parent.width; text: !Usage.on ? qsTr("Los límites funcionan con Tiempo de uso activado.") : (doP.d.from || "22:00") > (doP.d.to || "07:00") ? qsTr("Termina a la mañana siguiente. El día elegido es el que empieza.") : qsTr("Empieza y termina el mismo día.") } }
        } }

        // 34 Siempre permitidas
        Page { idx: 34; sourceComponent: Column {
            spacing: 10
            HeaderCard { m: win.subs.find((x) => x.idx === 34); text: qsTr("Estas apps funcionan siempre: ni el tiempo de inactividad ni los límites las paran. Ajustes también se puede abrir siempre.") }
            Keyed { id: peK; list: Usage.allowed; key: ""; linger: Theme.tSlow }
            Desplegable { open: Usage.allowed.length > 0
                Group {
                    Repeater {
                        model: peK.model
                        Row2 { id: pr; required property string k; required property bool out; arrive: !peK.quiet; shown: !out; rowH: 42; label: ""
                               UsageIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; app: pr.k; size: 24 }
                               Label { x: 46; anchors.verticalCenter: parent.verticalCenter; text: Apps.infoFor(pr.k).name || pr.k }
                               SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Quitar"); onClicked: win.useSheet.guard(() => Usage.setAllowed(Usage.allowed.filter((a) => a !== pr.k))) } }
                    }
                }
            }
            Item { width: parent.width; height: 26; SmallBtn { anchors.right: parent.right; text: qsTr("Elegir apps…"); onClicked: win.useSheet.guard(() => win.useSheet.pick()) } }
        } }

        // 3 Energía
        Page { idx: 3; sourceComponent: Column {
            spacing: 10
            Group {
                Row2 { label: qsTr("Fuente de alimentación"); value: SystemStatus.hasBattery ? qsTr("Batería") : qsTr("Corriente eléctrica") }
                Row2 { shown: SystemStatus.hasBattery; label: qsTr("Carga"); value: SystemStatus.batteryPercent + " %" }
                Row2 { shown: SystemStatus.hasBattery; label: qsTr("Estado"); value: SystemStatus.batteryCharging ? qsTr("Cargando") : qsTr("Descargando") }
                Row2 { shown: SystemStatus.hasBacklight; label: qsTr("Brillo de pantalla"); value: Math.round(SystemStatus.brightness * 100) + " %" }
            }
            // Inactividad, como macOS: apagar la pantalla (se bloquea) y reposo; con batería y con corriente por separado
            component EnergyRow: Row2 {
                id: er
                property string key; property int def: 0; property var mins: []
                property int cur: Quick.energyPref(key, def)
                value: ""
                PopSel {
                    anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                    options: er.mins.map(m => m === 0 ? qsTr("Nunca") : (m < 60 ? m + " min" : (m / 60) + " h"))
                    current: Math.max(0, er.mins.indexOf(er.cur))
                    onPicked: (i) => { if (Quick.setEnergyPref(er.key, er.mins[i])) er.cur = er.mins[i] }
                }
            }
            Section { visible: SystemStatus.hasBattery; text: qsTr("Con batería") }
            Group {
                visible: SystemStatus.hasBattery
                EnergyRow { label: qsTr("Apagar la pantalla"); key: "pantalla_bat"; def: 3; mins: [1, 2, 3, 5, 10, 0] }
                EnergyRow { label: qsTr("Reposo"); key: "reposo_bat"; def: 15; mins: [5, 10, 15, 30, 60, 0] }
            }
            Section { text: SystemStatus.hasBattery ? qsTr("Con el cargador conectado") : qsTr("Inactividad") }
            Group {
                EnergyRow { label: qsTr("Apagar la pantalla"); key: "pantalla_ac"; def: 10; mins: [2, 5, 10, 15, 30, 0] }
                EnergyRow { label: qsTr("Reposo"); key: "reposo_ac"; def: 0; mins: [15, 30, 60, 120, 0] }
            }
            Hint { width: parent.width; text: qsTr("Al apagarse la pantalla, el equipo se bloquea. Los vídeos a pantalla completa y las llamadas evitan que se apague. Al cerrar la tapa del portátil entra en reposo.") }
        } }

        // 4 Usuarios
        Page { idx: 4; sourceComponent: Column {
            spacing: 10
            Repeater {
                model: Users.users
                Rectangle {
                    width: parent.width; height: 56; radius: 12; color: Theme.cardBg
                    id: uRow
                    readonly property bool mine: modelData.name === Sessions.currentUserName()
                    Avatar { id: uAv; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 36; user: modelData.name; display: modelData.display }
                    Row {
                        visible: uRow.mine; spacing: 8
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        SmallBtn { visible: uAv.photo !== ""; text: qsTr("Quitar foto"); onClicked: Settings.setUserPhoto("") }
                        SmallBtn { text: qsTr("Cambiar foto…"); onClicked: Settings.chooseUserPhoto(qsTr("Elige tu foto")) }
                    }
                    Label { x: 60; y: 9; text: modelData.display }
                    Hint { x: 60; y: 31; text: (modelData.admin ? qsTr("Administrador") : qsTr("Estándar")) + (modelData.name !== modelData.display ? " · " + modelData.name : "") }
                }
            }
            // Pista de la contraseña del usuario actual (se ve en el login con el botón «?»)
            Rectangle {
                width: parent.width; height: 56; radius: 12; color: Theme.cardBg
                Label { x: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Pista de la contraseña") }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(260, parent.width * 0.5); height: 28; radius: 8; color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), "white")
                    border.width: 1; border.color: hintIn.activeFocus ? Theme.accent : Theme.separator; Behavior on border.color { ColorAnimation { duration: Theme.cFast } }
                    TextInput {
                        cursorDelegate: TextCursor {}
                        id: hintIn; anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; verticalAlignment: TextInput.AlignVCenter
                        color: Theme.label; font.family: Theme.fontFamily; font.pixelSize: 13; clip: true; maximumLength: 120
                        selectByMouse: true; selectionColor: Theme.textSelection; selectedTextColor: color
                        Component.onCompleted: text = Settings.passwordHint("")
                        onEditingFinished: Settings.setPasswordHint(text)
                        Text { visible: !hintIn.text && !hintIn.activeFocus; anchors.verticalCenter: parent.verticalCenter
                               text: qsTr("Sin pista"); color: Theme.labelSecondary; font: hintIn.font }
                    }
                }
            }
        } }

        // 17 Actualización de software
        Page { idx: 17; sourceComponent: Column {
            spacing: 10
            Group {
                id: upd
                property string state: ""          // "", "buscando", "al-dia", "hay", "error"
                property var list: []
                Connections { target: Quick; function onUpdatesChecked(lines, ok) { upd.list = lines; upd.state = !ok ? "error" : (lines.length ? "hay" : "al-dia") } }
                Row2 { label: qsTr("BC OS"); value: qsTr("Versión %1").arg(Quick.systemVersion()) }
                // Tras actualizar: lo del arranque, controladores y servicios se aplica al reiniciar
                Row2 { shown: Quick.rebootPending(); label: qsTr("Reinicia para terminar de aplicar la actualización"); value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                  text: qsTr("Reiniciar"); onClicked: Launcher.run("systemctl", ["reboot"]) } }
                Row2 { label: upd.state === "buscando" ? qsTr("Buscando actualizaciones…")
                              : upd.state === "al-dia" ? qsTr("BC OS está al día")
                              : upd.state === "hay" ? qsTr("%1 actualizaciones disponibles").arg(upd.list.length)
                              : upd.state === "error" ? qsTr("No se pudo comprobar (¿sin conexión?)") : qsTr("Actualizaciones de software")
                       value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                  visible: opacity > 0; opacity: upd.state !== "buscando" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                                  text: upd.state === "hay" ? qsTr("Actualizar ahora") : qsTr("Buscar actualizaciones")
                                  onClicked: { if (upd.state === "hay") Launcher.run("bc-terminal", ["--actualizar"]); else { upd.state = "buscando"; Quick.checkUpdates() } } } }
                // Detalle (como el panel de Actualización de software de macOS): paquete y versión nueva
                Keyed { id: kUpd; list: upd.state === "hay" ? upd.list.slice(0, 8) : []; key: ""; linger: Theme.tSlow }
                Repeater {
                    model: kUpd.model
                    Row2 { required property string k; required property bool out; shown: !out; arrive: !kUpd.quiet
                           label: k.split(" ")[0]; value: k.split(" ").slice(1).join(" ") }
                }
                Row2 { shown: upd.state === "hay" && upd.list.length > 8; label: qsTr("y %1 más").arg(upd.list.length - 8); value: "" }
                Row2 { label: qsTr("Novedades de esta versión"); value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                  text: qsTr("Ver…"); onClicked: Launcher.run("bc-ctl", ["whatsnew"]) } }
            }
            Hint { width: parent.width; text: qsTr("Las actualizaciones llegan firmadas desde el repositorio de BC OS: escritorio, apps, ajustes y sistema. Al terminar, reinicia el ordenador para que se aplique todo.") }
        } }

        // 20 Inicio de sesión
        Page { idx: 20; sourceComponent: Column {
            spacing: 10
            Group {
                Repeater {
                    model: Sessions.sessions
                    delegate: Row2 {
                        required property var modelData
                        label: modelData.name; value: ""
                        Tick { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                               on: Sessions.runningId === modelData.id || envNote.chosen === modelData.id }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (Sessions.remember(Sessions.currentUserName(), modelData.id)) { envNote.chosen = modelData.id
                                        envNote.text = qsTr("Se usará «%1» la próxima vez que inicies sesión.").arg(modelData.name) } }
                    }
                }
            }
            Hint { id: envNote; property string chosen: ""; width: parent.width
                   text: qsTr("BC OS o tus Dotfiles (bspwm). También se elige en la pantalla de inicio de sesión.") }
            Group {
                Row2 { label: qsTr("Asistente de bienvenida"); value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                  text: qsTr("Abrir…"); onClicked: Launcher.run("bc-ctl", ["welcome"]) } }
            }
        } }

        // 21 Instantáneas del sistema
        Page { idx: 21; sourceComponent: Column {
            spacing: 10
            Group {
                id: snapGroup
                property var list: win.drawn === 21 ? Quick.snapshots() : []
                Row2 { shown: snapGroup.list.length === 0; label: qsTr("Todavía no hay instantáneas"); value: "" }
                Repeater {
                    model: snapGroup.list.slice(0, 5)
                    delegate: Row2 {
                        required property var modelData
                        label: modelData.fecha; value: ""
                        Text { anchors.right: rb.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                               text: qsTr("%1 paquetes").arg(modelData.paquetes); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        SmallBtn { id: rb; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                   text: qsTr("Restaurar"); onClicked: Launcher.run("pkexec", ["/usr/lib/bc/bc-paquetes", "restaurar", modelData.id]) }
                    }
                }
            }
            Hint { width: parent.width; text: qsTr("Se guarda una antes de cada actualización o instalación. Restaurar vuelve a las versiones de entonces.") }
        } }

        // 22 Rendimiento
        Page { idx: 22; sourceComponent: Column {
            spacing: 10
            Group {
                Row2 { id: eqRow; label: qsTr("Este equipo es"); value: ""
                       property string kind: Quick.machineKind()
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                 options: [qsTr("Máquina virtual"), qsTr("Equipo físico")]; current: eqRow.kind === "vm" ? 0 : 1
                                 onPicked: (i) => { const k = i === 0 ? "vm" : "fisico"; if (Quick.setMachineKind(k)) eqRow.kind = k } } }
                // Motor gráfico: Hyprland (animaciones y desenfoque reales, necesita GPU) o sway (ligero, el de las VM)
                Row2 { id: compRow; label: qsTr("Motor gráfico"); value: ""
                       property string cur: Quick.compositorPref()
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                 options: [qsTr("Automático"), qsTr("Hyprland"), qsTr("sway")]
                                 current: compRow.cur === "hyprland" ? 1 : (compRow.cur === "sway" ? 2 : 0)
                                 onPicked: (i) => { const v = ["", "hyprland", "sway"][i]; if (Quick.setCompositorPref(v)) compRow.cur = v } } }
                // Terminal: Ghostty (por GPU) o la de BC (por CPU); automática = Ghostty si hay GPU de verdad
                Row2 { id: termRow; label: qsTr("Terminal"); value: ""
                       property string cur: Quick.terminalPref()
                       shown: Quick.hasProgram("ghostty")
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                 options: [qsTr("Automática"), "Ghostty", qsTr("Terminal de BC")]
                                 current: termRow.cur === "ghostty" ? 1 : (termRow.cur === "bc" ? 2 : 0)
                                 onPicked: (i) => { const v = ["", "ghostty", "bc"][i]; if (Quick.setTerminalPref(v)) termRow.cur = v } } }
                Row2 { id: cornersRow; label: qsTr("Esquinas redondeadas en todas las ventanas"); value: ""
                       property bool on: Quick.roundedCorners()
                       Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                on: cornersRow.on; onToggled: (v) => { if (Quick.setRoundedCorners(v)) cornersRow.on = v } } }
            }
            Hint { width: parent.width
                   text: (Quick.detectedMachine() === "vm" ? qsTr("Detectado: máquina virtual (dibujo por software, ligero). ")
                                                           : (Quick.hasGpu() ? qsTr("Detectado: equipo físico con GPU (desenfoque, sombras y esquinas por GPU). ")
                                                                             : qsTr("Detectado: equipo físico sin GPU utilizable. ")))
                         + (compRow.cur === "hyprland" ? qsTr("Hyprland necesita aceleración 3D: si no está activa, se entrará con sway. ") : "")
                         + qsTr("Los cambios se aplican al volver a iniciar sesión.") }
        } }

        // 24 Envío cercano
        Page { idx: 24; sourceComponent: Column {
            spacing: 10
            Component.onCompleted: Quick.refreshRemoteLogin()
            HeaderCard { m: win.subs.find((x) => x.idx === 24); text: qsTr("Manda archivos a equipos de tu misma red, cifrados y sin pasar por internet.") }
            Group {
                SwRow { label: qsTr("Recibir de equipos de la red local"); on: Settings.nearbyShare; onToggled: (v) => Settings.nearbyShare = v }
                Row2 { label: qsTr("Nombre de este equipo"); value: ""
                       TextInput { id: nName; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; width: 240; horizontalAlignment: TextInput.AlignRight; clip: true; selectByMouse: true
                                   text: Settings.nearbyName; color: Theme.textPrimary; selectionColor: Theme.accent; font.family: Theme.fontFamily; font.pixelSize: 13; maximumLength: 60
                                   onEditingFinished: Settings.nearbyName = text
                                   FieldHint { anchors.right: parent.right; when: !parent.activeFocus; text: qsTr("El del sistema"); color: Theme.textSecondary; font: parent.font } } }
            }
            Hint { width: parent.width; text: qsTr("Siempre se pregunta antes de recibir y los archivos van a Descargas. Para enviar: en Archivos, Compartir ▸ Enviar a un equipo cercano. Con iPhone, Android, Windows y macOS funciona mediante la app gratuita LocalSend, abierta en los dos lados.") }
            Section { text: qsTr("Acceso remoto") }
            Group {
                SwRow { label: qsTr("Inicio de sesión remoto (SSH)"); on: Quick.remoteLogin; onToggled: (v) => Quick.setRemoteLogin(v) }
                Row2 { readonly property string ip: Quick.remoteLogin ? ((Quick.netInfo()[0] || {}).ip || "") : ""; shown: ip !== ""; label: qsTr("Para entrar desde otro equipo"); value: "ssh " + Sessions.currentUserName() + "@" + ip }
            }
            Hint { width: parent.width; text: qsTr("Permite entrar en este equipo con un terminal desde otro. Usa una contraseña segura antes de activarlo.") }
        } }

        // 23 Huella y contraseña
        Page { idx: 23; sourceComponent: Column {
            id: fpPage
            spacing: 10
            readonly property var free: ["right-index-finger", "left-index-finger", "right-thumb", "left-thumb", "right-middle-finger", "left-middle-finger", "right-ring-finger", "left-ring-finger"].filter((f) => Fingerprints.fingers.indexOf(f) < 0)
            HeaderCard { m: win.pages.find((x) => x.idx === 23); text: qsTr("Autoriza instalaciones y cambios del sistema con el dedo o con tu contraseña.") }
            Section { text: qsTr("Huellas") }
            Group {
                Keyed { id: kFin; list: Fingerprints.fingers; key: ""; linger: Theme.tSlow }
                Repeater {
                    model: kFin.model
                    Row2 { id: fr; required property string k; required property bool out; readonly property string modelData: k; shown: !out; arrive: !kFin.quiet; label: Fingerprints.nameOf(modelData); value: ""
                           SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Eliminar"); onClicked: Fingerprints.remove(fr.modelData) } }
                }
                Row2 {
                    shown: Fingerprints.enrolling === "" && fpPage.free.length > 0; label: Fingerprints.available ? qsTr("Añadir huella") : qsTr("Este equipo no tiene lector de huellas compatible"); value: ""
                    SmallBtn { visible: Fingerprints.available; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Añadir…"); onClicked: Fingerprints.enroll(fpPage.free[0]) }
                }
                // Registro: la huella se va llenando con cada toque
                Desplegable { open: Fingerprints.enrolling !== ""
                Item {
                    width: parent.width; height: 176
                    Item {
                        width: 76; height: 76; anchors.horizontalCenter: parent.horizontalCenter; y: 16
                        Icon { anchors.fill: parent; name: "fingerprint-symbolic"; size: 76; color: Theme.tone(Qt.rgba(1, 1, 1, 0.18), Qt.rgba(0, 0, 0, 0.15)) }
                        Item { anchors.bottom: parent.bottom; width: 76; clip: true; height: 76 * Fingerprints.done / Math.max(1, Fingerprints.stages); Behavior on height { NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } }
                               Icon { anchors.bottom: parent.bottom; width: 76; height: 76; name: "fingerprint-symbolic"; size: 76; color: Theme.pink } }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; y: 102; text: Fingerprints.nameOf(Fingerprints.enrolling); color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; y: 121; text: Fingerprints.hint !== "" ? Fingerprints.hint : qsTr("Apoya el dedo en el lector"); color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                    SmallBtn { anchors.horizontalCenter: parent.horizontalCenter; y: 143; text: qsTr("Cancelar"); onClicked: Fingerprints.cancel() }
                } }
            }
            Desplegable { open: Fingerprints.enrolling === "" && Fingerprints.hint !== ""; Hint { width: parent.width; text: Fingerprints.hint } }
            Section { text: qsTr("Contraseña") }
            Group {
                Row2 { label: qsTr("Contraseña de inicio de sesión"); value: ""
                       SmallBtn { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Cambiar…"); onClicked: Launcher.run("bc-terminal", ["-e", "sh", "-c", "passwd; printf '\\n%s ' \"$1\"; read -r _", "sh", qsTr("Pulsa Intro para cerrar.")]) } }
            }
            Hint { width: parent.width; text: qsTr("La pantalla de bloqueo y el inicio de sesión siguen pidiendo la contraseña.") }
        } }

        // 5 Información (como «Acerca de este Mac»)
        Page { idx: 5; sourceComponent: Column {
            spacing: 10
            Item {
                width: parent.width; height: 158
                RoundGrad { anchors.horizontalCenter: parent.horizontalCenter; y: 10; width: 96; height: 96; radius: 22; from: "#2B2F6E"; to: "#0B1033"
                            Brand { anchors.centerIn: parent; logoHeight: 26 } }
                Label { anchors.horizontalCenter: parent.horizontalCenter; y: 116; text: Monitor.osName; font.pixelSize: 22; font.letterSpacing: Theme.track(22); font.weight: Font.Bold }
            }
            Group {
                Row2 { label: qsTr("Nombre"); value: Monitor.hostname }
                Row2 { label: qsTr("Procesador"); value: qsTr("%1 · %2 hilos").arg(Monitor.cpuModel).arg(Monitor.cpuCount) }
                Row2 { label: qsTr("Memoria"); value: Monitor.formatBytes(Monitor.memTotal) }
                Row2 { label: qsTr("Gráficos"); value: Render.gpuSummary }
            }
            Section { text: qsTr("BC OS") }
            Group {
                Row2 { label: qsTr("Versión"); value: Quick.systemVersion() + " (" + Monitor.arch + ")" }
                Row2 { label: qsTr("Kernel"); value: "Linux " + Monitor.kernel }
            }
            Section { text: qsTr("Almacenamiento") }
            Group {
                Row2 { label: qsTr("Disco de arranque"); value: qsTr("%1 disponibles de %2").arg(Monitor.formatBytes(Monitor.diskTotal - Monitor.diskUsed)).arg(Monitor.formatBytes(Monitor.diskTotal)) }
                LinkRow { m: win.subs.find(x => x.idx === 18) }
            }
            Hint { width: parent.width; text: qsTr("Creado por Borja Candel. LIGERO. POTENTE. FLUIDO.") }
        } }

        // 18 Almacenamiento: barra por categorías con datos reales del disco
        Page { idx: 18; sourceComponent: Column {
            id: disk
            spacing: 10
            property var sizes: null
            function rescan() { reT.n = 0; reT.restart() }
            Timer { id: reT; property int n: 0; interval: 1500; repeat: true; onTriggered: { Quick.scanStorage(); if (++n >= 4) stop() } }
            Connections { target: Quick; function onStorageScanned(m) { disk.sizes = m } }
            readonly property var cats: [ { k: "documentos", t: qsTr("Documentos"), c: Theme.orange, i: "folder-documents-symbolic", p: "Documentos" }, { k: "descargas", t: qsTr("Descargas"), c: Theme.blue, i: "folder-download-symbolic" },
                                          { k: "imagenes", t: qsTr("Imágenes"), c: Theme.yellow, i: "folder-pictures-symbolic" }, { k: "musica", t: qsTr("Música"), c: Theme.pink, i: "folder-music-symbolic" },
                                          { k: "videos", t: qsTr("Vídeos"), c: Theme.purple, i: "folder-videos-symbolic" }, { k: "papelera", t: qsTr("Papelera"), c: Theme.green, i: "user-trash-symbolic" },
                                          { k: "paquetes", t: qsTr("Paquetes descargados"), c: Theme.cyan, i: "browser-download-symbolic" }, { k: "sistema", t: qsTr("BC OS, apps y otros datos"), c: Theme.gray, i: "emblem-system-symbolic" } ]
            // Lo que no es de ninguna carpeta (sistema, apps y otros datos) es el resto de lo usado
            readonly property var list: { const s = sizes || {}; let sum = 0; for (const k in s) sum += s[k]
                return cats.map(c => ({ k: c.k, t: c.t, c: c.c, i: c.i, b: c.k === "sistema" ? Math.max(0, Monitor.diskUsed - sum) : (s[c.k] || 0) })).filter(c => c.b > 0).sort((a, b) => b.b - a.b) }
            Group {
                Item {
                    width: parent.width; height: 86
                    Label { x: 10; y: 12; text: qsTr("Disco de arranque"); font.weight: Font.Bold }
                    LabelF { align: Text.AlignRight; anchors.right: parent.right; anchors.rightMargin: 10; y: 12; color: Theme.textSecondary
                            text: qsTr("%1 usados de %2").arg(Monitor.formatBytes(Monitor.diskUsed)).arg(Monitor.formatBytes(Monitor.diskTotal)) }
                    Rectangle {
                        x: 10; y: 38; width: parent.width - 20; height: 22; radius: 6; color: Theme.tone(Qt.rgba(1, 1, 1, 0.10), Qt.rgba(0, 0, 0, 0.08))
                        Keyed { id: kDisk; list: disk.list; key: "k" }
                        Row { x: 2; y: 2; spacing: 1
                              move: Transition { NumberAnimation { property: "x"; duration: Theme.tSlower; easing: Theme.springSmooth } }
                              Repeater { model: kDisk.model
                                         Rectangle { id: seg; required property string k; readonly property var modelData: kDisk.map[k]
                                                     property bool born: false; Component.onCompleted: born = true      // cada tramo crece hasta su sitio
                                                     property real w: born && Monitor.diskTotal > 0 ? modelData.b / Monitor.diskTotal * (disk.width - 24 - 8) : 0
                                                     Behavior on w { enabled: !win.resizing; NumberAnimation { duration: Theme.tSlower; easing: Theme.springSmooth } }
                                                     width: Math.max(2, w); height: 18; radius: Math.min(4, width / 2); color: modelData.c } } }
                    }
                    LabelF { x: 10; y: 64; font.pixelSize: 11; color: Theme.textSecondary; text: disk.sizes === null ? qsTr("Calculando…") : qsTr("%1 disponibles").arg(Monitor.formatBytes(Monitor.diskTotal - Monitor.diskUsed)) }
                }
            }
            Desplegable { open: disk.sizes !== null
            Group {
                Repeater {
                    model: kDisk.model
                    Row2 { id: dr; required property string k; readonly property var modelData: kDisk.map[k]; label: ""; value: Monitor.formatBytes(modelData.b); rowH: 42; arrive: !kDisk.quiet
                           // Lo que se puede liberar de una vez, a la izquierda de su tamaño; pide confirmarlo con otro clic
                           SmallBtn { id: lib; visible: modelData.k === "papelera" || modelData.k === "paquetes"
                                      property bool seguro: false
                                      x: parent.width - 100 - width; anchors.verticalCenter: parent.verticalCenter
                                      text: seguro ? qsTr("¿Seguro?") : modelData.k === "papelera" ? qsTr("Vaciar") : qsTr("Limpiar")
                                      onClicked: { if (!seguro) { seguro = true; libOff.restart(); return }
                                          seguro = false
                                          if (modelData.k === "papelera") Files.emptyTrash(); else Launcher.run("pkexec", ["/usr/lib/bc/bc-paquetes", "limpiar"])
                                          disk.rescan() }
                                      Timer { id: libOff; interval: 4000; onTriggered: lib.seguro = false } }
                           SymTile { x: 13; anchors.verticalCenter: parent.verticalCenter; size: 22; m: ({ icon: dr.modelData.i, c: dr.modelData.c }) }
                           Label { x: 48; anchors.verticalCenter: parent.verticalCenter; text: dr.modelData.t } }
                }
            } }
        } }

        // 19 Idioma y región
        Page { idx: 19; sourceComponent: Column {
            spacing: 10
            Group {
                Row2 { label: qsTr("Idioma"); value: ""
                       PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                                options: ["Español", "English"]; current: Settings.language.indexOf("en") === 0 ? 1 : 0
                                onPicked: (i) => Settings.language = i === 1 ? "en" : "es_ES" } }
                Row2 { label: qsTr("Primer día de la semana"); value: Qt.locale(Settings.language).standaloneDayName(1).replace(/^./, (c) => c.toUpperCase()) }
                Row2 { label: qsTr("Formato de fecha"); value: new Date().toLocaleDateString(Qt.locale(Settings.language), Locale.ShortFormat) }
                Row2 { label: qsTr("Formato de número"); value: { const l = Qt.locale(Settings.language); return ["1", "234", "567"].join(l.groupSeparator) + l.decimalPoint + "89" } }
            }
            Hint { width: parent.width; text: qsTr("El idioma se aplica al volver a iniciar sesión.") }
        } }
    }
    OverlayScroll { flick: pageFlick; edge: -15; insetTop: 2; insetBottom: 8 }
}
