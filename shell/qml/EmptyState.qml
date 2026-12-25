import QtQuick
import BCShell

// Lista o carpeta vacía, como en macOS: símbolo grande y apagado, título y, si ayuda, qué hacer.
// Entra y se va con suavidad (shown), y si cambia lo que dice, primero se apaga lo de antes: nada de golpe.
//   EmptyState { anchors.centerIn: parent; shown: lista.count === 0; icon: …; title: …; note: … }
Column {
    id: es
    property bool shown: true
    property string icon: "folder-symbolic"
    property string title
    property string note: ""
    property real k: 1                  // 0,8 en paneles estrechos
    // Lo que se ve ahora (mientras se va, sigue diciendo lo mismo)
    property var seen: ["", "", ""]
    property bool ready: false
    readonly property var want: [icon, title, note]
    function same() { return seen[0] === want[0] && seen[1] === want[1] && seen[2] === want[2] }
    width: Math.min(360, parent ? parent.width - 32 : 360); spacing: 6 * k
    visible: opacity > 0; opacity: 0
    onShownChanged: Qt.callLater(step)
    onWantChanged: Qt.callLater(step)
    Component.onCompleted: { seen = want; opacity = shown ? 1 : 0; ready = true }
    function step() {
        if (!ready) return
        if (!shown || (!same() && opacity > 0)) { arrive.stop(); if (opacity > 0) leave.restart(); return }
        if (leave.running && !same()) return
        leave.stop(); if (!same()) seen = want
        if (opacity < 1) arrive.restart()
    }
    NumberAnimation { id: leave; target: es; property: "opacity"; to: 0; duration: Theme.tFast; easing.type: Easing.OutQuad; onFinished: es.step() }
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: es; property: "opacity"; to: 1; duration: Theme.tBase }
        NumberAnimation { target: sym; property: "scale"; from: Render.scaleAnimations ? 0.86 : 1; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
    }
    Item {
        id: sym
        anchors.horizontalCenter: parent.horizontalCenter; width: 64 * es.k; height: 62 * es.k
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: es.seen[0]; size: Math.round(52 * es.k); color: Theme.textSecondary; opacity: 0.62 }
    }
    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: es.seen[1]; color: Theme.textPrimary
           font.family: Theme.fontFamily; font.pixelSize: es.k < 1 ? 13 : 17; font.weight: Font.Bold; font.letterSpacing: Theme.track(es.k < 1 ? 13 : 17) }
    Text { visible: es.seen[2] !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: es.seen[2]; color: Theme.textSecondary
           font.family: Theme.fontFamily; font.pixelSize: es.k < 1 ? 11 : 13 }
}
