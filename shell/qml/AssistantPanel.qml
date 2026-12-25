import QtQuick
import BCShell

// Panel del Asistente: tarjeta de cristal arriba a la derecha con la conversación y el campo para escribir
Item {
    id: ap
    required property var core
    property bool on: true
    signal done()
    function px(v) { return Theme.px(v) }
    readonly property int maxH: 620
    readonly property real headH: px(52)
    readonly property real footH: px(66)
    width: px(384)
    height: headH + footH + Math.max(px(150), Math.min(px(maxH) - headH - footH, ap.core.log.count === 0 ? empty.height + px(10) : list.contentHeight + px(12)))
    Behavior on height { enabled: ap.on; NumberAnimation { duration: Theme.tSlow; easing: Theme.springSmooth } }
    function focusField() { field.forceActiveFocus() }
    Component.onCompleted: Qt.callLater(focusField)

    Glass { anchors.fill: parent; radius: ap.px(28); tintBoost: Theme.dark ? 0.45 : 0.6; shade: Theme.dark ? 0.6 : 0 }
    MouseArea { anchors.fill: parent; onClicked: ap.focusField() }
    Image { x: ap.px(16); y: ap.px(13); width: ap.px(28); height: width; source: "qrc:/BCShell/apps/bc-assistant.svg"; sourceSize: Qt.size(width * 2, width * 2); smooth: true }
    Text { x: ap.px(52); y: ap.px(17); text: qsTr("Asistente"); color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(15); font.weight: Font.Bold }
    component Btn: Rectangle {
        property alias icon: ic.name; signal clicked()
        property bool on: true; opacity: on ? 1 : 0; visible: opacity > 0; enabled: on; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        width: ap.px(28); height: width; radius: width / 2; color: Qt.rgba(0.5, 0.5, 0.5, bm.pressed ? 0.45 : bm.containsMouse ? 0.3 : 0.18); Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
        IconFade { id: ic; anchors.centerIn: parent; size: ap.px(14); color: Theme.label } MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
    }
    Row { anchors.right: parent.right; anchors.rightMargin: ap.px(14); y: ap.px(13); spacing: ap.px(8)
          Btn { on: ap.core.log.count > 0; icon: "document-new-symbolic"; onClicked: { ap.focusField(); wipe.start() } }
          Btn { icon: "window-close-symbolic"; onClicked: ap.done() } }

    // Sin conversación: saludo e ideas
    Column {
        id: empty
        opacity: ap.core.log.count === 0 ? 1 : 0; visible: opacity > 0; enabled: opacity === 1; Behavior on opacity { id: bh1; NumberAnimation { duration: bh1.targetValue === 1 ? Theme.tSlow : Theme.tPress } }
        x: ap.px(20); y: ap.headH + ap.px(6); width: parent.width - 2 * x; spacing: ap.px(8)
        Text { text: qsTr("¿Qué necesitas?"); color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(24); font.weight: Font.Bold; font.letterSpacing: Theme.track(ap.px(24)); bottomPadding: ap.px(4) }
        Repeater {
            model: [["document-open-recent-symbolic", qsTr("Temporizador de 10 minutos")], ["sidebar-calendar-symbolic", qsTr("¿Qué tengo mañana?")], ["weather-few-clouds-symbolic", qsTr("¿Qué tiempo hace?")], ["appearance-symbolic", qsTr("Activa el modo oscuro")], ["dialog-question-symbolic", qsTr("¿Qué puedes hacer?")]]
            Rectangle {
                required property var modelData
                width: empty.width; height: ap.px(38); radius: ap.px(13); color: Qt.rgba(0.5, 0.5, 0.5, im.pressed ? 0.34 : im.containsMouse ? 0.24 : 0.14); Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Icon { x: ap.px(12); anchors.verticalCenter: parent.verticalCenter; name: parent.modelData[0]; size: ap.px(17); color: Theme.accent }
                Text { x: ap.px(40); anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[1]; color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(13); font.weight: Font.Medium }
                MouseArea { id: im; anchors.fill: parent; hoverEnabled: true; onClicked: ap.core.ask(parent.modelData[1]) }
            }
        }
    }

    NumberAnimation { id: wipe; target: list; property: "opacity"; to: 0; duration: Theme.tFast; onFinished: { ap.core.clear(); list.opacity = 1 } }     // conversación nueva
    Flickable {
        id: list
        visible: ap.core.log.count > 0; x: 0; y: ap.headH; width: parent.width; height: parent.height - ap.headH - ap.footH; clip: true
        contentHeight: talk.height; boundsBehavior: Flickable.StopAtBounds
        // Lo nuevo empuja la conversación hacia arriba deslizándose (lag = lo que falta por subir)
        property real lag: 0
        property real was: 0
        function toEnd() { contentY = Math.max(0, contentHeight - height - lag) }
        onLagChanged: toEnd(); onHeightChanged: toEnd()
        onContentHeightChanged: { const d = contentHeight - was; was = contentHeight; if (d > 0 && visible && !Theme.reduced && contentHeight > height) { up.stop(); lag = Math.min(lag + d, contentHeight - height); up.start() } toEnd() }
        NumberAnimation { id: up; target: list; property: "lag"; to: 0; duration: Theme.tSlow; easing: Theme.springSmooth }
        Column {
        id: talk
        width: list.width; topPadding: ap.px(6); spacing: ap.px(10)
        Repeater { model: ap.core.log
        delegate: Item {
            id: msg
            required property bool yo
            required property string texto
            required property string tipo
            required property string datos
            readonly property var d: JSON.parse(datos)
            width: list.width; height: yo ? bubble.height : col.height
            opacity: 0; Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
            Rectangle {      // lo que pide el usuario
                id: bubble; visible: msg.yo; anchors.right: parent.right; anchors.rightMargin: ap.px(16)
                width: Math.min(ap.px(290), mine.implicitWidth + ap.px(26)); height: mine.height + ap.px(16); radius: Math.min(height / 2, ap.px(18)); color: Theme.accent
                Text { id: mine; x: ap.px(13); y: ap.px(8); width: Math.min(implicitWidth, ap.px(264)); wrapMode: Text.Wrap; textFormat: Text.PlainText; text: msg.yo ? msg.texto : ""; color: "white"; font.family: Theme.font; font.pixelSize: ap.px(13) }
            }
            Column {
                id: col; visible: !msg.yo; x: ap.px(20); width: parent.width - ap.px(40); spacing: ap.px(8)
                Text { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: msg.yo ? "" : msg.texto; color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(14); lineHeight: 1.1 }
                Loader { active: !msg.yo && msg.tipo !== ""; width: parent.width; visible: active
                         sourceComponent: ({ grande: big, filas: rows, archivos: rows, cuenta: count, tiempo: weather, acciones: acts, ideas: ideas })[msg.tipo] || null }
            }
            component Card: Rectangle { width: col.width; radius: ap.px(16); color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), Qt.rgba(1, 1, 1, 0.55)); border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.06), Qt.rgba(0, 0, 0, 0.05)) }
            component Pill: Rectangle {
                property alias text: pt.text; signal clicked()
                width: pt.implicitWidth + ap.px(24); height: ap.px(28); radius: height / 2; color: Qt.rgba(0.5, 0.5, 0.5, pm.pressed ? 0.42 : pm.containsMouse ? 0.3 : 0.2); Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } }
                Text { id: pt; anchors.centerIn: parent; color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(12); font.weight: Font.Medium } MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; onClicked: parent.clicked() }
            }
            Component { id: big
                Card { height: ap.px(84)
                    Text { x: ap.px(16); y: ap.px(12); width: parent.width - ap.px(32); elide: Text.ElideRight; text: msg.d.sub || ""; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: ap.px(12) }
                    Text { x: ap.px(16); y: ap.px(30); width: parent.width - ap.px(70); fontSizeMode: Text.HorizontalFit; minimumPixelSize: ap.px(16); text: msg.d.v; color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(34); font.weight: Font.DemiBold; font.letterSpacing: Theme.track(ap.px(34)) }
                    Btn { visible: msg.d.copy !== undefined; anchors.right: parent.right; anchors.rightMargin: ap.px(12); anchors.verticalCenter: parent.verticalCenter; icon: cp.running ? "object-select-symbolic" : "edit-copy-symbolic"; onClicked: { Quick.copyText(String(msg.d.copy)); cp.restart() } Timer { id: cp; interval: 1200 } } } }
            Component { id: rows
                Card { height: rc.height + ap.px(8)
                    Column { id: rc; y: ap.px(4); width: parent.width
                        Repeater { model: msg.d.rows
                            Item { required property var modelData; required property int index; width: rc.width; height: ap.px(modelData.sub ? 44 : 34)
                                Line { visible: parent.index > 0; x: ap.px(26); width: parent.width - x; color: Theme.separator }
                                Rectangle { x: ap.px(6); y: ap.px(3); width: parent.width - 2 * x; height: parent.height - 2 * y; radius: ap.px(11); color: Qt.rgba(0.5, 0.5, 0.5, rm.pressed ? 0.3 : rm.containsMouse ? 0.2 : 0); Behavior on color { ColorAnimation { duration: Theme.d(Theme.durHover) } } }
                                Rectangle { visible: !!modelData.color; x: ap.px(14); anchors.verticalCenter: parent.verticalCenter; width: ap.px(4); height: parent.height - ap.px(16); radius: width / 2; color: modelData.color || "transparent" }
                                Icon { visible: !modelData.color; x: ap.px(11); anchors.verticalCenter: parent.verticalCenter; size: ap.px(17); color: modelData.dir ? Theme.accent : Theme.labelSecondary; name: modelData.dir ? "folder-symbolic" : "folder-documents-symbolic" }
                                Column { x: ap.px(modelData.color ? 26 : 36); width: parent.width - x - ap.px(14); anchors.verticalCenter: parent.verticalCenter
                                    Text { width: parent.width; elide: Text.ElideMiddle; textFormat: Text.PlainText; text: modelData.title; color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(13); font.weight: Font.Medium }
                                    Text { visible: text !== ""; width: parent.width; elide: Text.ElideMiddle; textFormat: Text.PlainText; text: modelData.sub; color: Theme.labelSecondary; font.family: Theme.font; font.pixelSize: ap.px(11) } }
                                MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: { if (modelData.path) Quick.open(modelData.path); else Launcher.run("bc-shell", ["--app", msg.d.app]); ap.done() } }
                            } } } } }
            Component { id: count
                Card { id: cc; height: ap.px(76)
                    property real queda: Math.max(0, (msg.d.fin - Date.now()) / 1000)
                    readonly property bool alive: ap.core.alerts.some(a => a.at === msg.d.fin)
                    Timer { interval: 250; repeat: true; running: cc.alive && ap.on; onTriggered: cc.queda = Math.max(0, (msg.d.fin - Date.now()) / 1000) }
                    readonly property int s: Math.ceil(queda - 0.05)
                    Icon { x: ap.px(16); anchors.verticalCenter: parent.verticalCenter; name: "document-open-recent-symbolic"; size: ap.px(26); color: cc.alive ? Theme.orange : Theme.labelTertiary; Behavior on color { ColorAnimation { duration: Theme.tPress } } }
                    TabularText { x: ap.px(54); anchors.verticalCenter: parent.verticalCenter; text: !cc.alive ? (cc.queda <= 0.5 ? qsTr("Terminado") : qsTr("Cancelado")) : (cc.s >= 3600 ? Math.floor(cc.s / 3600) + ":" + ap.core.two(Math.floor(cc.s % 3600 / 60)) : Math.floor(cc.s / 60)) + ":" + ap.core.two(cc.s % 60)
                                  color: Theme.label; font.family: Theme.font; font.pixelSize: ap.px(cc.alive ? 32 : 18); font.weight: Font.Medium }
                    Btn { on: cc.alive; anchors.right: parent.right; anchors.rightMargin: ap.px(14); anchors.verticalCenter: parent.verticalCenter; icon: "window-close-symbolic"; onClicked: { ap.core.alerts = ap.core.alerts.filter(a => a.at !== msg.d.fin); ap.core.saveAlerts() } } } }
            Component { id: weather; Item { height: ap.px(164); WeatherCard { width: col.width; height: ap.px(164); u: ap.px(100) / 100 * 0.985; radius: ap.px(18) } } }
            Component { id: acts; Row { spacing: ap.px(8)
                Pill { visible: !!msg.d.web; text: qsTr("Buscar en internet"); onClicked: ap.core.web(msg.d.web) }
                Pill { visible: !!msg.d.ayuda; text: qsTr("¿Qué puedes hacer?"); onClicked: ap.core.ask(text) } } }
            Component { id: ideas; Flow { spacing: ap.px(7); Repeater { model: msg.d.ideas; Pill { required property string modelData; text: modelData; onClicked: ap.core.ask(modelData) } } } }
        }
        }
        Row { visible: ap.core.busy; opacity: visible ? 1 : 0; Behavior on opacity { enabled: ap.core.busy; NumberAnimation { duration: Theme.tSlow; easing.type: Easing.InQuad } }
              leftPadding: ap.px(22); height: ap.px(24); spacing: ap.px(5)      // pensando
              Repeater { model: 3; Rectangle { required property int index; y: ap.px(6); width: ap.px(7); height: width; radius: width / 2; color: Theme.labelSecondary; opacity: 0.35
                  SequentialAnimation on opacity { running: ap.core.busy && !Theme.reduced; loops: Animation.Infinite; PauseAnimation { duration: index * 140 } NumberAnimation { to: 1; duration: 220 } NumberAnimation { to: 0.35; duration: 320 } PauseAnimation { duration: (2 - index) * 140 } } } } }
        }
    }
    // Campo
    Rectangle {
        x: ap.px(14); anchors.bottom: parent.bottom; anchors.bottomMargin: ap.px(14); width: parent.width - 2 * x; height: ap.px(38); radius: height / 2
        color: Theme.tone(Qt.rgba(0, 0, 0, 0.28), Qt.rgba(1, 1, 1, 0.75)); border.width: 1; border.color: Theme.tone(Qt.rgba(1, 1, 1, 0.12), Qt.rgba(0, 0, 0, 0.08))
        TextInput {
            id: field
            property int back: 0
            x: ap.px(16); width: parent.width - ap.px(Dictation.supported ? 88 : 56); height: parent.height; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; maximumLength: 400
            color: Theme.label; selectionColor: Theme.selection; selectedTextColor: color; font.family: Theme.font; font.pixelSize: ap.px(14); cursorDelegate: TextCursor { }
            focus: true
            Keys.onEscapePressed: ap.done()
            onAccepted: { if (text.trim() === "") return; ap.core.ask(text); text = ""; back = 0 }
            // Flecha arriba: lo último que se pidió
            Keys.onUpPressed: { const l = []; for (let i = 0; i < ap.core.log.count; i++) if (ap.core.log.get(i).yo) l.push(ap.core.log.get(i).texto); if (l.length) { back = Math.min(l.length, back + 1); text = l[l.length - back] } }
            Text { x: 3; visible: field.text === ""; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Pregunta o pide algo"); color: Theme.labelTertiary; font: field.font }
        }
        // Preguntar hablando (Dictado)
        Rectangle { visible: Dictation.supported; anchors.right: parent.right; anchors.rightMargin: ap.px(37); anchors.verticalCenter: parent.verticalCenter; width: ap.px(28); height: width; radius: width / 2
                    readonly property bool live: Dictation.state !== ""
                    color: live ? Theme.accent : dictM.pressed ? Theme.fillPressed : dictM.containsMouse ? Theme.fillHover : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.tFast } }
                    Icon { anchors.centerIn: parent; name: "audio-input-microphone-symbolic"; size: ap.px(16); color: parent.live ? "white" : Theme.labelSecondary; Behavior on color { ColorAnimation { duration: Theme.tFast } } }
                    MouseArea { id: dictM; anchors.fill: parent; hoverEnabled: true; onClicked: { Dictation.toggle(); field.forceActiveFocus() } } }
        Rectangle { anchors.right: parent.right; anchors.rightMargin: ap.px(5); anchors.verticalCenter: parent.verticalCenter; width: ap.px(28); height: width; radius: width / 2; color: field.text.trim() !== "" ? (snd.pressed ? Theme.accentSelected : Theme.accent) : Qt.rgba(0.5, 0.5, 0.5, 0.22); Behavior on color { ColorAnimation { duration: Theme.tFast } }
                    Icon { anchors.centerIn: parent; name: "go-up-symbolic"; size: ap.px(15); color: field.text.trim() !== "" ? "white" : Theme.labelTertiary; Behavior on color { ColorAnimation { duration: Theme.tPress } } } MouseArea { id: snd; anchors.fill: parent; onClicked: field.accepted() } }
    }
}
