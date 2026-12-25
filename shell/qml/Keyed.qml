import QtQuick
import BCShell

// Modelo estable a partir de una lista de JS: en vez de volver a crear todas las filas a cada cambio, quita, pone y mueve
// solo las que cambian (así la lista puede animarlo). Cada fila recibe su clave `k`; sus datos, en map[k].
//   Keyed { id: kn; list: win.list; key: "id" }   …   model: kn.model   …   required property string k   →   kn.map[k]
// Con `linger`, lo que se quita espera ese tiempo con `out` a true: da lugar a plegarlo (un Repeater borra al momento).
QtObject {
    id: kd
    property var list: []
    property string key: "id"           // campo que identifica a cada elemento («» = el elemento mismo)
    property var scope: null            // función: de dónde sale la lista; si cambia (otra carpeta), se cambia entera sin animar
    property bool hold: false           // esperar (lo de antes se está apagando)
    property Item view: null            // la lista que lo enseña, si hay
    property int linger: 0
    property int most: 60               // con más cambios que estos a la vez, entera
    property var map: ({})
    property bool quiet: true           // cambio entero: la lista no lo anima
    property var was
    property bool ready: false
    readonly property ListModel model: ListModel {}
    property Timer sweep: Timer { interval: kd.linger + 40; onTriggered: { for (let i = kd.model.count - 1; i >= 0; --i) if (kd.model.get(i).out) kd.model.remove(i) } }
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
        for (let i = 0; i < n; ++i) { const r = model.get(i); had[r.k] = 1; if (!(r.k in now) && !r.out) ++changes }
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
            for (const k of keys) model.append({ k: k, out: false })
        } else {
            for (let i = n - 1; i >= 0; --i) {
                const r = model.get(i)
                if (r.k in now) { if (r.out) model.setProperty(i, "out", false) }
                else if (linger <= 0) model.remove(i)
                else if (!r.out) { model.setProperty(i, "out", true); sweep.restart() }
            }
            let at = 0
            for (const k of keys) {
                while (at < model.count && model.get(at).out) ++at
                if (at >= model.count || model.get(at).k !== k) {
                    let j = -1
                    if (k in had) for (let x = at + 1; x < model.count; ++x) if (model.get(x).k === k) { j = x; break }
                    if (j > 0) model.move(j, at, 1); else model.insert(at, { k: k, out: false })
                }
                ++at
            }
        }
        // Si se queda vacía, forceLayout() la borra al momento, sin dejar que lo último se apague
        if (view && view.forceLayout && (whole || model.count > 0)) view.forceLayout()
        quiet = false
    }
}
