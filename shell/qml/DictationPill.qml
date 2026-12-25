import QtQuick
import BCShell

// Dictado: cápsula de cristal sobre el Dock con el micrófono, la onda de la voz y lo que se va diciendo. El texto se escribe
// en la app que tenga el cursor; la cápsula nunca toma el teclado. Se ensancha al empezar a hablar.
Item {
    id: p
    property real maxText: 460
    readonly property bool live: Dictation.state !== ""
    property bool noteOn: false                  // un aviso se queda unos segundos
    readonly property bool open: live || noteOn
    readonly property alias pillW: pill.width
    readonly property bool gone: !open && pill.opacity === 0
    readonly property string note: {
        const e = Dictation.error
        return e === "mic" ? qsTr("No se encuentra ningún micrófono") : e === "mudo" ? qsTr("No se oye nada. ¿Está silenciado el micrófono?") : e === "modelo" ? (Dictation.loading !== "" ? qsTr("Descargando el idioma…") : qsTr("Activa Dictado para escribir con la voz"))
             : e === "motor" ? qsTr("Dictado no está disponible en este equipo") : ""
    }
    readonly property bool offer: shownNote !== "" && lastError === "modelo"
    property string shownNote: ""
    property string lastError: ""
    onNoteChanged: if (note !== "") { shownNote = note; lastError = Dictation.error; if (!live) { noteOn = true; noteT.restart() } } else if (live) shownNote = ""
    onLiveChanged: { if (live) { noteT.stop(); noteOn = false; if (note === "") shownNote = ""; Sounds.play("dictado-on") } else if (note !== "") { noteOn = true; noteT.restart() } else Sounds.play("dictado-off") }
    Timer { id: noteT; interval: 5000; onTriggered: p.noteOn = false }
    signal settings()

    readonly property string said: shownNote !== "" ? shownNote : Dictation.text !== "" ? Dictation.text : qsTr("Te escucho…")
    readonly property bool hint: Dictation.text === "" || shownNote !== ""
    TextMetrics { id: tm; font: line.font; text: p.said }
    // Dos anchos nada más (en espera y hablando): si siguiera a cada palabra, no pararía quieta y el cristal se rehacería sin cesar
    readonly property real textW: shownNote === "" && Dictation.text !== "" || (grown && live && shownNote === "") ? maxText : Math.min(maxText, Math.max(84, Math.ceil(tm.advanceWidth) + 2))
    property bool grown: false
    Connections { target: Dictation; function onTextChanged() { if (Dictation.text !== "") p.grown = true } function onStateChanged() { if (Dictation.state === "abriendo") p.grown = false } }
    Item {
        id: pill
        readonly property real want: 8 + 40 + 12 + wave.width + 12 + p.textW + (chip.visible ? chip.width + 10 : 0) + (go.visible ? go.width + 12 : 0) + 10 + 28 + 12
        width: Math.round(shownW); height: 56; anchors.horizontalCenter: parent.horizontalCenter; y: 14
        property real shownW: want
        Behavior on shownW { enabled: pill.opacity > 0; NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        opacity: p.open ? 1 : 0; visible: opacity > 0
        scale: p.open ? 1 : 0.92
        transform: Translate { y: p.open ? 0 : 10; Behavior on y { id: bh1; NumberAnimation { duration: Theme.dur(bh1.targetValue === 0 ? 320 : 180); easing: Theme.springSmooth } } }
        Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        Behavior on scale { id: bh2; NumberAnimation { duration: Theme.dur(bh2.targetValue === 1 ? 340 : 180); easing: bh2.targetValue === 1 ? Theme.springSnappy : Theme.springSmooth } }
        Glass { anchors.fill: parent; radius: height / 2; tintBoost: 0.35 }

        // Micrófono: el halo respira con la voz
        Item {
            x: 8; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40
            Rectangle { anchors.centerIn: parent; width: 40; height: 40; radius: 20; color: Theme.accent; opacity: p.live && !p.shownNote ? 0.28 : 0; scale: 1 + 0.42 * Dictation.level
                        Behavior on scale { NumberAnimation { duration: Theme.dur(110); easing.type: Easing.OutSine } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } } }
            Rectangle {
                anchors.centerIn: parent; width: 40; height: 40; radius: 20; scale: micM.pressed ? 0.92 : 1
                color: p.live ? Theme.accent : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.tBase } } Behavior on scale { NumberAnimation { duration: Theme.tFast; easing.type: Easing.OutCubic } }
                IconFade { anchors.centerIn: parent; name: p.lastError !== "" && p.shownNote !== "" && p.lastError !== "modelo" ? "microphone-sensitivity-muted-symbolic" : "audio-input-microphone-symbolic"; size: 20; color: p.live ? "white" : Theme.label; Behavior on color { ColorAnimation { duration: Theme.tPress } } }
            }
            MouseArea { id: micM; anchors.fill: parent; onClicked: p.live ? Dictation.finish() : Dictation.begin() }
        }
        // Onda
        Row {
            id: wave
            x: 60; anchors.verticalCenter: parent.verticalCenter; spacing: 3; height: 26
            property int beat: 0
            Connections { target: Dictation; function onLevelChanged() { wave.beat++ } }
            Repeater {
                model: [0.55, 0.85, 1, 0.8, 0.5]
                Rectangle {
                    required property real modelData
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter; width: 3; radius: 1.5; color: Theme.label; opacity: p.live && !p.shownNote ? 0.9 : 0.35
                    height: 4 + (p.live ? 22 * Dictation.level * modelData * (0.68 + 0.32 * Math.sin(wave.beat * 1.7 + index * 1.9)) : 0)
                    Behavior on height { NumberAnimation { duration: Theme.dur(110); easing.type: Easing.OutSine } } Behavior on opacity { NumberAnimation { duration: Theme.tBase } }
                }
            }
        }
        // Lo dicho: si no cabe, se ven las últimas palabras
        Item {
            x: 60 + wave.width + 12; width: pill.width - x - tail.width - 10; height: parent.height; clip: true
            Text {
                id: line
                anchors.verticalCenter: parent.verticalCenter; width: parent.width; elide: p.hint ? Text.ElideRight : Text.ElideLeft; maximumLineCount: 1
                text: p.said; color: p.hint ? Theme.labelSecondary : Theme.label; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Medium
                Behavior on color { ColorAnimation { duration: Theme.tFast } }
            }
        }
        Row {
            id: tail
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
            // Idioma: con varios descargados, cambia al siguiente
            Rectangle {
                id: chip
                readonly property var have: Dictation.langs.filter(l => l.installed)
                visible: have.length > 1 && p.shownNote === ""; anchors.verticalCenter: parent.verticalCenter; width: Math.max(30, chipT.implicitWidth + 14); height: 22; radius: 11
                color: chipM.pressed ? Theme.fillPressed : chipM.containsMouse ? Theme.fillHover : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.tFast } }
                TextFade { id: chipT; anchors.centerIn: parent; text: Dictation.lang.toUpperCase(); color: Theme.label; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                MouseArea { id: chipM; anchors.fill: parent; hoverEnabled: true
                            onClicked: { const i = chip.have.findIndex(l => l.id === Dictation.lang); Dictation.cancel(); Dictation.lang = chip.have[(i + 1) % chip.have.length].id; Dictation.begin() } }
            }
            PushBtn { id: go; visible: p.offer && Dictation.loading === ""; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Activar…"); primary: true; onClicked: { p.noteOn = false; p.settings() } }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 14; color: xM.pressed ? Theme.fillPressed : xM.containsMouse ? Theme.fillHover : Theme.fill
                Behavior on color { ColorAnimation { duration: Theme.tFast } }
                IconFade { anchors.centerIn: parent; name: p.live && p.shownNote === "" ? "object-select-symbolic" : "window-close-symbolic"; size: 14; color: Theme.label }
                MouseArea { id: xM; anchors.fill: parent; hoverEnabled: true; onClicked: { if (p.live) Dictation.finish(); else p.noteOn = false } }
            }
        }
    }
}
