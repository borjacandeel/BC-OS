import QtQuick
import QtQuick.Window
import BCShell

// Ajustes · Rendimiento
Column {
    spacing: 10
    SettingsApp.Group {
        SettingsApp.Row2 { id: eqRow; label: qsTr("Este equipo es"); value: ""
               property string kind: Quick.machineKind()
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                         options: [qsTr("Máquina virtual"), qsTr("Equipo físico")]; current: eqRow.kind === "vm" ? 0 : 1
                         onPicked: (i) => { const k = i === 0 ? "vm" : "fisico"; if (Quick.setMachineKind(k)) eqRow.kind = k } } }
        // Motor gráfico: Hyprland (animaciones y desenfoque reales, necesita GPU) o sway (ligero, el de las VM)
        SettingsApp.Row2 { id: compRow; label: qsTr("Motor gráfico"); value: ""
               property string cur: Quick.compositorPref()
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                         options: [qsTr("Automático"), qsTr("Hyprland"), qsTr("sway")]
                         current: compRow.cur === "hyprland" ? 1 : (compRow.cur === "sway" ? 2 : 0)
                         onPicked: (i) => { const v = ["", "hyprland", "sway"][i]; if (Quick.setCompositorPref(v)) compRow.cur = v } } }
        // Terminal: Ghostty (por GPU) o la de BC (por CPU); automática = Ghostty si hay GPU de verdad
        SettingsApp.Row2 { id: termRow; label: qsTr("Terminal"); value: ""
               property string cur: Quick.terminalPref()
               shown: Quick.hasProgram("ghostty")
               SettingsApp.PopSel { anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                         options: [qsTr("Automática"), "Ghostty", qsTr("Terminal de BC")]
                         current: termRow.cur === "ghostty" ? 1 : (termRow.cur === "bc" ? 2 : 0)
                         onPicked: (i) => { const v = ["", "ghostty", "bc"][i]; if (Quick.setTerminalPref(v)) termRow.cur = v } } }
        SettingsApp.Row2 { id: cornersRow; label: qsTr("Esquinas redondeadas en todas las ventanas"); value: ""
               property bool on: Quick.roundedCorners()
               Switch { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        on: cornersRow.on; onToggled: (v) => { if (Quick.setRoundedCorners(v)) cornersRow.on = v } } }
    }
    SettingsApp.Hint { width: parent.width
           text: (Quick.detectedMachine() === "vm" ? qsTr("Detectado: máquina virtual (dibujo por software, ligero). ")
                                                   : (Quick.hasGpu() ? qsTr("Detectado: equipo físico con GPU (desenfoque, sombras y esquinas por GPU). ")
                                                                     : qsTr("Detectado: equipo físico sin GPU utilizable. ")))
                 + (compRow.cur === "hyprland" ? qsTr("Hyprland necesita aceleración 3D: si no está activa, se entrará con sway. ") : "")
                 + qsTr("Los cambios se aplican al volver a iniciar sesión.") }
}
