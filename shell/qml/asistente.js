.pragma library
// Entendimiento del Asistente de BC OS: reglas propias en español, sin inteligencia artificial ni internet.
// entender(texto, ahora) → { orden: "…", … }. No hace nada por sí mismo: lo ejecuta AssistantCore.qml. Probado en tst_asistente.

var DIAS = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"]
var MESES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
var NUM = { un: 1, una: 1, uno: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9, diez: 10, once: 11, doce: 12, trece: 13, catorce: 14, quince: 15,
            dieciseis: 16, diecisiete: 17, dieciocho: 18, diecinueve: 19, veinte: 20, veinticinco: 25, treinta: 30, cuarenta: 40, cincuenta: 50, sesenta: 60, noventa: 90, cien: 100 }
var N = "(\\d+(?:[.,]\\d+)?|" + Object.keys(NUM).join("|") + ")"

// Minúsculas y sin tildes, letra a letra: los índices siguen valiendo para el texto original
function llano(s) {
    var de = "áàäâéèëêíìïîóòöôúùüûñç", a = "aaaaeeeeiiiioooouuuunc", o = ""
    for (var i = 0; i < s.length; i++) { var c = s[i].toLowerCase(), k = de.indexOf(c); o += k >= 0 ? a[k] : c.length === 1 ? c : s[i] }
    return o
}
function num(t) { return NUM[t] !== undefined ? NUM[t] : parseFloat(String(t).replace(",", ".")) }
function limpio(s) { return s.replace(/\s+/g, " ").replace(/^[\s,.:;¿¡"«]+|[\s,.:;?!"»]+$/g, "") }
function mayus(s) { return s.charAt(0).toUpperCase() + s.slice(1) }
function mas(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n, d.getHours(), d.getMinutes()) }

// «5 minutos», «una hora y media», «media hora», «1 h 20 min» → segundos (0 si no hay duración)
function duracion(n) {
    var m, s = 0, re = new RegExp("(?:^|[^a-z0-9])" + N + "\\s*(horas?|h|minutos?|min|segundos?|seg|s|dias?|semanas?)(\\s+y\\s+media)?(?![a-z])", "g")
    if (/(^|\s)media\s+hora/.test(n)) s += 1800
    if (/(tres cuartos de hora)/.test(n)) return 2700
    if (/(^|\s)cuarto\s+de\s+hora/.test(n)) s += 900
    while ((m = re.exec(n))) { var u = m[2][0] === "h" ? 3600 : m[2][0] === "m" ? 60 : m[2][0] === "d" ? 86400 : m[2].indexOf("sem") === 0 ? 604800 : 1; s += num(m[1]) * u + (m[3] ? u / 2 : 0); re.lastIndex -= 1 }
    return Math.round(s)
}

