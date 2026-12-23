import QtQuick
import BCShell
import "asistente.js" as Entiende

// Asistente de BC OS: ejecuta lo que asistente.js entiende y lleva la conversación, los temporizadores y los avisos a
// una hora (se guardan: sobreviven a reiniciar). Todo ocurre en el equipo; solo «buscar en internet» abre el navegador.
Item {
    id: core
    visible: false
    property alias log: logModel          // [{ yo, texto, tipo, datos (JSON) }]
    property bool busy: false
    property var alerts: []                // [{ id, at (ms), text, timer }]
    signal closeRequested()
    signal party()                         // confeti por toda la pantalla
    readonly property var loc: Qt.locale(AppConfig.language)
    ListModel { id: logModel }
    function now() { return AppConfig.fixedTime !== "" ? new Date(AppConfig.fixedTime) : new Date() }
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
    function two(n) { return ("0" + n).slice(-2) }
    function key(d) { return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) }
    function hm(d) { return Settings.clock24 ? d.getHours() + ":" + two(d.getMinutes()) : d.toLocaleTimeString(loc, "h:mm ap") }
    function dayName(d) {
        const h = now(), k = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(h.getFullYear(), h.getMonth(), h.getDate())) / 864e5)
        return k === 0 ? qsTr("hoy") : k === 1 ? qsTr("mañana") : k === 2 ? qsTr("pasado mañana") : qsTr("el %1").arg(d.toLocaleDateString(loc, d.getFullYear() === h.getFullYear() ? Theme.dfmt("dddd d 'de' MMMM") : Theme.dfmt("d 'de' MMMM 'de' yyyy")))
    }
    function span(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), x = s % 60, o = []
        if (h) o.push(h === 1 ? qsTr("1 hora") : qsTr("%1 horas").arg(h)); if (m) o.push(m === 1 ? qsTr("1 minuto") : qsTr("%1 minutos").arg(m)); if (x) o.push(x === 1 ? qsTr("1 segundo") : qsTr("%1 segundos").arg(x))
        return o.length > 1 ? o.slice(0, -1).join(", ") + " " + qsTr("y") + " " + o[o.length - 1] : o[0] || qsTr("0 segundos")
    }
    function say(text, kind, data) { logModel.append({ yo: false, texto: text.replace(/\.\.$/, "."), tipo: kind || "", datos: JSON.stringify(data || {}) }) }
    function clear() { logModel.clear() }

    // ---- Avisos a una hora y temporizadores ----
    Component.onCompleted: { try { alerts = JSON.parse(Quick.readData("avisos") || "[]") } catch (e) { alerts = [] } arm() }
    function saveAlerts() { Quick.writeData("avisos", JSON.stringify(alerts)); arm() }
    function arm() { ring.stop(); if (alerts.length) { ring.interval = Math.max(50, Math.min(30000, Math.min.apply(null, alerts.map(a => a.at)) - Date.now())); ring.start() } }
    Timer {      // como mucho 30 s: tras una suspensión, el aviso sale enseguida
        id: ring
        onTriggered: {
            const t = Date.now(), due = core.alerts.filter(a => a.at <= t + 40)
            if (due.length) {
                core.alerts = core.alerts.filter(a => a.at > t + 40)
                // Un recordatorio ya hecho o borrado no avisa
                for (const a of due.filter(a => a.timer || Reminders.items.some(i => !i.done && i.title === a.text))) { Notifications.push(a.timer ? qsTr("Temporizador") : qsTr("Recordatorios"), a.timer ? qsTr("Se acabó el tiempo") : a.text, a.timer ? a.text : t - a.at > 120000 ? qsTr("Era a las %1").arg(core.hm(new Date(a.at))) : qsTr("Ahora"), a.timer ? "bc-clock" : "bc-reminders", 12000); Sounds.play("notify") }
                core.saveAlerts()
            } else core.arm()
        }
    }
    function alertAt(ms, text, timer) { alerts = alerts.concat([{ id: Date.now(), at: ms, text: text, timer: timer }]); saveAlerts() }

    // ---- Datos de otras apps ----
    function events(from, days) {
        let ev = []; try { ev = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) {}
        const a = key(from), b = key(new Date(from.getFullYear(), from.getMonth(), from.getDate() + days - 1))
        return ev.filter(e => e.date >= a && e.date <= b).sort((x, y) => (x.date + (x.time || "")).localeCompare(y.date + (y.time || "")))
    }
    function addEvent(title, date, time) {
        let ev = [], cals = null; try { ev = JSON.parse(Quick.readData("calendario") || "[]") } catch (e) {} try { cals = JSON.parse(Quick.readData("calendarios") || "null") } catch (e) {}
        const c = cals && cals.lista && cals.lista.length ? cals.lista[0] : { id: "casa", color: Theme.blue }
        ev.push({ id: Date.now(), date: date, title: title, time: time, dur: 60, days: 1, color: c.color, cal: c.id })
        ev.sort((a, b) => (a.date + a.time).localeCompare(b.date + b.time)); return Quick.writeData("calendario", JSON.stringify(ev))
    }
    function eventRows(l) { return l.map(e => ({ color: e.color, title: e.title, sub: cap(dayName(new Date(e.date + "T12:00:00"))) + (e.time ? " · " + e.time : "") })) }
    Connections { target: Quick; enabled: core.waitFiles !== ""
        function onFilesChanged() { const q = core.waitFiles; core.waitFiles = ""; filesT.stop(); core.busy = false; core.files(q) } }
    property string waitFiles: ""
    Timer { id: filesT; interval: 6000; onTriggered: { const q = core.waitFiles; core.waitFiles = ""; core.busy = false; core.files(q) } }
    function files(q) {
        const l = Quick.fileResults.slice(0, 5)
        if (l.length === 0) say(qsTr("No encuentro nada que se llame «%1».").arg(q))
        else say(l.length === 1 ? qsTr("He encontrado esto:") : qsTr("He encontrado %1 resultados:").arg(l.length), "archivos", { rows: l.map(f => ({ title: f.name, sub: f.parent, path: f.path, dir: f.dir })) })
    }
    function web(q) { Quick.open("https://duckduckgo.com/?q=" + encodeURIComponent(q)); closeRequested() }

    // ---- Preguntar ----
    property var queue: []
    onBusyChanged: if (!busy && queue.length) Qt.callLater(() => { if (!core.busy && core.queue.length) core.ask(core.queue.shift()) })
    function ask(text) {
        const t = text.trim(); if (t === "") return
        if (busy) { queue.push(t); return }          // se atiende al terminar lo anterior
        logModel.append({ yo: true, texto: t, tipo: "", datos: "{}" })
        busy = true; think.pending = t; think.start()
    }
    Timer { id: think; property string pending: ""; interval: Theme.reduced ? 1 : 380; onTriggered: { core.busy = false; core.run(Entiende.entender(pending, core.now())) } }
    readonly property var names: ({ wifi: qsTr("el Wi‑Fi"), bluetooth: qsTr("el Bluetooth"), oscuro: qsTr("el modo oscuro"), molestar: qsTr("No molestar") })
    function pct(v) { return Math.round(v * 100) + " %" }
    function run(r) {
        const h = now()
        switch (r.orden) {
        case "nada": return
        case "saludo": return say(h.getHours() < 6 || h.getHours() > 20 ? qsTr("¡Buenas noches! ¿En qué te ayudo?") : h.getHours() < 14 ? qsTr("¡Buenos días! ¿En qué te ayudo?") : qsTr("¡Buenas tardes! ¿En qué te ayudo?"))
        case "fiesta": party(); return say(r.cumple ? qsTr("¡Feliz cumpleaños! 🎉") : qsTr("¡Que lo celebres! 🎉"))
        case "gracias": return say(qsTr("¡De nada!"))
        case "quien": return say(qsTr("Soy el Asistente de BC OS. Funciono dentro de tu equipo, sin internet ni inteligencia artificial: entiendo órdenes concretas y no envío nada a nadie."))
        case "ayuda": return say(qsTr("Puedo hacer cosas como estas. Pulsa una para probar:"), "ideas", { ideas: [qsTr("¿Qué tengo mañana?"), qsTr("Recuérdame a las 18:00 llamar a casa"), qsTr("Temporizador de 10 minutos"), qsTr("¿Qué tiempo hace?"), qsTr("¿Cuánto es 15 % de 80?"), qsTr("20 millas a km"), qsTr("Activa el modo oscuro"), qsTr("Baja el volumen"), qsTr("Busca el archivo Notas"), qsTr("Abre Calendario")] })
        case "hora": return say(qsTr("Son las %1.").arg(hm(h)).replace(/las 1:/, "la 1:").replace(/^Son la/, "Es la"), "grande", { v: hm(h), sub: cap(h.toLocaleDateString(loc, Theme.dfmt("dddd d 'de' MMMM"))) })
        case "fecha": return say(cap(r.fecha.toLocaleDateString(loc, Theme.dfmt("dddd d 'de' MMMM 'de' yyyy"))) + ".")
        case "faltan": return say(r.dias === 0 ? qsTr("¡Es hoy!") : r.dias === 1 ? qsTr("Falta 1 día.") : qsTr("Faltan %1 días.").arg(r.dias), "grande", { v: r.dias, sub: cap(r.fecha.toLocaleDateString(loc, Theme.dfmt("dddd d 'de' MMMM 'de' yyyy"))) })
        case "calcular": { const v = Quick.calculate(r.expr); return v === "" ? say(qsTr("No puedo calcular eso.")) : say("", "grande", { v: v, sub: r.dicho.replace(/\*/g, "×").replace(/\//g, "÷") + " =", copy: v }) }
        case "resultado": return say("", "grande", { v: r.valor, sub: r.detalle + " =", copy: r.valor })
        case "temporizador": {
            if (r.segundos < 1 || r.segundos > 864000) return say(qsTr("¿De cuánto tiempo? Por ejemplo: «temporizador de 10 minutos»."))
            const end = Date.now() + r.segundos * 1000; alertAt(end, qsTr("Temporizador de %1").arg(span(r.segundos)), true)
            return say(qsTr("Hecho: %1 y contando.").arg(span(r.segundos)), "cuenta", { fin: end, total: r.segundos }) }
        case "temporizador-cancelar": { const n = alerts.filter(a => a.timer).length; alerts = alerts.filter(a => !a.timer); saveAlerts(); return say(n ? qsTr("Temporizador cancelado.") : qsTr("No hay ningún temporizador en marcha.")) }
        case "temporizador-ver": { const a = alerts.filter(x => x.timer).sort((x, y) => x.at - y.at)[0]; return a ? say(qsTr("Quedan %1.").arg(span(Math.max(0, Math.round((a.at - Date.now()) / 1000)))), "cuenta", { fin: a.at, total: 0 }) : say(qsTr("No hay ningún temporizador en marcha.")) }
        case "recordar":
            if (r.titulo === "") return say(qsTr("¿Qué quieres que te recuerde? Por ejemplo: «recuérdame a las 18:00 llamar a casa»."))
            Reminders.add(r.titulo)
            if (r.fecha && r.fecha > h) alertAt(r.fecha.getTime() + (AppConfig.fixedTime !== "" ? Date.now() - h.getTime() : 0), r.titulo, false)
            return say(r.fecha ? qsTr("Vale, te lo recuerdo %1 a las %2.").arg(dayName(r.fecha)).arg(hm(r.fecha)) : qsTr("Añadido a Recordatorios."), "filas", { app: "reminders", rows: [{ color: Theme.orange, title: r.titulo, sub: r.fecha ? cap(dayName(r.fecha)) + " · " + hm(r.fecha) : qsTr("Recordatorios") }] })
        case "recordatorios": { const l = Reminders.items.filter(i => !i.done); return l.length === 0 ? say(qsTr("No tienes nada pendiente.")) : say(l.length === 1 ? qsTr("Tienes 1 recordatorio pendiente:") : qsTr("Tienes %1 recordatorios pendientes:").arg(l.length), "filas", { app: "reminders", rows: l.slice(0, 6).map(i => ({ color: Theme.orange, title: i.title, sub: "" })) }) }
        case "evento": {
            if (r.titulo === "") return say(qsTr("¿Cómo se llama el evento? Por ejemplo: «crea un evento mañana a las 17:00 Dentista»."))
            const time = r.hora ? two(r.fecha.getHours()) + ":" + two(r.fecha.getMinutes()) : ""
            if (!addEvent(r.titulo, key(r.fecha), time)) return say(qsTr("No he podido guardarlo en el Calendario."))
            return say(qsTr("Lo he puesto en el Calendario."), "filas", { app: "calendar", rows: [{ color: Theme.blue, title: r.titulo, sub: cap(dayName(r.fecha)) + (time ? " · " + time : " · " + qsTr("todo el día")) }] }) }
        case "agenda": {
            let l = events(r.desde, r.dias); if (r.uno) { const t = key(h) + two(h.getHours()) + ":" + two(h.getMinutes()); l = l.filter(e => e.date + (e.time || "24") >= t).slice(0, 1) }
            const w = r.uno ? "" : r.dias === 7 ? qsTr("esta semana") : dayName(r.desde)
            return l.length === 0 ? say(r.uno ? qsTr("No tienes próximos eventos.") : qsTr("No tienes nada %1.").arg(w)) : say(r.uno ? qsTr("Lo próximo es:") : l.length === 1 ? qsTr("Tienes 1 evento %1:").arg(w) : qsTr("Tienes %1 eventos %2:").arg(l.length).arg(w), "filas", { app: "calendar", rows: eventRows(l.slice(0, 6)) }) }
        case "nota": { if (r.texto === "") return say(qsTr("¿Qué apunto? Por ejemplo: «apunta que el código es 42».")); Notes.reload(); const id = Notes.create(); Notes.save(id, r.texto); return say(qsTr("Apuntado en Notas."), "filas", { app: "notes", rows: [{ color: Theme.yellow, title: r.texto, sub: qsTr("Notas") }] }) }
        case "tiempo": {
            if (Weather.city === "") return say(qsTr("Aún no sé de qué ciudad. Elígela en el widget de Tiempo del escritorio."))
            Weather.active = true; if (!Weather.ready) { Weather.refresh(true); return say(qsTr("No tengo datos del tiempo todavía. Prueba en unos segundos.")) }
            const wet = Weather.hours.filter(x => /rain|showers|storm|snow/.test(x.icon)), n = Weather.now
            return say(r.lluvia ? (wet.length ? qsTr("Sí, se espera lluvia hacia las %1.").arg(new Date(wet[0].time).getHours() + ":00") : qsTr("No se espera lluvia en las próximas horas.")) : qsTr("%1 ° y %2 en %3.").arg(n.temp).arg(String(n.text).toLowerCase()).arg(Weather.city), "tiempo") }
        case "volumen": case "brillo": {
            const v = r.orden === "volumen", cur = v ? SystemStatus.volume : SystemStatus.brightness, name = v ? qsTr("Volumen") : qsTr("Brillo")
            if (v ? !SystemStatus.audioAvailable : !SystemStatus.hasBacklight) return say(v ? qsTr("Este equipo no tiene salida de sonido.") : qsTr("El brillo de esta pantalla no se puede cambiar desde aquí."))
            if (r.silencio !== undefined) { if (r.silencio !== SystemStatus.muted) SystemStatus.toggleMute(); return say(r.silencio ? qsTr("Silenciado.") : qsTr("Sonido activado.")) }
            if (r.valor === undefined && r.paso === undefined) return say(qsTr("%1: %2.").arg(name).arg(pct(cur)))
            const to = Math.max(v ? 0 : 0.05, Math.min(1, r.valor !== undefined ? r.valor : cur + r.paso))
            if (v) { if (SystemStatus.muted) SystemStatus.toggleMute(); SystemStatus.setVolume(to) } else SystemStatus.setBrightness(to)
            return say(qsTr("%1 al %2.").arg(name).arg(pct(to))) }
        case "estado": { const on = r.que === "wifi" ? SystemStatus.wifiEnabled : r.que === "bluetooth" ? SystemStatus.bluetoothOn : r.que === "molestar" ? SystemStatus.dnd : Theme.dark; return say(on ? qsTr("Tienes %1 activado.").arg(names[r.que] || names.oscuro) : qsTr("Tienes %1 desactivado.").arg(names[r.que] || names.oscuro)) }
        case "ajuste":
            if (r.que === "wifi") { if (!SystemStatus.hasWifi) return say(qsTr("Este equipo no tiene Wi‑Fi.")); SystemStatus.setWifi(r.valor) }
            else if (r.que === "bluetooth") { if (!SystemStatus.bluetoothAvailable) return say(qsTr("Este equipo no tiene Bluetooth.")); SystemStatus.setBluetooth(r.valor) }
            else if (r.que === "molestar") SystemStatus.dnd = r.valor
            else Settings.appearance = r.valor ? "dark" : "light"
            return say(r.valor ? qsTr("He activado %1.").arg(names[r.que]) : qsTr("He desactivado %1.").arg(names[r.que]))
        case "bateria": return say(!SystemStatus.hasBattery ? qsTr("Este equipo no tiene batería.") : SystemStatus.batteryCharging ? qsTr("%1 % y cargando.").arg(SystemStatus.batteryPercent) : qsTr("Queda un %1 % de batería.").arg(SystemStatus.batteryPercent))
        case "sistema": {
            if (r.que === "papelera") { UiState.run("bc:trash:empty"); return say(qsTr("Papelera vaciada.")) }
            const c = { bloquear: "bc:lock", apagar: "bc:power:poweroff", reiniciar: "bc:power:reboot", reposo: "bc:power:suspend", sesion: "bc:power:logout" }[r.que]
            closeRequested(); if (c) UiState.run(c); else Launcher.run("bc-screenshot", []); return }
        case "musica":
            Quick.refreshMedia()
            if (r.que === "titulo") return say(Quick.media.available ? qsTr("Suena «%1»%2.").arg(Quick.media.title).arg(Quick.media.artist ? qsTr(" de %1").arg(Quick.media.artist) : "") : qsTr("No está sonando nada."))
            if (!Quick.media.available) return say(qsTr("No hay nada reproduciéndose."))
            Quick.mediaCommand(r.que); return say(qsTr("Hecho."))
        case "moneda": return say(Math.random() < 0.5 ? qsTr("Ha salido cara.") : qsTr("Ha salido cruz."))
        case "dado": return say("", "grande", { v: 1 + Math.floor(Math.random() * 6), sub: qsTr("Dado") })
        case "chiste": { const j = [qsTr("—¿Cuál es el colmo de un informático? —Tener el corazón en modo suspendido."), qsTr("Hay 10 tipos de personas: las que entienden binario y las que no."), qsTr("—¿Qué le dice un bit a otro? —Nos vemos en el bus.")]; return say(j[Math.floor(Math.random() * j.length)]) }
        case "web": return web(r.texto)
        case "archivos": busy = true; waitFiles = r.texto; filesT.restart(); Quick.searchFiles(r.texto); return
        case "abrir": {
            const a = Apps.search(r.texto)[0]; if (!a) return say(qsTr("No encuentro ninguna app que se llame «%1».").arg(r.texto), "acciones", { web: r.texto })
            if (!Apps.launch(a.id)) return say(qsTr("No se pudo abrir %1.").arg(a.name)); closeRequested(); say(qsTr("Abriendo %1.").arg(a.name)); return }
        case "cerrar": {
            const a = Apps.search(r.texto)[0], id = a ? a.id.replace(/\.desktop$/, "") : r.texto.toLowerCase(), l = Sway.windows.filter(w => w.appId === id || String(w.appId).toLowerCase() === r.texto.toLowerCase())
            if (l.length === 0) return say(qsTr("%1 no está abierta.").arg(a ? a.name : "«" + r.texto + "»")); for (const w of l) Sway.closeWindow(w.id); return say(qsTr("He cerrado %1.").arg(a ? a.name : r.texto)) }
        case "duda": return say(qsTr("Eso no lo sé: no uso internet para responder. Puedo buscarlo en el navegador."), "acciones", { web: r.texto })
        }
        say(qsTr("Eso todavía no sé hacerlo."), "acciones", { web: r.texto || "", ayuda: true })
    }
}
