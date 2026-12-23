import QtQuick
import BCShell

// Lo que comparten todas las apps, creado una vez sin mostrarse por el proceso «en espera» (src/espera.h): así, al abrir
// una app, los tipos, la letra, los iconos y el cristal ya están cargados. Se destruye en cuanto termina.
AppWindow {
    id: win
    visible: false
    width: 800; height: 600
    title: "BC OS"
    SidebarGlass { width: 200; height: 400 }
    Column {
        x: 220
        Text { text: "AÁaáñ 0123456789"; font.family: Theme.fontFamily; font.pixelSize: 13 }
        Text { text: "AÁaáñ 0123456789"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Bold }
        Icon { name: "folder-symbolic"; size: 16; color: Theme.textPrimary }
        ToolBtn { icon: "pan-start-symbolic" }
        Segmented { }
    }
    Flickable { id: fl; width: 10; height: 10 }
    OverlayScroll { flick: fl }
    MenuPopup { items: [{ label: "BC OS", cmd: "" }] }
    PopMenu { }
}