// Fecha y hora dichas en la frase: { fecha, dia (se dijo el día), hora (se dijo la hora), resto (la frase sin ellas) }
function cuando(orig, ahora) {
    var n = llano(orig), quita = [], d = null, dia = false, hora = false, m, part = ""
    function usa(re) { var x = re.exec(n); if (x) { quita.push([x.index, x.index + x[0].length]); n = n.substring(0, x.index) + x[0].replace(/[^ ]/g, "#") + n.substring(x.index + x[0].length) } return x }
    if ((m = usa(new RegExp("(^|\\s)(?:dentro de|en)\\s+((?:(?:" + N + "\\s*(?:horas?|h|minutos?|min|segundos?|seg|dias?|semanas?)|media hora|tres cuartos de hora|un cuarto de hora)(?:\\s+y\\s+media)?(?:\\s+y\\s+)?\\s*)+)(?![a-z])")))) {
        d = new Date(ahora.getTime() + duracion(m[2]) * 1000)
        return { fecha: d, dia: true, hora: !/dia|semana/.test(m[2]), resto: quitar(orig, quita) }
    }
    d = new Date(ahora.getFullYear(), ahora.getMonth(), ahora.getDate(), 9, 0)
    if (usa(/(^|\s)pasado manana(?![a-z])/)) { d = mas(d, 2); dia = true }
    // La hora primero: «mañana a las 9 de la mañana»
    if ((m = usa(new RegExp("(^|\\s)a\\s+las?\\s+" + N + "(?:(?::|\\.)(\\d\\d)|\\s+y\\s+(media|cuarto|" + N.slice(1, -1) + ")|\\s+menos\\s+(cuarto|" + N.slice(1, -1) + "))?(?:\\s*(?:h|horas))?(?:\\s*(?:de|por)\\s+la\\s+(manana|tarde|noche)|\\s*(am|pm|a\\. ?m\\.?|p\\. ?m\\.?))?(?![a-z0-9])")))) {
        var h = num(m[2]), mi = m[3] ? parseInt(m[3]) : m[4] ? (m[4] === "media" ? 30 : m[4] === "cuarto" ? 15 : num(m[4])) : 0
        if (m[5]) { mi = 60 - (m[5] === "cuarto" ? 15 : num(m[5])); h -= 1 }
        part = m[6] || (m[7] ? (m[7][0] === "p" ? "tarde" : "manana") : "")
        if (h <= 24 && mi < 60) { hora = true; if (h < 0) h = 11; d.setHours(h, mi) }
    } else if (usa(/(^|\s)(al|a) mediodia/)) { hora = true; d.setHours(12, 0); part = "ya" }
    else if (usa(/(^|\s)a medianoche/)) { hora = true; d = mas(d, 1); d.setHours(0, 0); part = "ya" }
    if (usa(/(^|\s)hoy(?![a-z])/)) dia = true
    if ((m = usa(/(^|\s)(esta|por la|de la)\s+(tarde|noche|manana)(?![a-z])/))) { part = part || m[3]; if (m[2] === "esta") dia = true; if (!hora) { hora = true; d.setHours(m[3] === "tarde" ? 17 : m[3] === "noche" ? 21 : 9, 0); part = "ya" } }
    if (!dia && usa(/(^|\s)manana(?![a-z])/)) { d = mas(d, 1); dia = true }
    if (!dia && (m = usa(new RegExp("(^|\\s)(?:para )?(?:el |este |el proximo |proximo )?(" + DIAS.join("|") + ")(?: que viene| proximo)?(?![a-z])")))) { var q = (DIAS.indexOf(m[2]) - d.getDay() + 7) % 7; d = mas(d, q === 0 ? 7 : q); dia = true }
    if (!dia && (m = usa(new RegExp("(^|\\s)(?:el |dia |el dia )?(\\d{1,2}|uno|primero) de (" + MESES.join("|") + ")(?: (?:de|del) (\\d{4}))?(?![a-z0-9])")))) {
        var y = m[4] ? parseInt(m[4]) : d.getFullYear(), f = new Date(y, MESES.indexOf(m[3]), isNaN(m[2]) ? 1 : parseInt(m[2]), d.getHours(), d.getMinutes())
        if (!m[4] && f < new Date(ahora.getFullYear(), ahora.getMonth(), ahora.getDate())) f.setFullYear(y + 1)
        d = f; dia = true
    }
    if (!dia && (m = usa(/(^|\s)(?:el )?(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?(?![0-9])/)) && parseInt(m[3]) <= 12) {
        var yy = m[4] ? parseInt(m[4]) + (m[4].length === 2 ? 2000 : 0) : d.getFullYear(), g = new Date(yy, parseInt(m[3]) - 1, parseInt(m[2]), d.getHours(), d.getMinutes())
        if (!m[4] && g < new Date(ahora.getFullYear(), ahora.getMonth(), ahora.getDate())) g.setFullYear(yy + 1)
        d = g; dia = true
    }
    if (!dia && (m = usa(/(^|\s)(?:el )?dia (\d{1,2})(?![0-9])/))) { var e = new Date(d.getFullYear(), d.getMonth(), parseInt(m[2]), d.getHours(), d.getMinutes()); if (e < new Date(ahora.getFullYear(), ahora.getMonth(), ahora.getDate())) e.setMonth(e.getMonth() + 1); d = e; dia = true }
    if (hora) {      // «a las 5» sin más es por la tarde; «a las 9» si ya han pasado, las próximas 9
        var hh = d.getHours()
        if ((part === "tarde" || part === "noche") && hh < 12 && hh > 0) d.setHours(hh + 12)
        else if (part === "noche" && hh === 12) { d = mas(d, 1); d.setHours(0) }
        else if (part === "" && hh > 0 && hh <= 7) d.setHours(hh + 12)
        else if (part === "" && hh < 12 && d <= ahora && new Date(d.getTime() + 432e5) > ahora) d.setHours(hh + 12)
        if (!dia && d <= ahora) d = mas(d, 1)
    }
    return { fecha: d, dia: dia, hora: hora, resto: quitar(orig, quita) }
}
function quitar(s, tramos) {
    tramos.sort(function (a, b) { return b[0] - a[0] })
    for (var i = 0; i < tramos.length; i++) s = s.substring(0, tramos[i][0]) + " " + s.substring(tramos[i][1])
    return limpio(s)
}

// ---- Cálculos y conversiones ---------------------------------------------------------------------------------
function operacion(n) {
    var e = " " + n + " "
    e = e.replace(/(\d+(?:[.,]\d+)?)\s*(?:%|por ciento)\s*(?:de|del)\s*(\d+(?:[.,]\d+)?)/g, "($1/100*$2)").replace(/raiz (?:cuadrada )?de\s*(\d+(?:[.,]\d+)?)/g, "($1^0,5)")
         .replace(/\bal cuadrado\b/g, "^2").replace(/\bal cubo\b/g, "^3").replace(/\belevado a(?: la)?\b/g, "^").replace(/\b(dividido (por|entre)|entre)\b/g, "/")
         .replace(/\b(multiplicado por|por)\b/g, "*").replace(/(\d)\s*x\s*(\d)/g, "$1*$2").replace(/\bmas\b/g, "+").replace(/\bmenos\b/g, "-")
         .replace(new RegExp("\\b(" + Object.keys(NUM).join("|") + ")\\b", "g"), function (x) { return NUM[x] })
    e = e.replace(/\s+/g, "")
    return /^[\d.,+\-*\/%^()]+$/.test(e) && /[+\-*\/%^]/.test(e) && /\d/.test(e) ? e : ""
}
var UNID = {}
function unidad(tipo, f, nombre, formas) { formas.split(" ").forEach(function (x) { UNID[x] = { t: tipo, f: f, n: nombre } }) }
unidad("largo", 1, "m", "m metro metros"); unidad("largo", 1000, "km", "km kilometro kilometros"); unidad("largo", 0.01, "cm", "cm centimetro centimetros"); unidad("largo", 0.001, "mm", "mm milimetro milimetros")
unidad("largo", 1609.344, "millas", "milla millas mi"); unidad("largo", 0.3048, "pies", "pie pies ft"); unidad("largo", 0.0254, "pulgadas", "pulgada pulgadas in"); unidad("largo", 0.9144, "yardas", "yarda yardas")
unidad("peso", 1, "g", "g gramo gramos"); unidad("peso", 1000, "kg", "kg kilo kilos kilogramo kilogramos"); unidad("peso", 453.59237, "libras", "libra libras lb"); unidad("peso", 28.349523, "onzas", "onza onzas oz"); unidad("peso", 1e6, "toneladas", "tonelada toneladas")
unidad("volumen", 1, "l", "l litro litros"); unidad("volumen", 0.001, "ml", "ml mililitro mililitros"); unidad("volumen", 3.785412, "galones", "galon galones"); unidad("volumen", 0.24, "tazas", "taza tazas")
unidad("tiempo", 1, "segundos", "segundo segundos"); unidad("tiempo", 60, "minutos", "minuto minutos"); unidad("tiempo", 3600, "horas", "hora horas"); unidad("tiempo", 86400, "días", "dia dias"); unidad("tiempo", 604800, "semanas", "semana semanas")
unidad("datos", 1, "MB", "mb megas megabytes"); unidad("datos", 1000, "GB", "gb gigas gigabytes"); unidad("datos", 1e6, "TB", "tb teras terabytes"); unidad("datos", 0.001, "KB", "kb kilobytes")
unidad("grados", "c", "°C", "celsius centigrados c"); unidad("grados", "f", "°F", "fahrenheit f"); unidad("velocidad", 1, "km/h", "km/h kmh"); unidad("velocidad", 1.609344, "mph", "mph")
function redondo(v) { var a = Math.abs(v), d = a >= 100 ? 1 : a >= 1 ? 2 : 4; return String(parseFloat(v.toFixed(d))).replace(".", ",") }
function conversion(n) {
    var m, v, a, b
    if ((m = new RegExp("(?:^|\\s)" + N + "\\s*(?:grados\\s+)?([a-z/]+)\\s+(?:a|en|son en)\\s+(?:grados\\s+)?([a-z/]+)$").exec(n))) { v = num(m[1]); a = UNID[m[2]]; b = UNID[m[3]] }
    else if ((m = new RegExp("cuant[oa]s?\\s+(?:grados\\s+)?([a-z/]+)\\s+(?:son|hay en|es|tiene|tienen)\\s+" + N + "\\s*(?:grados\\s+)?([a-z/]+)$").exec(n))) { v = num(m[2]); a = UNID[m[3]]; b = UNID[m[1]] }
    if (!a || !b || a.t !== b.t || a === b) return null
    var r = a.t !== "grados" ? v * a.f / b.f : a.f === b.f ? v : a.f === "c" ? v * 9 / 5 + 32 : (v - 32) * 5 / 9
    return { orden: "resultado", valor: redondo(r) + " " + b.n, detalle: redondo(v) + " " + a.n }
}

// ---- Órdenes ------------------------------------------------------------------------------------------------
var AJUSTES = [["wifi", /\bwi-? ?fi\b/], ["bluetooth", /\bbluetooth\b/], ["oscuro", /\bmodo (oscuro|noche)|tema oscuro|aspecto oscuro\b/], ["claro", /\b(modo|tema|aspecto) claro\b/], ["molestar", /\bno molestar|concentracion\b/]]
function entender(texto, ahora) {
    var orig = limpio(texto.replace(/^\s*(oye|hey|ey|por favor|porfa|asistente)[\s,]+/i, "").replace(/[\s,]+(por favor|porfa)\s*[.?!]*$/i, "")), n = llano(orig), m, w
    if (n === "") return { orden: "nada" }
    // Texto original del trozo final que casa con el grupo k
    function tal(x) { return limpio(orig.substring(n.length - x.length)) }
    if (/^(hola|buenas|buenos dias|buenas tardes|buenas noches|saludos|que tal|como estas)\b.{0,12}$/.test(n)) return { orden: "saludo" }
    if (/^(feliz|felices|felicidades|enhorabuena|es mi cumple|hoy es mi cumple|viva)/.test(n)) return { orden: "fiesta", cumple: /cumple/.test(n) && /mi /.test(n), texto: orig }
    if (/^(muchas )?gracias\b|^genial|^perfecto$|^vale$/.test(n)) return { orden: "gracias" }
    if (/que (mas )?(puedes|sabes) hacer|^ayuda$|en que (me )?(puedes )?ayuda/.test(n)) return { orden: "ayuda" }
    if (/quien eres|como te llamas|que eres/.test(n)) return { orden: "quien" }
    if (/temporizador|cuenta atras|^cronometra/.test(n)) {
        if (/^(cancela|para|quita|borra|deten|anula)/.test(n)) return { orden: "temporizador-cancelar" }
        if (/cuanto|queda|falta/.test(n) && !duracion(n)) return { orden: "temporizador-ver" }
        return { orden: "temporizador", segundos: duracion(n) }
    }
    if ((m = /^(?:recuerdame|acuerdame|avisame|recordarme|hazme acordar)\s+(.*)$/.exec(n))) {
        w = cuando(tal(m[1]), ahora); w.resto = w.resto.replace(/^(que|de que|de|para que|para)\s+/i, "")
        return { orden: "recordar", titulo: mayus(w.resto), fecha: w.dia || w.hora ? w.fecha : null, hora: w.hora }
    }
    if ((m = /^(?:anade|apunta|pon|agrega|mete|crea)\s+(.*?)\s+(?:a|en)\s+(?:mis |los |la |mi )?(?:lista de )?(?:recordatorios|lista|la compra|tareas)$/.exec(n))) return { orden: "recordar", titulo: mayus(limpio(orig.substr(n.indexOf(m[1], 3), m[1].length))), fecha: null }
    if ((m = /^(?:nuevo|crea(?:r)?(?: un)?|anade(?: un)?|pon(?:me)?(?: un)?) recordatorio\s*(?:para|de|:)?\s*(.*)$/.exec(n))) { w = cuando(tal(m[1]), ahora); return { orden: "recordar", titulo: mayus(w.resto.replace(/^(que|de|para)\s+/i, "")), fecha: w.dia || w.hora ? w.fecha : null, hora: w.hora } }
    if (/que recordatorios|mis recordatorios|recordatorios (tengo|pendientes)|que tengo (pendiente|que hacer)/.test(n)) return { orden: "recordatorios" }
    if ((m = /^(?:crea(?:r|me)?|anade|pon(?:me)?|agenda(?:me)?|programa(?:me)?|nuev[oa]|apunta(?:me)?|anota)\s+(?:un |una )?(?:nuev[oa] )?(evento|cita|reunion|comida|cena|quedada)\b\s*(.*)$/.exec(n)) || (m = /^(agenda(?:me)?)\s+(.*)$/.exec(n))) {
        w = cuando(tal(m[2]), ahora); var t = w.resto.replace(/^(que se llame|llamad[oa]|para|de|:)\s+/i, "").replace(/\s+(en|a) (el|mi|la) (calendario|agenda)$/i, "")
        if (m[1] !== "evento" && m[1].indexOf("agenda") !== 0) t = m[1] === "reunion" ? "Reunión " + t : mayus(m[1]) + " " + t
        return { orden: "evento", titulo: mayus(limpio(t)), fecha: w.fecha, hora: w.hora, dia: w.dia }
    }
    if ((m = /cuant[oa]s? (dias |semanas )?(?:faltan?|quedan?) (?:para|hasta) (?:el |la |las |los )?(.*)$/.exec(n))) {
        var f = null, y = ahora.getFullYear(), q = m[2], h0 = new Date(y, ahora.getMonth(), ahora.getDate())
        if (/navidad/.test(q)) f = [11, 25]; else if (/nochebuena/.test(q)) f = [11, 24]; else if (/nochevieja|fin de ano/.test(q)) f = [11, 31]; else if (/ano nuevo/.test(q)) f = [0, 1]; else if (/reyes/.test(q)) f = [0, 6]
        else if (/san valentin/.test(q)) f = [1, 14]; else if (/halloween/.test(q)) f = [9, 31]; else if (/verano/.test(q)) f = [5, 21]; else if (/primavera/.test(q)) f = [2, 20]; else if (/otono/.test(q)) f = [8, 22]; else if (/invierno/.test(q)) f = [11, 21]
        if (f) { f = new Date(y, f[0], f[1]); if (f < h0) f.setFullYear(y + 1) } else { w = cuando(q, ahora); if (w.dia) f = w.fecha }
        if (f) return { orden: "faltan", dias: Math.round((new Date(f.getFullYear(), f.getMonth(), f.getDate()) - h0) / 864e5), fecha: f, titulo: tal(m[2]) }
    }
    if (/que (tengo|hay|planes|eventos)|mi agenda|mis eventos|mi (dia|semana)$|proxim[oa] (evento|cita|reunion)/.test(n) && !/reproduc|sonando|bateria/.test(n)) {
        if (/semana/.test(n)) return { orden: "agenda", desde: ahora, dias: 7 }
        if (/proxim/.test(n)) return { orden: "agenda", desde: ahora, dias: 60, uno: true }
        w = cuando(orig, ahora); return { orden: "agenda", desde: w.dia ? w.fecha : ahora, dias: 1 }
    }
    if ((m = /^(?:crea|haz|toma|escribe|anota|apunta|nueva)(?:me)?\s+(?:una )?(?:nueva )?nota\s*(?:que diga|con|de que|de|:|que ponga)?\s*(.*)$/.exec(n)) || (m = /^(?:toma nota|nota|anota|apunta)(?:\s+(?:de que|de|que)|:)?\s+(.*)$/.exec(n))) return { orden: "nota", texto: mayus(tal(m[1])) }
    if ((m = conversion(n))) return m
    var cuenta = n.replace(/^(cuanto (?:es|son|da|vale|hace)|calcula(?:me)?|resultado de|cual es (?:el resultado de|la))\s+/, "")
    if ((m = operacion(cuenta))) return { orden: "calcular", expr: m, dicho: tal(cuenta) }
    if (/que hora|la hora$|^hora$/.test(n)) return { orden: "hora" }
    if (/que dia|que fecha|^fecha$|dia es hoy|estamos a/.test(n)) { w = cuando(orig, ahora); return { orden: "fecha", fecha: w.dia ? w.fecha : ahora, hoy: !w.dia || w.fecha.getDate() === ahora.getDate() && w.fecha.getMonth() === ahora.getMonth() } }
    if (/\btiempo (hace|hara|va)|que tiempo|temperatura|llov|lluvia|paraguas|\bclima\b|hace (frio|calor|sol)|prevision|el tiempo$/.test(n)) return { orden: "tiempo", lluvia: /llov|lluvia|paraguas/.test(n) }
    // Volumen y brillo: subir, bajar o un valor
    if ((m = /\b(volumen|sonido|brillo)\b/.exec(n)) || (m = /^(silencia|silencio|quita el silencio|mas alto|mas bajo)/.exec(n))) {
        var que = m[1] === "brillo" ? "brillo" : "volumen", pc = /(\d{1,3})\s*(?:%|por ciento)?/.exec(n)
        if (/silenci|quita el (sonido|volumen)/.test(n)) return { orden: "volumen", silencio: !/quita el silencio/.test(n) }
        if (/maximo|a tope|al 100/.test(n)) return { orden: que, valor: 1 }
        if (/minimo/.test(n)) return { orden: que, valor: que === "brillo" ? 0.05 : 0 }
        if (pc) return { orden: que, valor: Math.min(100, parseInt(pc[1])) / 100 }
        if (/^(sube|aumenta|mas)|mas alto/.test(n)) return { orden: que, paso: 0.1 }
        if (/^(baja|reduce|menos)|mas bajo/.test(n)) return { orden: que, paso: -0.1 }
        return { orden: que }
    }
    for (var i = 0; i < AJUSTES.length; i++) if (AJUSTES[i][1].test(n)) {
        var k = AJUSTES[i][0], off = /^(desactiva|quita|apaga|desconecta|sal del)/.test(n), on = /^(activa|pon|enciende|conecta|cambia|modo|usa|ponme)/.test(n)
        if (!off && !on) return { orden: "estado", que: k }
        return { orden: "ajuste", que: k === "claro" ? "oscuro" : k, valor: k === "claro" ? off : !off }
    }
    if (/bateria/.test(n)) return { orden: "bateria" }
    if (/^bloquea/.test(n)) return { orden: "sistema", que: "bloquear" }
    if (/^(apaga|apagar)( el| este)?( ordenador| equipo| pc)?$/.test(n)) return { orden: "sistema", que: "apagar" }
    if (/^(reinicia|reiniciar)( el| este)?( ordenador| equipo| pc)?$/.test(n)) return { orden: "sistema", que: "reiniciar" }
    if (/^(suspende|duerme|pon.* en reposo|reposo)/.test(n)) return { orden: "sistema", que: "reposo" }
    if (/captura( de pantalla)?$|pantallazo/.test(n)) return { orden: "sistema", que: "captura" }
    if (/vacia.*papelera/.test(n)) return { orden: "sistema", que: "papelera" }
    if (/que (suena|esta sonando|cancion)|como se llama (esta|la) cancion/.test(n)) return { orden: "musica", que: "titulo" }
    if (/^(pausa|para|deten|reanuda|continua|reproduce|play|dale al play)( la)?( musica| cancion| video)?$/.test(n)) return { orden: "musica", que: "play-pause" }
    if (/(siguiente|pasa|cambia).*(cancion|tema)|^siguiente$/.test(n)) return { orden: "musica", que: "next" }
    if (/(cancion|tema) anterior|^anterior$/.test(n)) return { orden: "musica", que: "previous" }
    if (/cara o cruz|lanza una moneda/.test(n)) return { orden: "moneda" }
    if (/(tira|lanza).*dado/.test(n)) return { orden: "dado" }
    if (/chiste/.test(n)) return { orden: "chiste" }
    if ((m = /^(?:busca|buscar|buscame|googlea)\s+(?:en (?:internet|la web|google|la red)\s+)?(.*?)(\s+en (?:internet|la web|google|la red))?$/.exec(n)) && (m[2] || /en (internet|la web|google|la red)|googlea/.test(n))) return { orden: "web", texto: limpio(orig.substr(n.lastIndexOf(m[1]), m[1].length)) }
    if ((m = /^(?:busca(?:me|r)?|encuentra(?:me)?|donde (?:esta|estan|tengo))\s+(?:el |la |los |las |mi |mis |un |una )?(?:(?:archivos?|documentos?|carpetas?|fotos?|imagen(?:es)?)\s*(?:de |llamad[oa]s? |que se llamen? |con )?)?(.*)$/.exec(n)) && m[1] !== "") return { orden: "archivos", texto: tal(m[1]) }
    if ((m = /^(?:abre|abrir|abreme|lanza|ejecuta|inicia|muestrame|ve a|entra en)\s+(?:el |la |los |las |mi |mis )?(?:app |aplicacion |programa )?(?:de )?(.*)$/.exec(n)) && m[1] !== "") return { orden: "abrir", texto: tal(m[1]) }
    if ((m = /^(?:cierra|cerrar|sal de)\s+(?:el |la |los |las )?(?:app |aplicacion |programa )?(?:de )?(.*)$/.exec(n)) && m[1] !== "") return { orden: /^sesion$/.test(m[1]) ? "sistema" : "cerrar", que: "sesion", texto: tal(m[1]) }
    if (/^(que|quien|como|donde|por que|cuando|cual|cuanto)\b/.test(n)) return { orden: "duda", texto: orig }
    return { orden: "nose", texto: orig }
}
