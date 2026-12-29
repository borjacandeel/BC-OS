import QtQuick
import QtQuick.Window
import BCShell

// Ventana de aplicación de BC (xdg-toplevel propio): barra de título con semáforo, arrastre y redimensionado por el compositor.
Window {
    id: win
    default property alias content: contentArea.data
    property alias titlebarContent: tbSlot.data
    property real titleShift: 0                 // título suelto: cuánto se aparta del centro (con barra lateral, el del contenido)
    property alias cover: coverSlot.data        // contenido a ventana completa
    readonly property alias corner: frame.radius
    property real topLight: darkTop ? 0 : 1; Behavior on topLight { NumberAnimation { duration: Theme.tSlower; easing.type: Easing.InOutQuad } }
    property bool darkTop: Theme.dark || allDark           // lo de arriba es oscuro (también en claro: editar una foto, «Reproduciendo»): brillo tenue
    property bool allDark: false                // la ventana entera es oscura aunque el aspecto sea claro (Cámara, Copias): su filo también
    property bool dialog: false                 // «Abrir», «Guardar»: ni se minimiza ni se amplía (botones en gris, como en macOS)
    property bool lights: true                  // sin semáforo: los paneles de Abrir y Guardar
    property bool covered: false                // con él a la vista, la barra solo deja el semáforo
    property int titlebarHeight: Theme.gg ? 52 : 44
    // Ancho de la barra lateral de borde a borde: el fundido bajo la barra de herramientas empieza a su derecha
    property real sidebarWidth: 0
    // Fundido bajo la barra de herramientas (desactivar en apps con un fondo continuo, como la Calculadora)
    property real veil: 0                       // una hoja abierta (0–1): el degradado de la barra se quita, no asoma sobre el velo
    property bool edgeFade: true
    property real edgeBlur: 1           // 0: solo la línea, sin difuminar lo de debajo (una foto quieta que empieza justo ahí)
    // Posición en pantalla (sway) para que el cristal de las barras laterales recorte el fondo correcto
    // Sombra de ventana tipo macOS dibujada por la propia app (sway por software no hace sombras; Hyprland sí)
    // La sombra no recibe el puntero: lo que hay detrás se puede pulsar
    function touchArea() { Quick.hitArea(win, sh) }
    onShChanged: touchArea()
    // Ninguna ventana nace más grande que el sitio entre la barra de menús y el Dock (en un portátil, Correo y Fotos quedaban debajo)
    function fitDesk() {
        const r = Quick.room(); if (!(r.width > 0)) return
        const w = Math.max(minimumWidth, r.width - 24 + 2 * sh), h = Math.max(minimumHeight, r.height - 24 + 2 * sh)
        if (width > w) width = w
        if (height > h) height = h
    }
    Component.onCompleted: { fitDesk(); touchArea() }
    readonly property int sh: Theme.gg && !Quick.realBlur && !win.zoomed && win.visibility !== Window.FullScreen && win.visibility !== Window.Maximized ? 32 : 0
    // Ampliada con el botón verde: sin margen para la sombra (sway no deja ventanas flotantes más grandes que la pantalla: con
    // los 32 px quedaba un hueco a la derecha)
    property bool zoomed: false
    readonly property real originX: Quick.windowPos.x
    readonly property real originY: Quick.windowPos.y
    Binding { target: Quick; property: "trackWindow"; value: Theme.gg && win.active }
    signal closeRequested()
    property bool canClose: true
    property var beforeClose: null              // () => bool: preguntar antes de cerrar (false: aún no)
    // Apps con varias ventanas (Correo): cerrar esta no cierra la app, y las órdenes de la barra de menús van a la última activa
    property bool quits: true
    property bool front: true
    // Activa a la vista: también con un menú de la barra o Spotlight abiertos, aunque el teclado lo tenga entonces el panel
    property bool awake: active
    function wake() { awake = active || (front && AppActions.held()); if (awake && !active) heldT.restart() }
    Timer { id: heldT; interval: 120; onTriggered: win.wake() }
    signal gone()
    // Cerrada con una copia a medias: la ventana se va, la copia acaba y avisa (en macOS el Finder tampoco la deja)
    property bool leaving: false
    Connections { target: Files; enabled: win.leaving; function onWorkChanged() { if (Files.working) byeL.stop(); else byeL.restart() } }
    Timer { id: byeL; interval: 300; onTriggered: { Notifications.push(qsTr("Archivos"), qsTr("Listo"), win.lastWork, "", 5000); lastL.start() } }
    Timer { id: lastL; interval: 400; onTriggered: Qt.quit() }
    property string lastWork: ""
    function bye() { if (quits && !Files.working) { Qt.quit(); return } win.visible = false; frame.opacity = 1; frame.scale = 1; if (quits) { lastWork = Files.workLabel; leaving = true } else gone() }
    visible: true
    color: "transparent"
    flags: Qt.FramelessWindowHint
    minimumWidth: Math.max(480, sidebarWidth + 460) + 2 * sh
    minimumHeight: 320 + 2 * sh

    // Con Hyprland el compositor ya anima abrir, cerrar y maximizar (en la GPU, sincronizado con la pantalla): la app no
    // anima nada por su cuenta. Antes había DOS animaciones superpuestas (la de la app dentro de la del compositor) y se
    // veía a tirones y más lento.
    readonly property bool compositorAnimates: typeof Quick !== "undefined" && Quick.realBlur
    onClosing: (c) => { c.accepted = false; win.closeRequested() }
    onCloseRequested: { if (!canClose) { Sounds.play("error"); return } if (beforeClose && !beforeClose()) return; if (quits) AppActions.leave(); if (Theme.reducedMotion || win.compositorAnimates) bye(); else closeAnim.start() }
    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: frame; property: "scale"; to: !Render.scaleAnimations ? 1 : (Theme.gg ? 0.92 : 0.94); duration: Theme.gg ? Theme.durWindowClose : 140; easing: Theme.springSmooth }
        NumberAnimation { target: frame; property: "opacity"; to: 0; duration: Theme.gg ? Theme.durWindowClose : 140 }
        onFinished: win.bye()
    }

    // Expandir / restaurar (pantalla completa o maximizar): la ventana «crece» hasta su nuevo tamaño en vez de saltar
    property int _lastVis: Window.Windowed
    onVisibilityChanged: (v) => {
        const big = v === Window.FullScreen || v === Window.Maximized, wasBig = _lastVis === Window.FullScreen || _lastVis === Window.Maximized
        if (big !== wasBig && !Theme.reducedMotion && !win.compositorAnimates && !WindowControl.smooth && frame.opacity > 0.5 && !closeAnim.running) expandAnim.restart()
        _lastVis = v
    }
    ParallelAnimation {
        id: expandAnim
        NumberAnimation { target: frame; property: "scale"; from: !Render.scaleAnimations ? 1 : 0.96; to: 1; duration: Theme.durFullscreen * 0.55; easing: Theme.springSmooth }
        NumberAnimation { target: frame; property: "opacity"; from: 0.82; to: 1; duration: Theme.durFullscreen * 0.4; easing: Theme.springSmooth }
    }

    Connections {
        target: AppActions
        function onActionInvoked(a) {
            if (!win.front) return
            if (a === "close") win.closeRequested()
            else if (a === "fullscreen") WindowControl.toggleFullscreen()
            else if (a === "minimize") win.minimizeAnimated()
        }
    }
    // Botón verde: al dejar el puntero encima, el panel saca el menú para organizar la ventana (como en macOS)
    property point greenSpot
    property bool greenShown: false
    function greenAsk(how) { greenDwell.stop(); greenShown = how === ""; Launcher.run("bc-ctl", ["green"].concat(how ? [how] : [], [Math.round(greenSpot.x) + "," + Math.round(greenSpot.y)])) }
    function greenLeft(how) { greenDwell.stop(); if (greenShown) Launcher.run("bc-ctl", ["green", how]); greenShown = false }
    Timer { id: greenDwell; interval: 700; onTriggered: win.greenAsk("") }
    // Minimizar: la ventana se encoge hacia el Dock y pasa al scratchpad de sway; al volver, se despliega.
    function minimizeAnimated() {
        if (dialog) return
        if (Theme.reducedMotion) { WindowControl.minimize(); return }
        // Golden Gate: el panel hace el efecto genio hacia el Dock (captura la ventana y la minimiza)
        // Si no puede (estilo clásico…), la propia ventana se encoge hacia el Dock dentro de su superficie
        if (Theme.gg && Render.genie && Launcher.run("bc-ctl", ["minimize"])) return
        // Su miniatura para el Dock (lo que deja ver macOS de una ventana minimizada): una imagen pequeña, una sola vez
        const k = Math.min(1, 480 / Math.max(1, frame.width))
        const ok = Theme.gg && frame.grabToImage((r) => { r.saveToFile(Quick.minShotPath()); minAnim.restart() },
                                                 Qt.size(Math.round(frame.width * k), Math.round(frame.height * k)))
        if (!ok) minAnim.restart()
    }
    onActiveChanged: { wake(); if (active) Quick.refreshWindowPos() }
    onWidthChanged: { touchArea(); zoomArrived(); if (zoomBack) zoomSettled.restart(); if (sized.ready) { resizing = true; sized.restart() } Quick.refreshWindowPos() }
    onHeightChanged: { touchArea(); if (zoomBack) zoomSettled.restart(); if (sized.ready) { resizing = true; sized.restart() } Quick.refreshWindowPos() }
    // Mientras se arrastra un borde, las imágenes hechas a medida (portadas, degradados, banderolas) se estiran y solo se
    // vuelven a generar al parar: rehacerlas en cada paso era lo que hacía ir a tirones en Música, la Tienda y Ajustes
    property bool resizing: false
    Timer { id: sized; property bool ready: false; interval: 160; running: true; onTriggered: { if (!ready) Layer.setOpaque(win, win.solid, frame.radius); ready = true; win.resizing = false } }
    HoverHandler { onHoveredChanged: if (hovered) Quick.refreshWindowPos() }   // sway no avisa si otra cosa la movió
    Connections { target: win; function onActiveChanged() { if (!win.active || frame.opacity >= 0.1) return
        frame.transformOrigin = Item.Bottom
        frame.scale = 1
        frame.opacity = 1
    } }
    SequentialAnimation {
        id: minAnim
        ScriptAction { script: frame.transformOrigin = Item.Bottom }
        ParallelAnimation {
            // Como el genio de macOS: arranca despacio y acelera hacia el Dock (gravedad), y se desvanece al final
            NumberAnimation { target: frame; property: "scale"; to: 0.18; duration: Theme.d(Theme.durMinimize * 0.6); easing.type: Easing.InQuad }
            NumberAnimation { target: frame; property: "opacity"; to: 0; duration: Theme.d(Theme.durMinimize * 0.6); easing.type: Easing.InQuart }
        }
        ScriptAction { script: WindowControl.minimize() }
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: win.closeRequested() }

    // Al arrastrar la ventana se «levanta»: sombra algo más marcada y un toque de transparencia, que vuelven con
    // suavidad al soltarla
    // Zoom (doble clic en la barra de título o botón verde): ocupa el sitio entre la barra de menús y el Dock; otra vez, vuelve
    // al tamaño y sitio de antes. Con animación de crecer (expandAnim)
    property var zoomBack: null
    property rect zoomGoal
    property bool zoomThere: false
    function toggleZoom() {
        if (dialog) return
        zoomThere = false
        if (zoomBack) {
            const b = zoomBack; zoomBack = null
            setZoomed(false)
            WindowControl.setGeometry(b.x, b.y, b.w, b.h)
        } else {
            const s = win.screen, bar = Math.round(30 * Math.max(0.7, Math.min(2.0, (s ? s.height : 1080) / 1080)))
            const a = WindowControl.zoomArea(Quick.windowArea, s ? Qt.rect(s.virtualX, s.virtualY + bar, s.width, s.height - bar) : Qt.rect(0, bar, 1280, 800 - bar))
            zoomBack = { x: Quick.windowPos.x, y: Quick.windowPos.y, w: win.width, h: win.height }
            zoomGoal = a
            // Sin el margen de la sombra mientras está ampliada: el marco ocupa justo ese sitio
            setZoomed(true)
            WindowControl.setGeometry(a.x, a.y, a.width, a.height)
        }
        if (!Theme.reducedMotion && !WindowControl.smooth) expandAnim.restart()
    }
    // Ampliada y luego movida, estirada o puesta en mosaico: ya no lo está. Recupera su sombra creciendo lo que ocupa el margen,
    // así el marco no se mueve del sitio
    function zoomSettle() {
        if (!zoomBack || zoomNext !== null || !win.visible) return
        const g = zoomGoal, p = Quick.windowPos
        if (Math.abs(p.x - g.x) <= 2 && Math.abs(p.y - g.y) <= 2 && Math.abs(win.width - g.width) <= 2 && Math.abs(win.height - g.height) <= 2) { zoomThere = true; return }
        if (!zoomThere || win.visibility === Window.FullScreen) return
        zoomThere = false; zoomBack = null
        setZoomed(false)
        const m = Theme.gg && !Quick.realBlur ? 32 : 0
        if (m) WindowControl.setGeometry(p.x - m, p.y - m, win.width + 2 * m, win.height + 2 * m, false)
    }
    Timer { id: zoomSettled; interval: 260; onTriggered: win.zoomSettle() }
    // Con el sway de BC el margen de la sombra se quita o se pone al llegar el tamaño nuevo: si no, la ventana daba un
    // respingo de 32 px dentro de su tamaño de antes
    property var zoomNext: null
    function setZoomed(on) { if (WindowControl.smooth) { zoomNext = on; zoomLate.restart() } else zoomed = on }
    function zoomArrived() { if (zoomNext !== null) { zoomed = zoomNext; zoomNext = null; zoomLate.stop() } }
    Timer { id: zoomLate; interval: 700; onTriggered: win.zoomArrived() }
    // Lo opaco de la ventana (sin sombra ni esquinas): el compositor se ahorra mezclarla y dibujar lo que tapa, en cada fotograma
    readonly property rect solid: frame.opacity === 1 && frame.scale === 1 && frame.color.a === 1 && win.visible && !win.compositorAnimates && frame.width > 200
                                  ? Qt.rect(win.sh + 1, win.sh + 1, frame.width - 2, frame.height - 2) : Qt.rect(0, 0, 0, 0)
    onSolidChanged: Layer.setOpaque(win, solid, frame.radius)
    property bool lifting: false
    Connections { target: Quick; function onWindowPosChanged() { if (win.zoomBack) zoomSettled.restart(); if (win.active && Quick.trackWindow) { win.lifting = true; liftOff.restart() } } }
    Timer { id: liftOff; interval: 220; onTriggered: win.lifting = false }
    ShadowFrame {
        visible: win.sh > 0
        anchors.fill: parent
        opacity: win.lifting ? 1 : (win.awake ? 0.85 : 0.5)
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
    }
    readonly property color rim: frame.border.color      // el filo de la ventana, para quien pinte encima de él
    Rectangle {
        id: frame
        anchors.fill: parent
        anchors.margins: win.sh
        radius: Theme.radiusWindow
        color: win.allDark ? "#101218" : Theme.gg && !win.awake ? Theme.windowBgInactive : Theme.windowFill
        border.width: 1
        // Mezclado con el fondo: en Qt 6.12 el relleno no llega bajo el borde y uno translúcido dejaba ver el escritorio
        border.color: win.allDark ? Qt.tint(color, Theme.blend(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(1, 1, 1, 0.6), Theme.firm)) : Qt.tint(color, Theme.blend(Theme.gg ? Theme.tone(Qt.rgba(1, 1, 1, 0.14), Qt.rgba(0, 0, 0, 0.16)) : Theme.hairline, Theme.tone(Qt.rgba(1, 1, 1, 0.6), Qt.rgba(0, 0, 0, 0.55)), Theme.firm))
        Behavior on color { ColorAnimation { duration: Theme.cHover } }
        clip: true
        // Por software se abre solo con fundido: escalar toda la ventana en cada fotograma cuesta mucha CPU
        scale: !Render.scaleAnimations || win.compositorAnimates ? 1 : (Theme.gg ? 0.94 : 0.97)
        opacity: win.compositorAnimates ? 1 : 0
        transformOrigin: Item.Center
        Component.onCompleted: { scale = 1; opacity = 1 }
        Behavior on scale { NumberAnimation { duration: Theme.dur(Theme.gg ? Theme.durWindowOpen : 220); easing: Theme.springSmooth } }
        Behavior on opacity { NumberAnimation { duration: Theme.dur(Theme.gg ? Theme.durWindowOpen * 0.8 : 180); easing: Theme.springSmooth } }

        // Pantalla completa: la barra de herramientas se oculta y el contenido ocupa todo; al llevar el puntero al borde
        // superior baja deslizándose por encima del contenido y se vuelve a ocultar al salir (como macOS)
        readonly property bool fs: win.visibility === Window.FullScreen
        property bool reveal: false
        onFsChanged: reveal = false
        onRevealChanged: if (reveal && !tbHover.hovered) hideBar.restart()
        MouseArea { id: hotTop; z: 4; width: parent.width; height: 3; visible: frame.fs && !frame.reveal; hoverEnabled: true
                    acceptedButtons: Qt.NoButton; onContainsMouseChanged: if (containsMouse) frame.reveal = true }
        Timer { id: hideBar; interval: 1200; onTriggered: frame.reveal = false }
        Rectangle {
            id: titlebar
            z: 2      // por encima del contenido: las barras laterales de borde a borde suben bajo el semáforo
            width: parent.width
            height: win.titlebarHeight
            y: frame.fs && !frame.reveal ? -height - 2 : 0
            Behavior on y { enabled: frame.fs; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
            HoverHandler { id: tbHover; onHoveredChanged: if (frame.fs) { if (hovered) hideBar.stop(); else hideBar.restart() } }
            Rectangle { visible: frame.fs; anchors.fill: parent; color: Theme.gg ? frame.color : "transparent"; z: -1
                        Line { anchors.bottom: parent.bottom; width: parent.width; color: Theme.separator } }
            color: Theme.gg ? "transparent" : Qt.rgba(1, 1, 1, 0.04)
            // Golden Gate: sin línea bajo la barra de herramientas; el contenido se funde bajo ella («scroll edge effect»)
            Line { visible: !Theme.gg; anchors.bottom: parent.bottom; width: parent.width; color: Theme.hairline }
            MouseArea { id: tlHover; visible: win.lights; x: 0; width: 90; height: parent.height; hoverEnabled: true; acceptedButtons: Qt.NoButton; z: 2 }
            MouseArea {
                anchors.fill: parent
                onPressed: { win.startSystemMove(); Quick.followWindowMove() }
                onReleased: Quick.refreshWindowPos()
                onDoubleClicked: win.toggleZoom()
            }
            Row {
                visible: win.lights
                x: Theme.gg ? Theme.trafficLeft + 4 : 16; anchors.verticalCenter: parent.verticalCenter; spacing: Theme.gg ? Theme.trafficGap : 9
                z: 3
                Repeater {
                    model: [{ c: Theme.close, a: 0, g: "×" }, { c: Theme.minimize, a: 1, g: "−" }, { c: Theme.zoom, a: 2, g: "⤢" }]
                    Rectangle {
                        readonly property int d: Theme.gg ? Theme.trafficSize : 14
                        readonly property bool off: win.dialog && modelData.a > 0
                        width: d; height: d; radius: d / 2
                        // Como macOS: al pulsar se oscurece; los símbolos aparecen con un fundido al acercar el puntero
                        color: off ? Theme.trafficInactive : tlMa.pressed ? Qt.darker(modelData.c, 1.28) : (!Theme.gg || win.awake || tlHover.containsMouse ? modelData.c : Theme.trafficInactive)
                        Behavior on color { ColorAnimation { duration: Theme.cPress } }
                        Text { anchors.centerIn: parent; opacity: Theme.gg && !parent.off && tlHover.containsMouse ? 1 : 0; visible: opacity > 0; text: modelData.g; color: Qt.rgba(0, 0, 0, tlMa.pressed ? 0.75 : 0.55)
                               Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                               font.pixelSize: parent.d - 2; font.weight: Font.Black }
                        MouseArea {
                            id: tlMa
                            enabled: !parent.off
                            anchors.fill: parent; anchors.margins: -3
                            readonly property bool green: Theme.gg && modelData.a === 2
                            acceptedButtons: green ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                            pressAndHoldInterval: 400
                            onPressed: if (green) win.greenLeft("off")
                            onPressAndHold: (m) => { m.accepted = green; if (green) win.greenAsk("menu") }
                            onClicked: (m) => { if (modelData.a === 0) win.closeRequested(); else if (modelData.a === 1) win.minimizeAnimated(); else if (m.button === Qt.RightButton) win.greenAsk("menu"); else win.toggleZoom() }
                            HoverHandler { enabled: tlMa.green; onHoveredChanged: { if (hovered && win.active) { win.greenSpot = tlMa.mapToItem(frame, tlMa.width / 2, tlMa.height / 2); greenDwell.restart() } else win.greenLeft("out") } }
                        }
                    }
                }
            }
            Text {
                visible: tbSlot.children.length === 0
                anchors.centerIn: parent; anchors.horizontalCenterOffset: win.titleShift
                text: win.title
                color: Theme.gg && !win.awake ? Theme.labelSecondary : Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.gg ? 13 : 15
                font.weight: Theme.gg ? Font.Bold : Font.DemiBold
            }
            Item { id: tbSlot; anchors.fill: parent; opacity: win.covered ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
        }

        Rectangle {
            visible: Theme.gg && win.edgeFade
            z: 1; x: frame.fs ? 0 : win.sidebarWidth; y: titlebar.y + titlebar.height; width: parent.width - x - 1; height: 8   // −1: sin tapar el filo derecho; 8: lo que queda quieto debajo empieza ahí
            opacity: frame.fs && !frame.reveal ? 0 : 1 - win.veil
            // Línea finísima bajo la barra, solo sobre el contenido (macOS 27)
            Line { width: parent.width; color: Theme.tone(Qt.rgba(1, 1, 1, 0.05), "#E5E5E5") }
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(frame.color.r, frame.color.g, frame.color.b, 0.85 * win.edgeBlur) }
                GradientStop { position: 1.0; color: Qt.rgba(frame.color.r, frame.color.g, frame.color.b, 0) }
            }
        }
        Item {
            id: contentArea
            anchors.top: parent.top
            anchors.topMargin: frame.fs ? 0 : win.titlebarHeight
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
        }
        // Vista que ocupa la ventana entera, bajo el semáforo (p. ej. «Reproduciendo» de Música)
        Item { id: coverSlot; z: 1; anchors.fill: parent }
        // Materiales del marco (Golden Gate), por encima del contenido y sin coger el puntero:
        //  · borde interior luminoso de 1 px en modo oscuro (el canto del panel atrapa la luz)
        //  · brillo especular en el canto superior: más intenso en el centro y apagado hacia los lados; se
        //    atenúa con la ventana inactiva, como el reflejo de las ventanas de macOS
        //  · volumen: la barra de herramientas recibe un leve degradado de luz de arriba abajo
        Rectangle {
            visible: Theme.gg && Theme.night > 0 && !frame.fs && win.visibility !== Window.Maximized; z: 10
            anchors.fill: parent; anchors.margins: 1; radius: Math.max(0, frame.radius - 1); color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, lit * Theme.night); property real lit: win.awake ? 0.05 : 0.03; Behavior on lit { NumberAnimation { duration: Theme.tFast } }
        }
        Line {
            visible: Theme.gg && !frame.fs; z: 10
            x: frame.radius; width: parent.width - 2 * frame.radius; y: Math.round(k) / k      // en el primer punto entero bajo el filo
            opacity: win.awake ? 0.9985 : 0.45
            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.22 + 0.68 * win.topLight) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
        Rectangle {
            visible: Theme.gg && !frame.fs; z: 1
            // Con las esquinas del marco: el «clip» de Qt es rectangular y, sin radio, el brillo asomaba en las esquinas
            width: parent.width; height: win.titlebarHeight; radius: frame.radius
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.035 + 0.245 * win.topLight) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
    }

    // Bordes de redimensionado (el compositor hace el trabajo).
    component Edge: MouseArea {
        property int edges: 0
        hoverEnabled: true
        onPressed: win.startSystemResize(edges)
    }
    // Bordes de redimensionado sobre el borde real de la ventana (con sombra propia hay 32 px transparentes alrededor):
    // franja de 12 px centrada en el borde, como en macOS, y las cuatro esquinas en diagonal
    readonly property int grip: 6
    Edge { edges: Qt.LeftEdge; x: win.sh - win.grip; y: win.sh + 14; width: 2 * win.grip; height: parent.height - 2 * win.sh - 28; cursorShape: Qt.SizeHorCursor }
    Edge { edges: Qt.RightEdge; x: parent.width - win.sh - win.grip; y: win.sh + 14; width: 2 * win.grip; height: parent.height - 2 * win.sh - 28; cursorShape: Qt.SizeHorCursor }
    Edge { edges: Qt.BottomEdge; x: win.sh + 14; y: parent.height - win.sh - win.grip; width: parent.width - 2 * win.sh - 28; height: 2 * win.grip; cursorShape: Qt.SizeVerCursor }
    Edge { edges: Qt.TopEdge; x: win.sh + 14; y: win.sh - win.grip; width: parent.width - 2 * win.sh - 28; height: win.grip + 2; cursorShape: Qt.SizeVerCursor }
    // Esquinas: zona de 22 px hacia dentro (el canto redondeado queda dentro del marco) y hasta 12 px hacia fuera, como
    // macOS, que deja coger la esquina aunque el puntero quede un poco fuera de la ventana
    readonly property int cIn: 22
    readonly property int cOut: Math.min(win.sh, 12)
    Edge { edges: Qt.RightEdge | Qt.BottomEdge; x: parent.width - win.sh - win.cIn; y: parent.height - win.sh - win.cIn; width: win.cIn + win.cOut; height: win.cIn + win.cOut; cursorShape: Qt.SizeFDiagCursor }
    Edge { edges: Qt.LeftEdge | Qt.BottomEdge; x: win.sh - win.cOut; y: parent.height - win.sh - win.cIn; width: win.cIn + win.cOut; height: win.cIn + win.cOut; cursorShape: Qt.SizeBDiagCursor }
    Edge { edges: Qt.LeftEdge | Qt.TopEdge; x: win.sh - win.cOut; y: win.sh - win.cOut; width: win.cIn + win.cOut; height: win.cIn + win.cOut; cursorShape: Qt.SizeFDiagCursor }
    Edge { edges: Qt.RightEdge | Qt.TopEdge; x: parent.width - win.sh - win.cIn; y: win.sh - win.cOut; width: win.cIn + win.cOut; height: win.cIn + win.cOut; cursorShape: Qt.SizeBDiagCursor }
}
