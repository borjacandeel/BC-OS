import QtQuick
import BCShell

// Lista o carpeta vacía, como en macOS: símbolo grande y apagado, título y, si ayuda, qué hacer.
// Entra con suavidad: nada de texto suelto de golpe en medio de la ventana.
Column {
    id: es
    property string icon: "folder-symbolic"
    property string title
    property string note: ""
    property real k: 1                  // 0,8 en paneles estrechos
    width: Math.min(340, parent ? parent.width - 32 : 340); spacing: 6 * k
    onVisibleChanged: if (visible && !Theme.reduced) arrive.restart()
    ParallelAnimation {
        id: arrive
        NumberAnimation { target: es; property: "opacity"; from: 0; to: 1; duration: Theme.tBase }
        NumberAnimation { target: sym; property: "scale"; from: 0.86; to: 1; duration: Theme.tSlow; easing: Theme.springSmooth }
    }
    Item {
        id: sym
        anchors.horizontalCenter: parent.horizontalCenter; width: 64 * es.k; height: 62 * es.k
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: es.icon; size: Math.round(52 * es.k); color: Theme.textSecondary; opacity: 0.62 }
    }
    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: es.title; color: Theme.textPrimary
           font.family: Theme.fontFamily; font.pixelSize: es.k < 1 ? 13 : 17; font.weight: Font.Bold; font.letterSpacing: Theme.track(es.k < 1 ? 13 : 17) }
    Text { visible: es.note !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: es.note; color: Theme.textSecondary
           font.family: Theme.fontFamily; font.pixelSize: es.k < 1 ? 11 : 13 }
}
