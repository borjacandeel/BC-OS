// Bordes y líneas que caen en medio punto: sin gráfica pierden un lado o salen gordos y borrosos. Lo pasa abren.sh en cada app
(function () {
    const seen = {}, off = v => Math.abs(v - Math.round(v)) > 0.02
    function walk(i) {
        if (!i || !i.visible || i.opacity < 0.98 || i.scale !== 1 || i.rotation !== 0 || i.width === undefined) return
        if (i.toString().indexOf("QQuickRectangle") === 0 && i.width > 0 && i.height > 0) {
            // Negro de un punto es lo que contesta Qt cuando no se le ha puesto borde
            const p = i.mapToItem(null, 0, 0), edge = i.border.width > 0 && i.border.color.a > 0.02 && i.border.color.toString() !== "#000000"
            const line = Math.min(i.width, i.height) <= 1.5 && Math.max(i.width, i.height) > 20 && i.color.a > 0.02
            if (((edge && i.width >= 8) || line) && (off(p.x) || off(p.y) || off(i.width) || off(i.height))) {
                const from = []; for (let q = i.parent, k = 0; q && k < 5; ++k, q = q.parent) from.push(q.toString().split("(")[0].replace(/_QML.*/, ""))
                const t = i.width.toFixed(2) + "x" + i.height.toFixed(2) + " en " + p.x.toFixed(2) + "," + p.y.toFixed(2) + " " + from.join("<")
                if (!seen[t]) { seen[t] = 1; console.log("MEDIO PUNTO", edge ? "borde" : "línea", t) }
            }
        }
        for (let n = 0; n < i.children.length; ++n) walk(i.children[n])
    }
    if (typeof win !== "undefined") return walk(win.contentItem)
    // El panel: cuando lo que se abre ya ha llegado a su sitio
    const t = Qt.createQmlObject("import QtQuick; Timer {}", root); t.interval = 780; t.start()
    t.triggered.connect(() => { walk(root.contentItem); for (let n = 0; n < root.data.length; ++n) { const w = root.data[n]; if (w && w.contentItem && w.visible) walk(w.contentItem) } })
})()
