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
    title: pageName || qsTr("Ajustes del Sistema")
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
        // En un sobremesa, como en macOS, «Energía»
        { idx: 3, name: SystemStatus.hasBattery ? qsTr("Batería") : qsTr("Energía"), icon: SystemStatus.hasBattery ? "battery-level-100-fill-symbolic" : "preferences-system-power-fill-symbolic", c: SystemStatus.hasBattery ? Theme.green : Theme.orange },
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
        TextFade { id: r2v; width: Math.min(implicitWidth, Math.round(r2.width * 0.6)); height: implicitHeight; align: Text.AlignRight; elide: Text.ElideMiddle; font.family: Theme.fontFamily; font.pixelSize: Theme.gg ? 13 : 15; anchors.right: parent.right; anchors.rightMargin: Theme.gg ? 10 : 14; anchors.verticalCenter: parent.verticalCenter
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
        Rectangle { x: Math.round(gs.at * (gs.width - width)); anchors.verticalCenter: parent.verticalCenter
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
              Rectangle { visible: pb.dots.length > 0; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: pb.dots[Math.max(0, pb.current)] || "transparent"
                          border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.24), Qt.rgba(0, 0, 0, 0.16)) }      // sin filo, el blanco (y el negro en oscuro) no se veía
              TextFade { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, Math.round(Math.max(80, (pb.parent ? pb.parent.width : 600) * 0.6 - 28))); height: implicitHeight; wrap: Text.Wrap; lines: 2; elide: Text.ElideRight; align: Text.AlignRight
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
                        const l = popMenu.item.menu, p = mapToItem(l, m.x, m.y), i = p.x >= 0 && p.x <= l.width ? l.rowAt(p.y - l.pad) : -1
                        if (i !== l.current) moved = true
                        if (moved) l.pick(i) }
                    onReleased: if (moved) { const m = popMenu.item.menu; if (m.current >= 0) m.trigger(m.current); else popMenu.item.up = false } }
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
             source: "AccountSheet.qml"; onLoaded: item.topInset = Qt.binding(() => win.titlebarHeight) }
    // Hojas de Tiempo de uso: código, límites y apps permitidas. Al salir de sus páginas, el código se vuelve a pedir
    readonly property Item useSheet: useL.item
    readonly property bool usePart: win.page >= 30 && win.page <= 34
    onUsePartChanged: if (useL.item) useL.item.key = ""
    Loader { id: useL; anchors.fill: parent; z: 80; active: false; readonly property bool want: win.usePart; onWantChanged: if (want) active = true
             Component.onCompleted: { if (want) active = true; Usage.watch(); if (AppConfig.demo.indexOf("uso") === 0) Usage.demo() }
             source: "UsageSheet.qml"; onLoaded: item.topInset = Qt.binding(() => win.titlebarHeight) }
    // Menú de las opciones: se crea la primera vez que se abre uno
    Loader { id: popMenu; active: false; parent: win.contentItem; anchors.fill: parent; z: 900; source: "SettingsPopMenu.qml"
             function show(src, options, current, f) { active = true; item.show(src, options, current, f) } }
    // Marca de la opción elegida
    component Tick: Icon {
        property bool on: false
        opacity: on ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        name: "object-select-symbolic"; size: 20; color: Theme.accent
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
        width: Math.ceil(sbT.now.implicitWidth) + 22; height: 24; radius: 6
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
        Rectangle { visible: st.m.g === "reloj"; anchors.centerIn: parent; width: Math.round(13 * st.k); height: width; radius: width / 2
                    color: "transparent"; border.width: 1.4 * st.k; border.color: st.m.c || "white"
            Rectangle { x: 5.8 * st.k; y: 2.8 * st.k; width: 1.4 * st.k; height: 4.4 * st.k; radius: width / 2; color: st.m.c || "white" }
            Rectangle { x: 5.8 * st.k; y: 5.8 * st.k; width: 4 * st.k; height: 1.4 * st.k; radius: height / 2; color: st.m.c || "white" } }
        Rectangle { visible: st.m.g === "dock"; anchors.centerIn: parent; width: Math.round(14 * st.k); height: Math.round(11 * st.k); radius: 2.5 * st.k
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
        SidebarGlass { anchors.fill: parent; anchors.topMargin: -win.titlebarHeight; active: win.awake; z: -1 }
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
                            color: parent.sel ? (win.awake ? Theme.accent : Theme.tileFill) : modelData.hit && ma.containsMouse ? Theme.tileFill : win.awake ? Theme.off(Theme.accent) : Theme.clear
                            Behavior on color { ColorAnimation { duration: Theme.cFast } }
                            SymTile { visible: !modelData.hit; x: 9; anchors.verticalCenter: parent.verticalCenter; m: modelData }
                            TextFade { x: 36; width: parent.width - 42; align: Text.AlignLeft; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: modelData.name || ""; font.family: Theme.fontFamily
                                    font.pixelSize: modelData.hit ? 12 : 13; font.weight: parent.parent.sel ? Font.DemiBold : modelData.hit ? Font.Normal : Font.Medium
                                    color: parent.parent.sel && win.awake ? "white" : modelData.hit ? Theme.textSecondary : Theme.textPrimary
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
    // Abierta desde otra app en una sección concreta: la página baja hasta ella
    // Algo que se acaba de desplegar y no cabe: la página baja lo justo para verlo entero
    function uncover(it) { const y = it.mapToItem(pageFlick.contentItem, 0, 0).y, to = Math.min(y - 14, y + it.height + 14 - pageFlick.height); if (to > pageFlick.contentY + 1) { toSect.to = Math.max(0, Math.min(pageFlick.contentHeight - pageFlick.height, to)); toSect.restart() } }
    function revealIn(it) { const y = it.mapToItem(pageFlick.contentItem, 0, 0).y; toSect.to = Math.max(0, Math.min(pageFlick.contentHeight - pageFlick.height, y - 14)); toSect.restart() }
    NumberAnimation { id: toSect; target: pageFlick; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth }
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
    // Cada página está en su archivo: se carga la primera vez que se entra en ella y después se conserva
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

        Page { idx: 0; source: "SettingsGeneral.qml" }
        Page { idx: 6; source: "SettingsAppearance.qml" }
        Page { idx: 15; source: "SettingsAccessibility.qml" }
        Page { idx: 16; source: "SettingsMenuBar.qml" }
        Page { idx: 7; source: "SettingsDock.qml" }
        Page { idx: 8; source: "SettingsWallpaper.qml" }
        Page { idx: 10; source: "SettingsWifi.qml" }
        Page { idx: 11; source: "SettingsBluetooth.qml" }
        Page { idx: 12; source: "SettingsDisplays.qml" }
        Page { idx: 13; source: "SettingsKeyboard.qml" }
        Page { idx: 14; source: "SettingsDateTime.qml" }
        Page { idx: 9; source: "SettingsNotifications.qml" }
        Page { idx: 1; source: "SettingsSound.qml" }
        Page { idx: 2; source: "SettingsNetwork.qml" }
        Page { idx: 25; source: "SettingsVpn.qml" }
        Page { idx: 26; source: "SettingsFirewall.qml" }
        Page { idx: 27; source: "SettingsPrinters.qml" }
        Page { idx: 28; source: "SettingsBackup.qml" }
        Page { idx: 29; source: "SettingsAccounts.qml" }
        Page { idx: 30; source: "SettingsUsage.qml" }
        Page { idx: 31; source: "SettingsActivity.qml" }
        Page { idx: 32; source: "SettingsLimits.qml" }
        Page { idx: 33; source: "SettingsDowntime.qml" }
        Page { idx: 34; source: "SettingsAllowed.qml" }
        Page { idx: 3; source: "SettingsEnergy.qml" }
        Page { idx: 4; source: "SettingsUsers.qml" }
        Page { idx: 17; source: "SettingsUpdate.qml" }
        Page { idx: 20; source: "SettingsLogin.qml" }
        Page { idx: 21; source: "SettingsSnapshots.qml" }
        Page { idx: 22; source: "SettingsPerformance.qml" }
        Page { idx: 24; source: "SettingsNearby.qml" }
        Page { idx: 23; source: "SettingsFingerprint.qml" }
        Page { idx: 5; source: "SettingsAbout.qml" }
        Page { idx: 18; source: "SettingsStorage.qml" }
        Page { idx: 19; source: "SettingsLanguage.qml" }
    }
    OverlayScroll { flick: pageFlick; edge: -15; insetTop: 2; insetBottom: 8 }
}
