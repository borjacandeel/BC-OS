pragma Singleton
import QtQuick

// Menús globales (Golden Gate) de la app enfocada (app_id de sway):
//   [menú de la app en negrita] Archivo · Edición · Visualización · Ventana · Ayuda
// Elemento: { label, key, cmd, disabled, checked, items (submenú) } o { sep: true }.
// En las apps que no son de BC salen, por este orden:
//   1) sus propios menús, si los publican (GlobalMenu: GTK, Qt, Firefox, KDE…), con «Acerca de», «Ajustes…» y «Salir» en el
//      menú de la app y los de Ventana y Ayuda de BC, como hace macOS;
//   2) si no, los de su clase (terminal, navegador, reproductor, juego, documentos), con lo que la app sabe hacer de verdad:
//      las acciones de su .desktop, las que atiende por D-Bus (GTK 4) y, para lo demás, las teclas de siempre (bc-tecla).
QtObject {
    // «Terminal» es una sola app aunque la abra la de BC o una de las de respaldo: un icono y un punto en el Dock
    readonly property var terminals: ["bc-terminal", "com.mitchellh.ghostty", "Alacritty", "foot"]
    readonly property var names: ({
        "bc-files": qsTr("Archivos"), "bc-monitor": qsTr("Monitor de Actividad"), "bc-settings": qsTr("Ajustes del Sistema"),
        "bc-installer": qsTr("Instalar BC OS"), "bc-store": qsTr("Tienda"), "bc-calculator": qsTr("Calculadora"), "bc-notes": qsTr("Notas"), "bc-preview": qsTr("Vista previa"), "bc-photos": qsTr("Fotos"), "bc-backup": qsTr("Copias de seguridad"), "bc-passwords": qsTr("Contraseñas"), "bc-camera": qsTr("Cámara"), "bc-mail": qsTr("Correo"), "bc-contacts": qsTr("Contactos"), "bc-reminders": qsTr("Recordatorios"), "bc-calendar": qsTr("Calendario"), "bc-clock": qsTr("Reloj"), "bc-music": qsTr("Música"), "foot": qsTr("Terminal"), "Alacritty": qsTr("Terminal"), "com.mitchellh.ghostty": qsTr("Terminal"),
        "firefox": qsTr("Firefox"), "": qsTr("Archivos")
    })
    property var lookup: null           // nombre de una app instalada (lo pone la barra: este módulo no puede cargar el índice de apps)
    property var entry: null            // lo que se sabe de una app instalada: { id, kind, actions } (AppIndex)
    property bool battery: true         // en un sobremesa, la página de Ajustes se llama «Energía»
    property var books: ({})            // menús publicados por cada app: app_id → { menus, about, prefs, quit }
    property var skills: ({})           // acciones que atiende por D-Bus (GTK 4): app_id → [nombres]
    function learn(appId, menus) {
        const b = Object.assign({}, books)
        if (menus && menus.length) b[appId] = _book(menus); else delete b[appId]
        books = b
    }
    function learnSkills(appId, names) { const k = Object.assign({}, skills); k[appId] = names; skills = k }

    readonly property var _own: [["about", /^(acerca de|sobre|about)( |$)/i], ["prefs", /^(preferencias|ajustes|configuraci[oó]n|opciones|settings|preferences|options)(…| |$)/i], ["quit", /^(salir|quit|exit)( |$)/i]]
    function _is(m, list) { return list.indexOf((m.title || "").toLowerCase()) >= 0 }
    function _tidy(items) {
        const out = []
        for (const i of items) if (!i.sep || (out.length && !out[out.length - 1].sep)) out.push(i)
        if (out.length && out[out.length - 1].sep) out.pop()
        return out
    }
    function _book(menus) {
        const b = { menus: [], about: null, prefs: null, quit: null }
        for (const m of menus) {
            const items = (m.items || []).filter(i => {
                if (i.sep || i.items || i.top) return true
                for (const o of _own) if (!b[o[0]] && o[1].test(i.label)) { b[o[0]] = i; return false }
                return true
            })
            b.menus.push({ title: m.title, top: m.top, items: _tidy(items) })
        }
        return b
    }
    function _published(book) {
        const out = [], mine = windowMenu()
        let win = false, help = null
        for (const m of book.menus) {
            if (_is(m, ["ventana", "ventanas", "window", "windows"])) { win = true; out.push({ title: m.title, top: m.top, items: _tidy(mine.items.concat([sep], m.items)) }) }
            else if (_is(m, ["ayuda", "help"])) help = m
            else if (_is(m, ["edición", "editar", "edit"])) out.push({ title: m.title, top: m.top, items: _tidy(m.items.concat([sep], typing())) })
            else if (m.items.length || m.top !== undefined) out.push(m)
        }
        if (!win) out.push(mine)
        const h = helpMenu()
        out.push(help ? { title: help.title, top: help.top, items: _tidy([h.items[0]].concat(help.items, [sep], h.items.slice(1))) } : h)
        return out
    }
    // Una orden que la app atiende ella misma; si no la atiende, la tecla de siempre
    function _can(appId, names, combo) {
        const k = skills[appId] || []
        for (const n of names) if (k.indexOf(n) >= 0) return "ga:" + n
        return combo ? keys(combo) : ""
    }
    function _kind(appId) {
        if (/^(bc-terminal|foot|footclient|alacritty|com\.mitchellh\.ghostty|kitty|xterm|urxvt|org\.wezfurlong\.wezterm|org\.gnome\.(console|ptyxis|terminal))$/i.test(appId)) return "terminal"
        const e = entry ? entry(appId) : null
        return e && e.kind ? e.kind : ""
    }
    function typing() { return [ { label: qsTr("Empezar a dictar"), key: "Súper+F5", cmd: "bc:dictation" }, { label: qsTr("Emoji y símbolos"), key: "Ctrl+Súper+Espacio", cmd: "bc:emoji" } ] }
    function _external(appId) {
        const kind = _kind(appId), e = entry ? entry(appId) : null
        const close = { label: qsTr("Cerrar ventana"), key: "Súper+W", cmd: "bc:close:" }
        // Lo que la app ofrece en su .desktop («Ventana privada nueva», «Escribir un correo»…)
        const own = (e && e.actions ? e.actions : []).slice(0, 8).map(a => ({ label: a.name, cmd: "da:" + e.id + "/" + a.id }))
        const news = own.some(a => /ventana nueva|nueva ventana|new window/i.test(a.label))
        const zoom = [ { label: qsTr("Aumentar"), key: "Ctrl++", cmd: keys("-M ctrl -k plus -m ctrl") }, { label: qsTr("Reducir"), key: "Ctrl+-", cmd: keys("-M ctrl -k minus -m ctrl") },
                       { label: qsTr("Tamaño real"), key: "Ctrl+0", cmd: keys("-M ctrl -k 0 -m ctrl") } ]
        const file = (items) => ({ title: qsTr("Archivo"), items: _tidy(own.concat(own.length ? [sep] : [], items, [sep, close])) })
        // Las de ArtCraft: «Guardar como…» es F12 en dos (⇧⌘S les abre los estilos), PdfCraft no crea y LightCraft no guarda: importa
        const craft = (/^ai\.storyteller\.(word|grid|pdf|light)craft$/.exec(appId) || [])[1] || ""
        const fresh = news || craft === "pdf" ? [] : craft === "word" || craft === "grid" ? [ { label: qsTr("Nuevo documento"), key: "Ctrl+N", cmd: keys("-M ctrl -k n -m ctrl") } ]
                    : craft === "light" ? [ { label: qsTr("Nuevo álbum…"), key: "Ctrl+N", cmd: keys("-M ctrl -k n -m ctrl") }, { label: qsTr("Importar fotos…"), key: "Ctrl+Mayús+I", cmd: keys("-M ctrl -M shift -k i -m shift -m ctrl") } ] : [ { label: qsTr("Nueva ventana"), key: "Ctrl+N", cmd: _can(appId, ["new-window"], kind === "terminal" ? "-M ctrl -M shift -k n -m shift -m ctrl" : "-M ctrl -k n -m ctrl") } ]
        const f12 = craft === "word" || craft === "grid"
        const tail = [windowMenu(), helpMenu()]
        if (kind === "juego") return [file([])].concat(tail)
        if (kind === "terminal") return [ file(fresh),
            { title: qsTr("Edición"), items: [ { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "sway:exec bc-cmd c" }, { label: qsTr("Pegar"), key: "Ctrl+V", cmd: "sway:exec bc-cmd v" }, sep,
                                               { label: qsTr("Limpiar la pantalla"), key: "Ctrl+K", cmd: keys("-M ctrl -k l -m ctrl") }, sep ].concat(typing()) },
            viewMenu(zoom) ].concat(tail)
        if (kind === "reproductor") return [ file([ { label: qsTr("Abrir…"), key: "Ctrl+O", cmd: keys("-M ctrl -k o -m ctrl") } ]),
            { title: qsTr("Reproducción"), items: [ { label: qsTr("Reproducir o pausar"), key: "Espacio", cmd: keys("-k space") }, sep,
                                                    { label: qsTr("Avanzar"), key: "→", cmd: keys("-k Right") }, { label: qsTr("Retroceder"), key: "←", cmd: keys("-k Left") } ] },
            viewMenu([]) ].concat(tail)
        if (kind === "web") return [
            file(fresh.concat([ { label: qsTr("Nueva pestaña"), key: "Ctrl+T", cmd: keys("-M ctrl -k t -m ctrl") }, sep,
                                { label: qsTr("Guardar página…"), key: "Ctrl+S", cmd: keys("-M ctrl -k s -m ctrl") }, { label: qsTr("Imprimir…"), key: "Ctrl+P", cmd: keys("-M ctrl -k p -m ctrl") }, sep,
                                { label: qsTr("Cerrar pestaña"), key: "Ctrl+W", cmd: keys("-M ctrl -k w -m ctrl") } ])),
            editMenu(true),
            viewMenu([ { label: qsTr("Recargar"), key: "Ctrl+R", cmd: keys("-M ctrl -k r -m ctrl") }, sep ].concat(zoom)),
            { title: qsTr("Historial"), items: [ { label: qsTr("Atrás"), key: "Alt+←", cmd: keys("-M alt -k Left -m alt") }, { label: qsTr("Adelante"), key: "Alt+→", cmd: keys("-M alt -k Right -m alt") } ] },
            { title: qsTr("Marcadores"), items: [ { label: qsTr("Añadir a marcadores"), key: "Ctrl+D", cmd: keys("-M ctrl -k d -m ctrl") } ] } ].concat(tail)
        return [
            file(fresh.concat([ { label: qsTr("Abrir…"), key: "Ctrl+O", cmd: _can(appId, ["open", "open-file"], "-M ctrl -k o -m ctrl") }, sep,
                              ], craft === "light" ? [] : [
                                { label: qsTr("Guardar"), key: "Ctrl+S", cmd: _can(appId, ["save"], "-M ctrl -k s -m ctrl") },
                                { label: qsTr("Guardar como…"), key: f12 ? "F12" : "Ctrl+Mayús+S", cmd: _can(appId, ["save-as"], f12 ? "-k F12" : "-M ctrl -M shift -k s -m shift -m ctrl") }, sep ], [
                                { label: qsTr("Imprimir…"), key: "Ctrl+P", cmd: _can(appId, ["print"], "-M ctrl -k p -m ctrl") } ])),
            editMenu(true), viewMenu(zoom) ].concat(tail)
    }
    // Al revés: la app de BC que se llama así (los avisos llevan el nombre visible)
    function idOf(name) { for (const k in names) if (k !== "" && names[k] === name) return k; return "" }
    function nameFor(appId) {
        if (names[appId] !== undefined) return names[appId]
        const real = lookup ? lookup(appId) : ""; if (real) return real          // el nombre que la app se da a sí misma
        const base = appId.split(".").pop()
        return base.length > 0 ? base.charAt(0).toUpperCase() + base.slice(1) : names[""]
    }

    readonly property var sep: ({ sep: true })
    function keys(combo) { return "sway:exec bc-tecla " + combo }

    // Menú de la app (nombre en negrita)
    function appMenu(appId) {
        const n = nameFor(appId), own = (appId.indexOf("bc-") === 0 && appId !== "bc-terminal") || appId === "", book = books[appId] || {}
        // La orden de la propia app, con el texto de macOS
        const take = (k, names) => book[k] && !book[k].disabled ? book[k].cmd : own ? "" : _can(appId, names, "")
        const quit = appId === "" ? [] : [sep, { label: qsTr("Salir de %1").arg(n), key: "Ctrl+Q", cmd: own ? "app:close" : take("quit", ["quit"]) || "bc:close:" }]
        if (!own) return [
            { label: qsTr("Acerca de %1").arg(n), cmd: take("about", ["about", "show-about", "show-about-dialog"]) || "bc:aboutApp:" + appId }, sep,
            { label: qsTr("Ajustes…"), key: "Ctrl+,", cmd: take("prefs", ["preferences", "settings", "show-preferences"]), disabled: !take("prefs", ["preferences", "settings", "show-preferences"]) }, sep,
            { label: qsTr("Ocultar %1").arg(n), key: "Súper+H", cmd: "bc:hide" }, { label: qsTr("Ocultar otros"), key: "Súper+Alt+H", cmd: "bc:hideOthers" }, { label: qsTr("Mostrar todo"), cmd: "bc:showAll" }
        ].concat(quit)
        return [
            { label: qsTr("Acerca de %1").arg(n), cmd: appId === "" || appId === "bc-settings" ? "bc:about" : "bc:aboutApp:" + appId }, sep,
            { label: qsTr("Ajustes…"), key: "Ctrl+,", cmd: appId === "bc-passwords" || appId === "bc-camera" || appId === "bc-mail" || appId === "bc-contacts" ? "app:prefs" : appId !== "bc-settings" ? "sway:exec bc-shell --app settings" : "app:settings" },
            sep,
            { label: qsTr("Ocultar %1").arg(n), key: "Súper+H", cmd: "bc:hide", disabled: appId === "" },
            { label: qsTr("Ocultar otros"), key: "Súper+Alt+H", cmd: "bc:hideOthers", disabled: appId === "" },
            { label: qsTr("Mostrar todo"), cmd: "bc:showAll" }
        ].concat(quit)
    }

    function editMenu(external) {
        if (!external) return { title: qsTr("Edición"), items: [
            { label: qsTr("Deshacer"), key: "Ctrl+Z", disabled: true }, { label: qsTr("Rehacer"), key: "Ctrl+Mayús+Z", disabled: true }, sep,
            { label: qsTr("Cortar"), key: "Ctrl+X", cmd: "app:cut" }, { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "app:copy" },
            { label: qsTr("Pegar"), key: "Ctrl+V", cmd: "app:paste" }, { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: "app:selectAll" }, sep,
            { label: qsTr("Consultar en el diccionario"), key: "Ctrl+Súper+D", cmd: "app:lookUp" },
            { label: qsTr("Historial del portapapeles"), key: "Súper+Mayús+V", cmd: "bc:clipboard" },
            { label: qsTr("Empezar a dictar"), key: "Súper+F5", cmd: "bc:dictation" },
            { label: qsTr("Emoji y símbolos"), key: "Ctrl+Súper+Espacio", cmd: "bc:emoji" } ] }
        return { title: qsTr("Edición"), items: [
            { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: keys("-M ctrl -k z -m ctrl") },
            { label: qsTr("Rehacer"), key: "Ctrl+Mayús+Z", cmd: keys("-M ctrl -M shift -k z -m shift -m ctrl") }, sep,
            { label: qsTr("Cortar"), key: "Ctrl+X", cmd: keys("-M ctrl -k x -m ctrl") },
            { label: qsTr("Copiar"), key: "Ctrl+C", cmd: keys("-M ctrl -k c -m ctrl") },
            { label: qsTr("Pegar"), key: "Ctrl+V", cmd: keys("-M ctrl -k v -m ctrl") },
            { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: keys("-M ctrl -k a -m ctrl") }, sep,
            { label: qsTr("Buscar"), items: [ { label: qsTr("Buscar…"), key: "Ctrl+F", cmd: keys("-M ctrl -k f -m ctrl") },
                                              { label: qsTr("Buscar siguiente"), key: "Ctrl+G", cmd: keys("-M ctrl -k g -m ctrl") } ] },
            { label: qsTr("Historial del portapapeles"), key: "Súper+Mayús+V", cmd: "bc:clipboard" },
            { label: qsTr("Empezar a dictar"), key: "Súper+F5", cmd: "bc:dictation" },
            { label: qsTr("Emoji y símbolos"), key: "Ctrl+Súper+Espacio", cmd: "bc:emoji" } ] }
    }
    function windowMenu() {
        return { title: qsTr("Ventana"), items: [
            { label: qsTr("Minimizar"), key: "Súper+M", cmd: "bc:minimize:" },
            { label: qsTr("Zoom"), cmd: "bc:zoom" },
            { label: qsTr("Mover y redimensionar"), items: [
                { label: qsTr("Mitad izquierda"), cmd: "bc:tile:left" }, { label: qsTr("Mitad derecha"), cmd: "bc:tile:right" },
                { label: qsTr("Rellenar"), cmd: "bc:tile:fill" }, { label: qsTr("Centrar"), cmd: "bc:tile:center" } ] },
            { label: qsTr("Pantalla completa"), key: "Ctrl+Súper+F", cmd: "sway:fullscreen toggle" },
            { label: qsTr("Flotante"), key: "Súper+Mayús+F", cmd: "sway:floating toggle" }, sep,
            { label: qsTr("Mission Control"), key: "Ctrl+↑", cmd: "bc:mission" },
            { label: qsTr("Escritorio siguiente"), key: "Ctrl+→", cmd: "sway:exec swaymsg workspace next" },
            { label: qsTr("Traer todo al frente"), cmd: "bc:showAll" } ] }
    }
    function viewMenu(extra) {
        const items = extra.concat(extra.length ? [sep] : [])
        items.push({ label: qsTr("Mosaico automático"), key: "Súper+Mayús+Espacio", cmd: "bc:tiling", checked: tilingState })
        items.push({ label: qsTr("Pantalla completa"), key: "Ctrl+Súper+F", cmd: "sway:fullscreen toggle" })
        return { title: qsTr("Visualización"), items: items }
    }
    property bool tilingState: false
    function helpMenu() {
        // Como macOS: arriba, un campo para buscar en todos los menús de la app (MenuPopup lo dibuja y busca)
        return { title: qsTr("Ayuda"), items: [ { search: true }, { label: qsTr("Ayuda de BC OS"), cmd: "sway:exec xdg-open https://github.com/borjacandeel/BC-OS" },
                                                 { label: qsTr("Atajos de teclado"), cmd: "sway:exec bc-terminal -e less /etc/bc/atajos.txt" } ] }
    }

    function menusFor(appId) {
        if (appId === "bc-files") return [
            { title: qsTr("Archivo"), items: [
                { label: qsTr("Nueva ventana"), key: "Ctrl+N", cmd: "sway:exec bc-shell --app files" },
                { label: qsTr("Nueva carpeta"), key: "Ctrl+Mayús+N", cmd: "app:newFolder" },
                { label: qsTr("Nueva pestaña"), key: "Ctrl+T", cmd: "app:newTab" }, sep,
                { label: qsTr("Abrir"), key: "Ctrl+O", cmd: "app:open" },
                { label: qsTr("Vista rápida"), key: "Espacio", cmd: "app:quickLook" },
                { label: qsTr("Imprimir…"), key: "Ctrl+P", cmd: "app:print" }, sep,
                { label: qsTr("Etiquetas"), items: [
                    { label: qsTr("Rojo"), cmd: "app:tag:rojo" }, { label: qsTr("Naranja"), cmd: "app:tag:naranja" },
                    { label: qsTr("Amarillo"), cmd: "app:tag:amarillo" }, { label: qsTr("Verde"), cmd: "app:tag:verde" },
                    { label: qsTr("Azul"), cmd: "app:tag:azul" }, { label: qsTr("Morado"), cmd: "app:tag:morado" }, sep,
                    { label: qsTr("Quitar etiquetas"), cmd: "app:tag:" } ] }, sep,
                { label: qsTr("Duplicar"), key: "Ctrl+D", cmd: "app:duplicate" },
                { label: qsTr("Mover a la papelera"), key: "Ctrl+⌫", cmd: "app:trash" },
                { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [
                { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: "app:undo" }, sep,
                { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "app:copy" }, { label: qsTr("Pegar"), key: "Ctrl+V", cmd: "app:paste" },
                { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: "app:selectAll" }, sep,
                { label: qsTr("Renombrar"), key: "Intro", cmd: "app:rename" }, { label: qsTr("Vaciar papelera…"), cmd: "app:emptyTrash" } ] },
            viewMenu([
                { label: qsTr("Como iconos"), key: "Ctrl+1", cmd: "app:view-icons" }, { label: qsTr("Como lista"), key: "Ctrl+2", cmd: "app:view-list" },
                { label: qsTr("Como columnas"), key: "Ctrl+3", cmd: "app:view-columns" }, { label: qsTr("Como galería"), key: "Ctrl+4", cmd: "app:view-gallery" }, sep,
                { label: qsTr("Ordenar por"), items: [ { label: qsTr("Nombre"), cmd: "app:sort-nombre" }, { label: qsTr("Clase"), cmd: "app:sort-clase" }, { label: qsTr("Fecha de modificación"), cmd: "app:sort-fecha" },
                                                       { label: qsTr("Tamaño"), cmd: "app:sort-tamano" }, { label: qsTr("Etiquetas"), cmd: "app:sort-etiquetas" } ] },
                { label: qsTr("Usar grupos"), cmd: "app:sort-grupos" }, sep,
                { label: qsTr("Barra de pestañas"), cmd: "app:toggleTabs" }, { label: qsTr("Barra de ruta"), cmd: "app:togglePath" }, { label: qsTr("Barra de estado"), cmd: "app:toggleStatus" }, { label: qsTr("Ocultar barra lateral"), cmd: "app:toggleSidebar" },
                { label: qsTr("Mostrar vista previa"), key: "Ctrl+Shift+P", cmd: "app:togglePreview" },
                { label: qsTr("Mostrar u ocultar archivos ocultos"), key: "Ctrl+Mayús+.", cmd: "app:toggleHidden" } ]),
            { title: qsTr("Ir"), items: [
                { label: qsTr("Atrás"), key: "Ctrl+[", cmd: "app:back" }, { label: qsTr("Adelante"), key: "Ctrl+]", cmd: "app:forward" },
                { label: qsTr("Carpeta superior"), key: "Ctrl+↑", cmd: "app:up" }, sep,
                { label: qsTr("Inicio"), cmd: "app:go-home" }, { label: qsTr("Escritorio"), cmd: "app:go-desktop" },
                { label: qsTr("Documentos"), cmd: "app:go-documents" }, { label: qsTr("Descargas"), cmd: "app:go-downloads" },
                { label: qsTr("Imágenes"), cmd: "app:go-pictures" }, { label: qsTr("Música"), cmd: "app:go-music" },
                { label: qsTr("Papelera"), cmd: "app:go-trash" }, sep,
                { label: qsTr("Ir a la carpeta…"), key: "Ctrl+Mayús+G", cmd: "app:goTo" } ] },
            windowMenu(), helpMenu() ]
        if (appId === "bc-store") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Buscar software"), key: "Ctrl+F", cmd: "app:search" }, sep,
                                                { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            editMenu(false),
            viewMenu([ { label: qsTr("Resultados"), cmd: "app:modeSearch" }, { label: qsTr("Instaladas"), cmd: "app:modeInstalled" } ]),
            { title: qsTr("Tienda"), items: [ { label: qsTr("Actualizar sistema"), cmd: "app:update" } ] },
            windowMenu(), helpMenu() ]
        if (appId === "bc-settings") return [
            editMenu(false),
            viewMenu([ { label: qsTr("Wi-Fi"), cmd: "app:page10" }, { label: qsTr("Bluetooth"), cmd: "app:page11" }, { label: qsTr("Red"), cmd: "app:page2" }, { label: qsTr("VPN"), cmd: "app:page25" },
                       { label: battery ? qsTr("Batería") : qsTr("Energía"), cmd: "app:page3" }, sep,
                       { label: qsTr("General"), cmd: "app:page0" }, { label: qsTr("Accesibilidad"), cmd: "app:page15" }, { label: qsTr("Aspecto"), cmd: "app:page6" },
                       { label: qsTr("Barra de menús"), cmd: "app:page16" }, { label: qsTr("Escritorio y Dock"), cmd: "app:page7" },
                       { label: qsTr("Fondo de pantalla"), cmd: "app:page8" }, { label: qsTr("Pantallas"), cmd: "app:page12" }, sep,
                       { label: qsTr("Notificaciones"), cmd: "app:page9" }, { label: qsTr("Sonido"), cmd: "app:page1" }, sep,
                       { label: qsTr("Teclado"), cmd: "app:page13" }, { label: qsTr("Impresoras"), cmd: "app:page27" }, { label: qsTr("Usuarios"), cmd: "app:page4" } ]),
            windowMenu(), helpMenu() ]
        if (appId === "bc-calendar") return [
            { title: qsTr("Archivo"), items: [
                { label: qsTr("Evento nuevo"), key: "Ctrl+N", cmd: "app:newEvent" }, { label: qsTr("Calendario nuevo"), cmd: "app:newCalendar" },
                { label: qsTr("Suscribirse a un calendario…"), cmd: "app:subscribe" }, sep,
                { label: qsTr("Cuentas de internet…"), cmd: "app:accounts" }, sep, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [ { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: "app:undo" }, sep, { label: qsTr("Cortar"), key: "Ctrl+X", cmd: "app:cut" }, { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "app:copy" }, { label: qsTr("Pegar"), key: "Ctrl+V", cmd: "app:paste" }, sep, { label: qsTr("Buscar…"), key: "Ctrl+F", cmd: "app:search" } ] },
            viewMenu([ { label: qsTr("Por día"), key: "Ctrl+1", cmd: "app:view-dia" }, { label: qsTr("Por semana"), key: "Ctrl+2", cmd: "app:view-semana" }, { label: qsTr("Por mes"), key: "Ctrl+3", cmd: "app:view-mes" }, { label: qsTr("Por año"), key: "Ctrl+4", cmd: "app:view-ano" }, sep,
                       { label: qsTr("Anterior"), key: "←", cmd: "app:prev" }, { label: qsTr("Siguiente"), key: "→", cmd: "app:next" }, { label: qsTr("Ir a hoy"), key: "Ctrl+T", cmd: "app:today" }, sep, { label: qsTr("Actualizar calendarios"), key: "Ctrl+R", cmd: "app:refresh" } ]),
            windowMenu(), helpMenu() ]
        if (appId === "bc-reminders") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Recordatorio nuevo"), key: "Ctrl+N", cmd: "app:new" }, { label: qsTr("Lista nueva"), key: "Ctrl+Mayús+N", cmd: "app:newList" }, sep, { label: qsTr("Cuentas de internet…"), cmd: "app:accounts" }, sep, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [ { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: "app:undo" }, sep, { label: qsTr("Cortar"), key: "Ctrl+X", cmd: "app:cut" }, { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "app:copy" }, { label: qsTr("Pegar"), key: "Ctrl+V", cmd: "app:paste" }, sep, { label: qsTr("Marcar como completado"), key: "Ctrl+Mayús+C", cmd: "app:tick" }, { label: qsTr("Con indicador"), key: "Ctrl+Mayús+F", cmd: "app:flag" }, { label: qsTr("Ver detalles"), key: "Ctrl+I", cmd: "app:info" }, sep, { label: qsTr("Buscar…"), key: "Ctrl+F", cmd: "app:search" } ] },
            viewMenu([ { label: qsTr("Hoy"), key: "Ctrl+1", cmd: "app:view-hoy" }, { label: qsTr("Programados"), key: "Ctrl+2", cmd: "app:view-prog" }, { label: qsTr("Todos"), key: "Ctrl+3", cmd: "app:view-todos" }, { label: qsTr("Con indicador"), key: "Ctrl+4", cmd: "app:view-flag" }, { label: qsTr("Completados"), key: "Ctrl+5", cmd: "app:view-hecho" }, sep, { label: qsTr("Ver completados"), key: "Ctrl+Mayús+H", cmd: "app:done" }, { label: qsTr("Actualizar listas"), key: "Ctrl+R", cmd: "app:refresh" } ]),
            windowMenu(), helpMenu() ]
        if (appId === "bc-passwords") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Contraseña nueva…"), key: "Ctrl+N", cmd: "app:new" }, sep, { label: qsTr("Importar de Firefox"), cmd: "app:firefox" }, { label: qsTr("Importar un archivo…"), cmd: "app:import" }, { label: qsTr("Exportar todas…"), cmd: "app:export" }, sep, { label: qsTr("Cerrar con llave"), key: "Ctrl+L", cmd: "app:lock" }, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [ { label: qsTr("Copiar el usuario"), cmd: "app:copyUser" }, { label: qsTr("Copiar la contraseña"), key: "Ctrl+Mayús+C", cmd: "app:copyPass" }, { label: qsTr("Copiar el código"), key: "Ctrl+Alt+C", cmd: "app:copyCode" }, sep, { label: qsTr("Editar"), key: "Intro", cmd: "app:edit" }, { label: qsTr("Abrir la web"), cmd: "app:site" }, { label: qsTr("Eliminar"), key: "Supr", cmd: "app:trash" }, sep, { label: qsTr("Buscar"), key: "Ctrl+F", cmd: "app:search" } ] },
            viewMenu([ { label: qsTr("Todas"), key: "Ctrl+1", cmd: "app:view-todas" }, { label: qsTr("Códigos"), key: "Ctrl+2", cmd: "app:view-codigos" }, { label: qsTr("Wi-Fi"), key: "Ctrl+3", cmd: "app:view-wifi" }, { label: qsTr("Seguridad"), key: "Ctrl+4", cmd: "app:view-seguridad" }, { label: qsTr("Eliminadas"), key: "Ctrl+5", cmd: "app:view-eliminadas" } ]),
            windowMenu(), helpMenu() ]
        if (appId === "bc-mail") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Mensaje nuevo"), key: "Ctrl+N", cmd: "app:new" }, { label: qsTr("Buzón nuevo…"), cmd: "app:newBox" }, sep, { label: qsTr("Añadir una cuenta…"), cmd: "app:account" }, { label: qsTr("Buscar mensajes nuevos"), key: "Ctrl+Mayús+N", cmd: "app:check" }, sep, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [ { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: "app:undo" }, sep, { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: "app:selectAll" }, { label: qsTr("Buscar"), key: "Ctrl+F", cmd: "app:search" }, sep, { label: qsTr("Eliminar"), key: "Supr", cmd: "app:trash" }, { label: qsTr("Vaciar la papelera…"), cmd: "app:empty" } ] },
            viewMenu([ { label: qsTr("Agrupar en conversaciones"), cmd: "app:threads" }, { label: qsTr("Los más recientes, arriba"), cmd: "app:newest" }, { label: qsTr("Fotos en la lista"), cmd: "app:faces" }, { label: qsTr("Cargar siempre las imágenes de internet"), cmd: "app:images" }, sep,
                       { label: qsTr("Solo los no leídos"), key: "Ctrl+L", cmd: "app:unread" }, sep, { label: qsTr("Texto más grande"), key: "Ctrl++", cmd: "app:bigger" }, { label: qsTr("Texto más pequeño"), key: "Ctrl+-", cmd: "app:smaller" }, { label: qsTr("Tamaño real"), key: "Ctrl+0", cmd: "app:actual" } ]),
            { title: qsTr("Buzón"), items: [ { label: qsTr("Entrada"), key: "Ctrl+1", cmd: "app:view-entrada" }, { label: qsTr("VIP"), key: "Ctrl+2", cmd: "app:view-vip" }, { label: qsTr("Marcados"), key: "Ctrl+3", cmd: "app:view-marcados" }, { label: qsTr("No leídos"), key: "Ctrl+4", cmd: "app:view-sinleer" }, { label: qsTr("Hoy"), key: "Ctrl+5", cmd: "app:view-hoy" }, { label: qsTr("Borradores"), key: "Ctrl+6", cmd: "app:view-borradores" }, { label: qsTr("Enviados"), key: "Ctrl+7", cmd: "app:view-enviados" } ] },
            { title: qsTr("Mensaje"), items: [ { label: qsTr("Responder"), key: "Ctrl+R", cmd: "app:reply" }, { label: qsTr("Responder a todos"), key: "Ctrl+Mayús+R", cmd: "app:replyAll" }, { label: qsTr("Reenviar"), key: "Ctrl+Mayús+F", cmd: "app:forward" }, sep, { label: qsTr("Marcar como leído o no leído"), key: "Ctrl+Mayús+U", cmd: "app:seen" }, { label: qsTr("Marcar"), key: "Ctrl+Mayús+L", cmd: "app:flag" }, { label: qsTr("Archivar"), key: "Ctrl+E", cmd: "app:archive" }, { label: qsTr("Pasar a no deseado"), key: "Ctrl+Mayús+J", cmd: "app:junk" }, sep, { label: qsTr("Enviar"), key: "Ctrl+Mayús+D", cmd: "app:send" }, { label: qsTr("Adjuntar archivos…"), key: "Ctrl+Mayús+A", cmd: "app:attach" }, { label: qsTr("Mostrar el formato"), key: "Ctrl+T", cmd: "app:format" } ] },
            windowMenu(), helpMenu() ]
        if (appId === "bc-contacts") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Contacto nuevo"), key: "Ctrl+N", cmd: "app:new" }, { label: qsTr("Lista nueva…"), key: "Ctrl+Mayús+N", cmd: "app:newList" }, sep, { label: qsTr("Añadir una cuenta…"), cmd: "app:account" }, { label: qsTr("Importar…"), cmd: "app:import" }, { label: qsTr("Exportar tarjeta…"), cmd: "app:export" }, { label: qsTr("Exportar todos…"), cmd: "app:exportAll" }, sep, { label: qsTr("Guardar"), key: "Ctrl+S", cmd: "app:save" }, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [ { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: "app:undo" }, sep, { label: qsTr("Editar contacto"), key: "Ctrl+L", cmd: "app:edit" }, { label: qsTr("Eliminar contacto"), key: "Supr", cmd: "app:trash" }, sep, { label: qsTr("Buscar"), key: "Ctrl+F", cmd: "app:search" } ] },
            viewMenu([ { label: qsTr("Todos los contactos"), cmd: "app:view-todos" }, { label: qsTr("Cumpleaños"), cmd: "app:view-cumples" }, sep, { label: qsTr("Ordenar por apellidos"), cmd: "app:order-apellido" }, { label: qsTr("Ordenar por nombre"), cmd: "app:order-nombre" } ]),
            { title: qsTr("Tarjeta"), items: [ { label: qsTr("Ir a mi tarjeta"), cmd: "app:goMe" }, { label: qsTr("Esta es mi tarjeta"), cmd: "app:me" }, sep, { label: qsTr("Mostrar código QR…"), cmd: "app:qr" }, { label: qsTr("Buscar repetidos…"), cmd: "app:repeated" } ] },
            windowMenu(), helpMenu() ]
        if (appId === "bc-camera") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Disparar"), key: qsTr("Espacio"), cmd: "app:shoot" }, sep, { label: qsTr("Ver la última"), cmd: "app:last" }, { label: qsTr("Abrir la carpeta"), cmd: "app:folder" }, sep, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            viewMenu([ { label: qsTr("Vídeo"), key: "Ctrl+1", cmd: "app:mode-video" }, { label: qsTr("Foto"), key: "Ctrl+2", cmd: "app:mode-foto" }, { label: qsTr("Cuatro"), key: "Ctrl+3", cmd: "app:mode-cuatro" }, { label: qsTr("Código QR"), key: "Ctrl+4", cmd: "app:mode-codigo" }, sep,
                       { label: qsTr("Efectos"), key: "Ctrl+E", cmd: "app:effects" }, { label: qsTr("Imagen en espejo"), cmd: "app:mirror" }, { label: qsTr("Cuadrícula"), cmd: "app:grid" } ]),
            windowMenu(), helpMenu() ]
        if (appId === "bc-photos") return [
            { title: qsTr("Archivo"), items: [
                { label: qsTr("Importar…"), key: "Ctrl+Mayús+I", cmd: "app:import" }, { label: qsTr("Nuevo álbum"), key: "Ctrl+N", cmd: "app:newAlbum" }, sep,
                { label: qsTr("Compartir con un equipo cercano…"), cmd: "app:nearby" }, { label: qsTr("Mostrar en Archivos"), cmd: "app:show" }, { label: qsTr("Imprimir…"), key: "Ctrl+P", cmd: "app:print" }, sep,
                { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            { title: qsTr("Edición"), items: [
                { label: qsTr("Deshacer"), key: "Ctrl+Z", cmd: "app:undo" }, sep, { label: qsTr("Copiar"), key: "Ctrl+C", cmd: "app:copy" },
                { label: qsTr("Seleccionar todo"), key: "Ctrl+A", cmd: "app:selectAll" }, sep, { label: qsTr("Eliminar"), key: "Supr", cmd: "app:trash" } ] },
            { title: qsTr("Imagen"), items: [
                { label: qsTr("Editar"), key: "Intro", cmd: "app:edit" }, { label: qsTr("Girar"), key: "Ctrl+R", cmd: "app:rotate" }, { label: qsTr("Favorita"), key: ".", cmd: "app:fav" }, sep,
                { label: qsTr("Usar como fondo de pantalla"), cmd: "app:wall" }, { label: qsTr("Pase de diapositivas"), cmd: "app:slides" } ] },
            viewMenu([
                { label: qsTr("Años"), key: "Ctrl+1", cmd: "app:mode-anios" }, { label: qsTr("Meses"), key: "Ctrl+2", cmd: "app:mode-meses" }, { label: qsTr("Todas las fotos"), key: "Ctrl+3", cmd: "app:mode-todas" }, sep,
                { label: qsTr("Aumentar"), key: "Ctrl++", cmd: "app:zoomIn" }, { label: qsTr("Reducir"), key: "Ctrl+-", cmd: "app:zoomOut" }, { label: qsTr("Cuadradas o con su proporción"), cmd: "app:aspect" } ]),
            windowMenu(), helpMenu() ]
        if (appId === "bc-backup") return [
            { title: qsTr("Archivo"), items: [
                { label: qsTr("Restaurar"), key: "Ctrl+Intro", cmd: "app:restore" }, { label: qsTr("Restaurar toda la carpeta personal…"), cmd: "app:all" }, sep,
                { label: qsTr("Hacer copia ahora"), cmd: "app:backup" }, sep, { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            viewMenu([ { label: qsTr("Mostrar archivos ocultos"), key: "Ctrl+H", cmd: "app:hidden" } ]),
            { title: qsTr("Ir"), items: [
                { label: qsTr("Copia anterior"), key: "Re Pág", cmd: "app:older" }, { label: qsTr("Copia siguiente"), key: "Av Pág", cmd: "app:newer" }, { label: qsTr("Ahora"), key: "Fin", cmd: "app:now" } ] },
            windowMenu(), helpMenu() ]
        if (appId === "bc-monitor") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Cerrar ventana"), key: "Ctrl+W", cmd: "app:close" } ] },
            editMenu(false), viewMenu([]), windowMenu(), helpMenu() ]
        if (appId === "") return [
            { title: qsTr("Archivo"), items: [ { label: qsTr("Nueva ventana de Archivos"), key: "Ctrl+N", cmd: "sway:exec bc-shell --app files" },
                                                { label: qsTr("Nueva carpeta en el escritorio"), cmd: "bc:desktopNewFolder" },
                                                { label: qsTr("Nueva terminal"), key: "Ctrl+Intro", cmd: "sway:exec bc-terminal" } ] },
            editMenu(false),
            viewMenu([ { label: qsTr("Ordenar escritorio por nombre"), cmd: "bc:desktopSort" } ]),
            { title: qsTr("Ir"), items: [
                { label: qsTr("Inicio"), cmd: "sway:exec bc-shell --app files" },
                { label: qsTr("Aplicaciones"), cmd: "bc:launcher" } ] },
            windowMenu(), helpMenu() ]
        return books[appId] ? _published(books[appId]) : _external(appId)
    }

    // Menú del logo BC (equivalente al menú Apple)
    readonly property var systemItems: [
        { label: qsTr("Acerca de este equipo"), cmd: "bc:about" }, sep,
        { label: qsTr("Ajustes del Sistema…"), cmd: "sway:exec bc-shell --app settings" },
        { label: qsTr("Tienda…"), cmd: "sway:exec bc-shell --app store" }, sep,
        { label: qsTr("Forzar salida…"), key: "Ctrl+Alt+Esc", cmd: "bc:forcequit" }, sep,
        { label: qsTr("Reposo"), cmd: "bc:power:suspend" },
        { label: qsTr("Reiniciar…"), cmd: "bc:power:reboot" },
        { label: qsTr("Apagar…"), cmd: "bc:power:poweroff" }, sep,
        { label: qsTr("Bloquear pantalla"), key: "Ctrl+Súper+Q", cmd: "bc:lock" },
        { label: qsTr("Cerrar sesión…"), key: "Ctrl+Mayús+Q", cmd: "bc:power:logout" }
    ]
}
