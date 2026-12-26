import QtQuick
import BCShell

// «Acerca de…» de una app (menú con su nombre, en la barra): icono, nombre, versión y de quién es, como en macOS.
Item {
    id: ab
    anchors.fill: parent
    visible: opacity > 0
    property bool on: false             // se enciende un instante después de crearse, para que la entrada se vea (Lazy)
    opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    property string app: UiState.aboutApp
    property string shown: ""           // se queda mientras se apaga
    property var info: ({})
    property var more: ({})
    readonly property bool ours: shown.indexOf("bc-") === 0
    function load() { if (app === "") return; shown = app; info = Apps.infoFor(app); more = ours ? { version: Quick.systemVersion(), comment: info.comment } : ({}); if (!ours) Apps.askAbout(app); card.forceActiveFocus() }
    onAppChanged: load()
    Component.onCompleted: load()
    Connections { target: Apps; function onAboutReady(id, d) { if (id === ab.shown) ab.more = d } }

    MouseArea { anchors.fill: parent; enabled: UiState.aboutApp !== ""; onClicked: UiState.aboutApp = "" }
    Item {
        id: card
        width: px(300); height: col.height + px(44)
        anchors.centerIn: parent
        property real t: ab.opacity > 0 && UiState.aboutApp !== "" ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        scale: Render.scaleAnimations ? 0.96 + 0.04 * t : 1
        anchors.verticalCenterOffset: Render.scaleAnimations ? 0 : Math.round((1 - t) * px(8))
        focus: UiState.aboutApp !== ""
        Keys.onEscapePressed: UiState.aboutApp = ""
        Keys.onReturnPressed: UiState.aboutApp = ""
        Behavior on height { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        MouseArea { anchors.fill: parent }
        Glass { anchors.fill: parent; radius: px(Theme.dialogRadius); tintBoost: 0.6 }
        component Line2: Text { width: col.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: px(12); visible: text !== "" }
        Column {
            id: col
            x: px(24); y: px(24); width: parent.width - px(48); spacing: px(6)
            Item {
                width: parent.width; height: px(104)
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter; width: px(96); height: width; sourceSize: Qt.size(192, 192); smooth: true
                    source: ab.info.iconPath ? Theme.app(ab.info.iconPath) : "qrc:/BCShell/apps/text-x-script.svg"
                    LiveIcon { anchors.fill: parent; appId: ab.shown }
                }
            }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: ab.info.name || AppMenus.nameFor(ab.shown); wrapMode: Text.WordWrap
                   color: Theme.label; font.family: Theme.font; font.pixelSize: px(17); font.weight: Font.Bold }
            Line2 { text: ab.more.version ? (ab.ours ? qsTr("BC OS %1") : qsTr("Versión %1")).arg(ab.more.version) : "" }
            Line2 { text: ab.info.comment || ab.more.comment || ""; topPadding: px(6); maximumLineCount: 4; elide: Text.ElideRight }
            Line2 { text: ab.more.license ? qsTr("Licencia: %1").arg(ab.more.license) : ""; font.pixelSize: px(11); maximumLineCount: 2; elide: Text.ElideRight }
            Item { width: 1; height: px(6); visible: link.visible }
            Rectangle {
                id: link
                visible: ab.ours || !!ab.more.url
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.ceil(lt.implicitWidth) + px(32); height: px(28); radius: height / 2
                color: Theme.tone(Qt.rgba(1, 1, 1, lm.pressed ? 0.28 : lm.containsMouse ? 0.2 : 0.12), Qt.rgba(0, 0, 0, lm.pressed ? 0.18 : lm.containsMouse ? 0.12 : 0.07))
                Behavior on color { ColorAnimation { duration: Theme.cHover } }
                Text { id: lt; anchors.centerIn: parent; text: qsTr("Más información…"); color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true
                            onClicked: { const u = ab.more.url || ""; UiState.aboutApp = ""; if (ab.ours) UiState.run("bc:about"); else if (/^https?:\/\//.test(u)) Launcher.run("xdg-open", [u]) } }
            }
        }
    }
}
