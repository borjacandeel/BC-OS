import QtQuick
import BCShell

// Subrayado de un enlace al pasar por encima: entra y sale con un fundido (font.underline aparece de golpe)
Rectangle {
    property bool on: false
    y: parent.baselineOffset + 2; width: Math.min(parent.width, parent.implicitWidth); height: 1; color: parent.color
    visible: opacity > 0; opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
}
