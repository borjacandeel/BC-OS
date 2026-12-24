import QtQuick
import BCShell

// Spotlight (Súper+Espacio): barra de vidrio centrada; resultados de apps, cálculos, acciones del sistema y archivos.
Item {
    id: sp
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    // macOS 27: barra de 520 pt muy redondeada y, debajo, los resultados en una tarjeta de vidrio aparte
    readonly property int barH: px(64)
    // Con resultados que se pueden previsualizar crece a la derecha: lista y vista previa en la misma tarjeta
    readonly property bool wide: results.some(r => r.kind === "file" || r.kind === "app")
    readonly property int listW: px(560)
    width: listW + (wide ? px(300) : 0)
    Behavior on width { enabled: sp.visible; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    // Como en macOS 27: la lista de resultados tiene un alto máximo y se desplaza por dentro
    readonly property real listH: Math.max(wide ? px(250) : 0, Math.min(rowsH, px(420)))
    readonly property real rowsH: drawn.slice(0, 14).reduce((h, r) => h + (r.kind === "header" ? px(26) : px(60)), 0)
    height: barH + (results.length ? px(12) + listH + px(16) : 0)
    property var results: []
    property int selected: 0
    // Lo que se ve en la tarjeta: al vaciar la búsqueda se apaga con lo que tenía, no en blanco
    property var drawn: []
    property bool still: false              // al abrir: todo a su sitio sin animar
    property real cardT: results.length > 0 ? 1 : 0
    Behavior on cardT { enabled: !sp.still; NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutQuad } }
    property real cardH: listH + px(16)
    Behavior on cardH { enabled: !sp.still && sp.cardT > 0.05; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
    onSelectedChanged: list.currentIndex = selected
    signal done()

    readonly property var actions: [
        { t: qsTr("Bloquear pantalla"), c: "bc:lock", k: ["bloquear", "lock"] },
        { t: qsTr("Cerrar sesión"), c: "bc:power:logout", k: ["cerrar sesion", "salir", "logout"] },
        { t: qsTr("Reiniciar"), c: "bc:power:reboot", k: ["reiniciar", "reboot"] },
        { t: qsTr("Apagar"), c: "bc:power:poweroff", k: ["apagar", "shutdown"] },
        { t: qsTr("Reposo"), c: "bc:power:suspend", k: ["reposo", "suspender", "dormir"] },
        { t: qsTr("Modo oscuro / claro"), c: "bc:appearance", k: ["oscuro", "claro", "aspecto", "modo"] },
        { t: qsTr("Asistente"), c: "bc:assistant", k: ["asistente", "preguntar", "siri"] },
        { t: qsTr("Mission Control"), c: "bc:mission", k: ["mission", "escritorios", "ventanas"] },
        { t: qsTr("Ajustes del Sistema"), c: "sway:exec bc-shell --app settings", k: ["ajustes", "configuracion", "preferencias"] },
        { t: qsTr("Vaciar papelera"), c: "bc:trash:empty", k: ["papelera", "vaciar"] }
    ]
    function norm(x) { const s = x.toLowerCase(); try { return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "") } catch (e) { return s } }
    function setText(t) { field.text = t }
    function reset() { still = true; field.text = ""; refresh(); drawn = []; rows.clear(); field.forceActiveFocus(); Qt.callLater(() => sp.still = false) }
    function refresh() {
        const q = field.text.trim(), out = []
        if (q.length === 0) { results = []; return }   // (los accesos de la derecha pueden rellenar la lista)
        const calc = Quick.calculate(q)
        if (calc !== "") out.push({ kind: "calc", title: calc, sub: q + " =", icon: "accessories-calculator" })
        for (const a of Apps.search(q).slice(0, 6)) out.push({ kind: "app", title: a.name, sub: qsTr("Aplicación"), iconPath: a.iconPath, id: a.id })
        const nq = norm(q)
        for (const a of actions) if (a.k.some(k => k.indexOf(nq) === 0 || nq.indexOf(k) === 0) || norm(a.t).indexOf(nq) >= 0) out.push({ kind: "action", title: a.t, sub: qsTr("Acción del sistema"), cmd: a.c })
        for (const f of Quick.fileResults) out.push({ kind: "file", title: f.name, sub: f.parent, path: f.path, dir: f.dir })
        // El mejor resultado es el que se llama como lo escrito: empieza así, luego alguna palabra empieza así, luego el resto
        const rank = r => { if (r.kind === "calc") return -1; const t = norm(r.title); return t.indexOf(nq) === 0 ? 0 : (" " + t).indexOf(" " + nq) >= 0 ? 1 : 2 }
        let best = 0
        for (let i = 1; i < out.length; i++) if (rank(out[i]) < rank(out[best])) best = i
        if (best > 0) out.unshift(out.splice(best, 1)[0])
        // Secciones como en macOS: «Mejor resultado» y luego cada tipo con su encabezado
        const names = { calc: qsTr("Calculadora"), app: qsTr("Aplicaciones"), action: qsTr("Acciones"), file: qsTr("Documentos") }
        const grouped = []
        if (out.length) { grouped.push({ kind: "header", title: qsTr("Mejor resultado") }); grouped.push(out[0]) }
        for (const k of ["calc", "app", "action", "file"]) {
            const g = out.slice(1).filter(r => r.kind === k)
            if (g.length) { grouped.push({ kind: "header", title: names[k] }); for (const r of g) grouped.push(r) }
        }
        // Si no cambia nada (p. ej. la búsqueda de archivos devuelve lo mismo), no se rehace la lista
        if (JSON.stringify(grouped) === JSON.stringify(results)) return
        results = grouped
        list.positionViewAtBeginning()
        selected = grouped.length > 1 ? 1 : 0
    }
    // Al escribir deprisa, una sola búsqueda por fotograma (antes, una por tecla: rehacía la lista entera cada vez)
    property bool _pending: false
    function refreshSoon() { if (_pending) return; _pending = true; Qt.callLater(() => { sp._pending = false; sp.refresh() }) }
    function stepSel(d) {
        let i = selected + d
        while (i >= 0 && i < results.length && results[i].kind === "header") i += d
        if (i >= 0 && i < results.length) selected = i
    }
    Connections { target: Quick; function onFilesChanged() { if (sp.visible) sp.refresh() } }
    Timer { id: fileDelay; interval: 30; onTriggered: Quick.searchFiles(field.text) }
    function run(r) {
        if (!r) return
        done()
        if (r.kind === "app") { if (!Apps.launch(r.id)) Notifications.push("BC OS", r.title, qsTr("No se pudo abrir la aplicación"), "", 4000) }
        else if (r.kind === "action") UiState.run(r.cmd)
        else if (r.kind === "file") Quick.open(r.path)
        else if (r.kind === "calc") Launcher.run("wl-copy", [r.title])
    }

    // Resplandor al abrir: halo suave del color de resalte que se enciende y se apaga alrededor de la barra
    // (tres anillos solapados con opacidad decreciente: sin shaders ni desenfoque)
    property real glow: 0
    onVisibleChanged: { if (visible) Quick.warmFiles(); if (visible && !Theme.reduced) glowAnim.restart(); else { glowAnim.stop(); glow = 0 } }
    SequentialAnimation {
        id: glowAnim
        NumberAnimation { target: sp; property: "glow"; from: 0; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
        NumberAnimation { target: sp; property: "glow"; to: 0; duration: 900; easing.type: Easing.InOutQuad }
    }
    Repeater {
        model: sp.glow > 0.01 ? 3 : 0
        Rectangle {
            // Anillos que se solapan hasta el borde de la barra: degradado continuo hacia fuera
            readonly property real m: px(3 + index * 4)
            x: -m; y: -m; width: sp.width + 2 * m; height: sp.barH + 2 * m; radius: height / 2
            color: "transparent"; border.width: m + 1; border.color: Theme.accent
            opacity: sp.glow * [0.38, 0.2, 0.1][index]
        }
    }
    Glass { width: parent.width; height: sp.barH; radius: height / 2; tintBoost: Theme.dark ? 0.2 : 0.55; shade: Theme.dark ? 0.9 : 0 }
    Glass { visible: opacity > 0; opacity: sp.cardT; y: sp.barH + px(12); width: parent.width; height: sp.cardH; radius: px(28); tintBoost: 0.4 }
    // Vista previa a la derecha del resultado elegido (como el panel de Spotlight en macOS): imagen, primeras líneas
    // de un texto o el icono grande de la app o carpeta, con nombre, tipo, tamaño y fecha. Aparece deslizándose.
    readonly property var cur: results[selected] || null
    readonly property bool canPreview: wide && cur !== null && cur.kind !== "header"
    // Al pasar de un resultado a otro, la vista previa se funde (y solo se prepara la de donde uno se para)
    property var seen: null
    readonly property string curKey: cur && cur.kind !== "header" ? cur.kind + "|" + cur.title + "|" + (cur.path || cur.id || "") : ""
    onCurKeyChanged: { if (curKey === "") return; if (pv.opacity < 0.05) pvSw.now(0); else pvSw.run(0) }
    Swap { id: pvSw; target: pvBody; onSwap: sp.seen = sp.cur }
    readonly property string ext: seen && seen.kind === "file" ? seen.title.split(".").pop().toLowerCase() : ""
    readonly property bool isImage: ["jpg", "jpeg", "png", "webp", "gif", "bmp", "svg"].indexOf(ext) >= 0
    readonly property bool isText: ["txt", "md", "qml", "js", "py", "sh", "c", "cpp", "h", "json", "conf", "ini", "lua", "rs", "css", "html", "xml", "csv", "log"].indexOf(ext) >= 0
    readonly property var info: seen && seen.kind === "file" && !seen.dir ? Quick.fileInfo(seen.path) : ({})
    Item {
        id: pv
        visible: opacity > 0.01
        opacity: sp.canPreview && sp.results.length > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
        x: sp.listW - px(8); y: sp.barH + px(12)
        width: sp.width - x; height: sp.cardH; clip: true
        Rectangle { x: 0; y: px(18); width: 1; height: parent.height - px(36); color: Theme.separator }
        MouseArea { anchors.fill: parent; enabled: pv.opacity > 0.5; onClicked: sp.run(sp.cur) }
        Item {
          id: pvBody
          anchors.fill: parent
          Item {
            id: pvTop
            x: px(20); y: px(20); width: px(268); height: parent.height - px(20) - meta.height - px(36)
            Image {
                opacity: sp.isImage && status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                anchors.fill: parent; fillMode: Image.PreserveAspectFit; asynchronous: true
                source: sp.isImage && sp.seen ? Quick.mini(sp.seen.path) : ""; sourceSize: Qt.size(px(520), px(520)); smooth: true
            }
            Rectangle {
                visible: sp.isText; width: parent.width; height: Math.min(parent.height, pvText.contentHeight + px(16)); radius: px(10); color: Theme.dark ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(1, 1, 1, 0.7); clip: true
                FontMetrics { id: pvFm; font: pvText.font }
                // Solo renglones enteros: ninguno queda partido por abajo
                Text { id: pvText; x: px(10); y: px(8); width: parent.width - px(20); wrapMode: Text.Wrap; color: Theme.label
                       maximumLineCount: Math.max(1, Math.floor((pvTop.height - px(16)) / (pvFm.height * 1.15 + 1))); elide: Text.ElideRight
                       text: sp.isText && sp.seen ? Files.textPreview(sp.seen.path, 1500) : ""
                       font.family: Theme.fontMono || "monospace"; font.pixelSize: px(10); lineHeight: 1.15 }
            }
            Image {
                visible: !sp.isImage && !sp.isText && sp.seen !== null && sp.seen.kind === "app"
                anchors.centerIn: parent; width: px(128); height: width; smooth: true; mipmap: true; asynchronous: true
                source: visible ? Theme.app(sp.seen.iconPath || ":/BCShell/apps/application-default.svg") : ""
                sourceSize: Qt.size(width, height)
            }
            Icon {
                visible: !sp.isImage && !sp.isText && sp.seen !== null && sp.seen.kind !== "app"
                anchors.centerIn: parent; size: px(96); color: sp.seen && sp.seen.dir ? Theme.accent : Theme.labelSecondary
                name: !sp.seen ? "" : sp.seen.kind === "action" ? "preferences-system-symbolic" : sp.seen.kind === "calc" ? "view-grid-symbolic" : sp.seen.dir ? "folder-symbolic" : "folder-documents-symbolic"
            }
        }
        Column {
            id: meta
            x: px(20); anchors.bottom: parent.bottom; anchors.bottomMargin: px(20); width: px(268); spacing: px(2)
            Text { width: parent.width; elide: Text.ElideMiddle; horizontalAlignment: Text.AlignHCenter; text: sp.seen ? sp.seen.title : ""
                   color: Theme.label; font.family: Theme.font; font.pixelSize: px(15); font.weight: Font.DemiBold }
            Text { width: parent.width; elide: Text.ElideMiddle; horizontalAlignment: Text.AlignHCenter; color: Theme.labelSecondary
                   font.family: Theme.font; font.pixelSize: px(12)
                   text: !sp.seen ? "" : sp.seen.kind === "app" ? qsTr("Aplicación") : sp.seen.kind !== "file" ? (sp.seen.sub || "") : sp.seen.dir ? qsTr("Carpeta") + " · " + sp.seen.sub
                         : [sp.info.kind ? sp.info.kind.charAt(0).toUpperCase() + sp.info.kind.slice(1) : "", sp.info.size].filter(x => x).join(" · ") }
            Rectangle { visible: sp.seen !== null && sp.seen.kind === "file" && !sp.seen.dir; width: parent.width; height: 1; color: Theme.separator }
            Text { visible: sp.seen !== null && sp.seen.kind === "file" && !sp.seen.dir; width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter
                   text: qsTr("Modificado: %1").arg(sp.info.changed || ""); color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11) }
            Text { visible: sp.seen !== null && sp.seen.kind === "file"; width: parent.width; elide: Text.ElideMiddle; horizontalAlignment: Text.AlignHCenter
                   text: sp.info.path || (sp.seen && sp.seen.sub ? sp.seen.sub : ""); color: Theme.labelTertiary; font.family: Theme.font; font.pixelSize: px(11) }
          }
        }
    }
    Icon { x: px(24); y: (sp.barH - height) / 2; name: Icons.search; size: px(22); color: Theme.labelSecondary }
    TextInput {
        cursorDelegate: TextCursor { glow: true }
        id: field
        x: px(58); width: parent.width - px(80); height: sp.barH
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.label; selectionColor: Theme.selection; selectedTextColor: color
        font.family: Theme.font; font.pixelSize: px(22); font.letterSpacing: Theme.track(px(24)); font.weight: Font.Normal
        focus: true
        onTextChanged: { sp.refreshSoon(); fileDelay.restart() }
        Keys.onEscapePressed: sp.done()
        Keys.onReturnPressed: sp.run(sp.results[sp.selected])
        Keys.onDownPressed: sp.stepSel(1)
        Keys.onUpPressed: sp.stepSel(-1)
        Text { x: 2; visible: field.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Búsqueda Spotlight"); color: Theme.labelTertiary; font: field.font }
    }
    // Accesos de la barra vacía (como en Tahoe/Golden Gate): Aplicaciones, Archivos, Acciones y Portapapeles
    Row {
        opacity: field.text.length === 0 ? 1 : 0; visible: opacity > 0
        Behavior on opacity { enabled: !sp.still; NumberAnimation { duration: Theme.tFast } }
        anchors.right: parent.right; anchors.rightMargin: px(14); y: (sp.barH - height) / 2; spacing: px(6)
        Repeater {
            model: [ { i: "view-app-grid-symbolic", t: qsTr("Aplicaciones"), c: "bc:launcher" },
                     { i: "folder-symbolic", t: qsTr("Archivos"), c: "sway:exec bc-shell --app files" },
                     { i: "preferences-system-symbolic", t: qsTr("Acciones"), c: "actions" },
                     { i: "edit-paste-symbolic", t: qsTr("Portapapeles"), c: "bc:clipboard" } ]
            Rectangle {
                required property var modelData
                width: px(34); height: width; radius: width / 2; color: qa.pressed ? Theme.fillPressed : qa.containsMouse ? Theme.fillHover : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Icon { anchors.centerIn: parent; name: modelData.i; size: px(16); color: Theme.label }
                MouseArea { id: qa; anchors.fill: parent; hoverEnabled: true
                            onClicked: { if (modelData.c === "actions") { sp.results = sp.actions.map(a => ({ kind: "action", title: a.t, sub: qsTr("Acción del sistema"), cmd: a.c })); sp.selected = 0 }
                                         else { sp.done(); UiState.run(modelData.c) } } }
            }
        }
    }
    // Las filas se conservan al escribir y solo cambian de contenido: rehacerlas en cada tecla costaba varios fotogramas
    ListModel { id: rows }
    function syncRows() {
        if (!results.length) return             // se queda lo último mientras la tarjeta se apaga
        drawn = results
        const n = Math.min(results.length, 14)
        if (rows.count > n) rows.remove(n, rows.count - n)
        for (let k = rows.count ? 2 : 4; k > 0 && rows.count < n; k--) rows.append({})
        if (rows.count < n) moreRows.restart()
        list.currentIndex = selected
    }
    Timer { id: moreRows; interval: 8; onTriggered: sp.syncRows() }   // las que faltan, dos por fotograma: ninguna tecla espera
    onResultsChanged: syncRows()
    ListView {
        id: list
        y: sp.barH + px(20); x: px(8); width: sp.listW - px(20); height: sp.cardH - px(16)
        opacity: sp.cardT; visible: opacity > 0; enabled: sp.results.length > 0
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.tFast; easing.type: Easing.OutQuad } }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Theme.tPress } }
        clip: true; boundsBehavior: Flickable.StopAtBounds; highlightMoveDuration: Theme.tFast
        interactive: contentHeight > height
        model: rows
        cacheBuffer: px(120)
        delegate: Rectangle {
            id: line
            required property int index
            readonly property var modelData: sp.drawn[index] || ({ kind: "header", title: "" })
            readonly property bool header: modelData.kind === "header"
            width: list.width; height: header ? px(26) : px(60); radius: px(16)
            Text { visible: parent.header; x: px(12); anchors.bottom: parent.bottom; anchors.bottomMargin: px(3); text: parent.modelData.title
                   color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.Bold }
            // macOS 27: la fila elegida se aclara (no se pinta en azul); título arriba y detalle gris debajo
            color: index === sp.selected && !header ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.07)) : (Theme.dark ? Qt.rgba(1, 1, 1, 0) : Qt.rgba(0, 0, 0, 0))
            Behavior on color { ColorAnimation { duration: Theme.tPress } }
            Image { visible: modelData.kind === "app"; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
                    x: px(12); anchors.verticalCenter: parent.verticalCenter; width: px(40); height: width
                    source: visible ? Theme.app(modelData.iconPath || ":/BCShell/apps/application-default.svg") : ""; sourceSize: Qt.size(96, 96); smooth: true; mipmap: true
                    asynchronous: true }   // la primera vez hay que dibujar cada icono ajeno: hasta 30 ms por icono
            Loader { active: line.modelData.kind === "app" && /^bc-(calendar|clock)\b/.test(line.modelData.id || ""); x: px(12); anchors.verticalCenter: parent.verticalCenter; width: px(40); height: width
                     sourceComponent: LiveIcon { width: px(40); height: width; appId: line.modelData.id || "" } }
            readonly property bool pic: modelData.kind === "file" && /\.(jpe?g|png|webp|gif|bmp|svg)$/i.test(modelData.title)
            Image { id: th; visible: parent.pic && status === Image.Ready; x: px(12); anchors.verticalCenter: parent.verticalCenter; width: px(40); height: width; fillMode: Image.PreserveAspectFit
                    asynchronous: true; smooth: true; source: parent.pic ? Quick.mini(modelData.path) : ""; sourceSize: Qt.size(96, 96) }
            Loader {
                active: line.modelData.kind !== "app" && !line.header && !th.visible
                x: px(12); anchors.verticalCenter: parent.verticalCenter; width: px(40); height: width
                sourceComponent: Rectangle {
                    readonly property var r: line.modelData
                    radius: px(10); color: Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)
                    Icon { anchors.centerIn: parent; size: px(22); color: Theme.label
                           name: r.kind === "file" ? (r.dir ? "folder-symbolic"
                                 : /\.(jpe?g|png|webp|gif|bmp|svg)$/i.test(r.title) ? "folder-pictures-symbolic"
                                 : /\.(mp3|flac|ogg|wav|m4a)$/i.test(r.title) ? "folder-music-symbolic"
                                 : /\.(mp4|mkv|webm|mov)$/i.test(r.title) ? "folder-videos-symbolic" : "folder-documents-symbolic")
                               : r.kind === "calc" ? "view-grid-symbolic" : "preferences-system-symbolic" }
                }
            }
            Column {
                visible: !parent.header; x: px(66); anchors.verticalCenter: parent.verticalCenter; width: parent.width - px(80); spacing: px(1)
                Text { width: parent.width; elide: Text.ElideRight; text: modelData.title; color: Theme.label; font.family: Theme.font
                       font.pixelSize: px(modelData.kind === "calc" ? 20 : 16); font.weight: modelData.kind === "calc" ? Font.DemiBold : Font.Normal }
                Text { visible: text !== ""; width: parent.width; elide: Text.ElideRight
                       text: modelData.sub || ""; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(13) }
            }
            MouseArea { anchors.fill: parent; hoverEnabled: true; enabled: !parent.header; onEntered: sp.selected = index; onClicked: sp.run(modelData) }
        }
    }
}
