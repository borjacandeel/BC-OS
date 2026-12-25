import QtQuick
import BCShell

// Tesela de una cuenta de internet: dibujos propios, sin logotipos de nadie
Rectangle {
    id: at
    property string type
    property int size: 32
    width: size; height: size; radius: size * 0.27
    color: Theme.dark ? "#121214" : "white"
    border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.10)
    readonly property bool letter: type === "google" || type === "nextcloud"
    Icon { visible: !at.letter; anchors.centerIn: parent; size: Math.round(at.size * 0.66)
           name: at.type === "icloud" ? "weather-overcast-symbolic" : at.type === "ics" ? "sidebar-calendar-symbolic" : at.type === "correo" ? "mail-unread-symbolic" : "at-symbol-symbolic"
           color: at.type === "icloud" ? "#3AA0FF" : at.type === "ics" ? Theme.red : Theme.blue }
    Text { visible: at.letter; anchors.centerIn: parent; text: at.type === "google" ? "G" : "N"; color: at.type === "google" ? "#4285F4" : "#0082C9"
           font.family: Theme.displayFor(20); font.pixelSize: Math.round(at.size * 0.62); font.weight: Font.Bold }
}
