import QtQuick
import BCShell

// Modelo estable a partir de una lista de JS: en vez de volver a crear todas las filas a cada cambio, quita, pone y mueve
// solo las que cambian (así la lista puede animarlo). Cada fila recibe su clave `k`; sus datos, en map[k].
//   Keyed { id: kn; list: win.list; key: "id" }   …   model: kn.model   …   required property string k   →   kn.map[k]
QtObject {
    id: kd
    property var list: []
    property string key: "id"           // campo que identifica a cada elemento («» = el elemento mismo)
    property var scope: null            // función: de dónde sale la lista; si cambia (otra carpeta), se cambia entera sin animar
    property bool hold: false           // esperar (lo de antes se está apagando)
    property Item view: null            // la lista que lo enseña, si hay
    property int most: 60               // con más cambios que estos a la vez, entera
    property var map: ({})
    property bool quiet: true           // cambio entero: la lista no lo anima
    property var was
    property bool ready: false
    readonly property ListModel model: ListModel {}
    onListChanged: sync()
    onHoldChanged: sync()
    Component.onCompleted: { ready = true; sync() }

    function sync() {
        if (hold || !ready) return
        const l = list || [], keys = [], now = {}, s = scope ? scope() : ""
        for (let i = 0; i < l.length; ++i) {
            let k = String(key === "" ? l[i] : l[i][key])
            if (k in now) k += "#" + i
            now[k] = l[i]; keys.push(k)
        }
        const had = {}, n = model.count
        let changes = 0
        for (let i = 0; i < n; ++i) { const k = model.get(i).k; had[k] = 1; if (!(k in now)) ++changes }
        for (const k of keys) if (!(k in had)) ++changes
        // Lo que se va sigue teniendo datos mientras se apaga
        const m = {}
        if (Object.keys(map).length <= 2 * l.length + 100) Object.assign(m, map)
        else for (const k in had) m[k] = map[k]
        map = Object.assign(m, now)
        const whole = was === undefined || was !== s || changes > most || (view && !view.visible)
        was = s
        quiet = whole
        if (whole && changes) {
            model.clear()
            for (const k of keys) model.append({ k: k })
        } else {
            for (let i = n - 1; i >= 0; --i) if (!(model.get(i).k in now)) model.remove(i)
            for (let i = 0; i < keys.length; ++i) {
                if (i < model.count && model.get(i).k === keys[i]) continue
                let j = -1
                if (keys[i] in had) for (let x = i + 1; x < model.count; ++x) if (model.get(x).k === keys[i]) { j = x; break }
                if (j > 0) model.move(j, i, 1); else model.insert(i, { k: keys[i] })
            }
        }
        if (view && view.forceLayout) view.forceLayout()
        quiet = false
    }
}
