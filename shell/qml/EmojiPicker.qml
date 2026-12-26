import QtQuick
import BCShell

// «Emoji y símbolos» (Ctrl+Súper+Espacio o Edición ▸ Emoji y símbolos): panel con categorías y búsqueda en español.
// Al elegir uno se escribe en la app que tenía el foco (wtype) y queda también en el portapapeles.
Item {
    id: ep
    anchors.fill: parent
    visible: opacity > 0
    property bool on: false             // se enciende un instante después de crearse, para que la entrada se vea (Lazy)
    opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.tFast; easing: Theme.springSmooth } }
    readonly property real s: Theme.s
    function px(v) { return Math.round(v * s) }
    property int cat: 0
    property string query: ""
    property string asked: ""           // lo que enseña la rejilla: llega tras apagarse lo de antes
    // [emoji, palabras para buscar]
    readonly property var cats: [
        { name: qsTr("Caras"), icon: "😀", items: [
            ["😀","cara sonrisa feliz"],["😃","sonrisa alegre"],["😄","risa ojos"],["😁","sonrisa dientes"],["😆","carcajada"],["😅","sudor risa"],
            ["🤣","partirse risa"],["😂","lágrimas risa llorar de risa"],["🙂","sonrisa leve"],["🙃","al revés"],["😉","guiño"],["😊","ruborizado feliz"],
            ["😇","ángel"],["🥰","enamorado corazones"],["😍","ojos corazón enamorado"],["🤩","estrellas asombro"],["😘","beso"],["😋","rico delicioso"],
            ["😛","lengua"],["😜","guiño lengua"],["🤪","loco"],["🤗","abrazo"],["🤭","tapar boca"],["🤫","silencio"],["🤔","pensar pensativo"],
            ["😐","neutral serio"],["😑","sin expresión"],["😶","sin boca"],["😏","sonrisa pícara"],["😒","aburrido"],["🙄","ojos en blanco"],
            ["😬","mueca"],["😌","aliviado"],["😔","triste pensativo"],["😪","sueño"],["😴","dormir"],["😷","mascarilla enfermo"],["🤒","fiebre"],
            ["🤢","asco náusea"],["🤮","vomitar"],["🥵","calor"],["🥶","frío"],["😵","mareado"],["🤯","explota cabeza"],["🥳","fiesta celebrar"],
            ["😎","gafas de sol guay"],["🤓","empollón gafas"],["😕","confuso"],["😟","preocupado"],["😮","sorpresa"],["😲","asombro"],["🥺","suplicar"],
            ["😢","llorar triste"],["😭","llorar mucho"],["😱","miedo grito"],["😖","frustrado"],["😞","decepcionado"],["😓","sudor"],["😩","cansado"],
            ["😤","enfadado resoplar"],["😡","enfadado rabia"],["🤬","insultos"],["😈","diablo"],["💀","calavera"],["💩","caca"],["🤡","payaso"],
            ["👻","fantasma"],["👽","extraterrestre"],["🤖","robot"]] },
        { name: qsTr("Gestos"), icon: "👍", items: [
            ["👋","hola adiós mano"],["🤚","mano"],["✋","alto mano"],["🖖","vulcano"],["👌","ok perfecto"],["🤌","italiano"],["✌️","paz victoria"],
            ["🤞","dedos cruzados suerte"],["🤟","te quiero"],["🤘","rock"],["🤙","llámame"],["👈","izquierda"],["👉","derecha"],["👆","arriba"],
            ["👇","abajo"],["☝️","índice"],["👍","bien me gusta pulgar"],["👎","mal no me gusta"],["✊","puño"],["👊","puñetazo"],["👏","aplausos"],
            ["🙌","celebrar manos"],["👐","manos abiertas"],["🤝","acuerdo apretón"],["🙏","por favor gracias rezar"],["💪","fuerza músculo"],
            ["🧠","cerebro"],["👀","ojos mirar"],["👁️","ojo"]] },
        { name: qsTr("Corazones"), icon: "❤️", items: [
            ["❤️","corazón rojo amor"],["🧡","corazón naranja"],["💛","corazón amarillo"],["💚","corazón verde"],["💙","corazón azul"],
            ["💜","corazón morado"],["🖤","corazón negro"],["🤍","corazón blanco"],["🤎","corazón marrón"],["💔","corazón roto"],["❣️","exclamación corazón"],
            ["💕","dos corazones"],["💞","corazones girando"],["💓","latido"],["💗","corazón creciendo"],["💖","corazón brillante"],["💘","flechazo"],
            ["💝","regalo corazón"],["💯","cien perfecto"],["💥","explosión"],["💫","mareo estrella"],["💬","mensaje bocadillo"],["💤","dormir zzz"]] },
        { name: qsTr("Animales"), icon: "🐶", items: [
            ["🐶","perro"],["🐱","gato"],["🐭","ratón"],["🐹","hámster"],["🐰","conejo"],["🦊","zorro"],["🐻","oso"],["🐼","panda"],["🐨","koala"],
            ["🐯","tigre"],["🦁","león"],["🐮","vaca"],["🐷","cerdo"],["🐸","rana"],["🐵","mono"],["🐔","gallina"],["🐧","pingüino"],["🐦","pájaro"],
            ["🦆","pato"],["🦅","águila"],["🦉","búho"],["🐺","lobo"],["🐴","caballo"],["🦄","unicornio"],["🐝","abeja"],["🦋","mariposa"],["🐢","tortuga"],
            ["🐍","serpiente"],["🐙","pulpo"],["🐠","pez"],["🐬","delfín"],["🐳","ballena"],["🦈","tiburón"],["🌲","árbol pino bosque"],["🌳","árbol"],
            ["🌵","cactus"],["🌸","flor cerezo"],["🌹","rosa"],["🌻","girasol"],["🍀","trébol suerte"],["🍁","hoja otoño"],["🌙","luna"],["⭐","estrella"],
            ["☀️","sol"],["⛅","nubes"],["🌧️","lluvia"],["❄️","nieve copo"],["🔥","fuego"],["🌈","arcoíris"],["🌊","ola mar"]] },
        { name: qsTr("Comida"), icon: "🍎", items: [
            ["🍎","manzana"],["🍐","pera"],["🍊","naranja"],["🍋","limón"],["🍌","plátano"],["🍉","sandía"],["🍇","uvas"],["🍓","fresa"],["🍒","cerezas"],
            ["🍑","melocotón"],["🥭","mango"],["🍍","piña"],["🥥","coco"],["🥝","kiwi"],["🍅","tomate"],["🥑","aguacate"],["🥕","zanahoria"],["🌽","maíz"],
            ["🥔","patata"],["🥐","cruasán"],["🍞","pan"],["🧀","queso"],["🥚","huevo"],["🍳","huevo frito"],["🥓","beicon"],["🍔","hamburguesa"],
            ["🍟","patatas fritas"],["🍕","pizza"],["🌭","perrito"],["🥪","sándwich bocadillo"],["🌮","taco"],["🥘","paella"],["🍝","espaguetis pasta"],
            ["🍣","sushi"],["🍦","helado"],["🍩","dónut"],["🍪","galleta"],["🎂","tarta cumpleaños"],["🍫","chocolate"],["🍿","palomitas"],
            ["☕","café"],["🍵","té"],["🍺","cerveza"],["🍷","vino"],["🥂","brindis"],["🧃","zumo"],["💧","agua gota"]] },
        { name: qsTr("Actividad"), icon: "⚽", items: [
            ["⚽","fútbol balón"],["🏀","baloncesto"],["🏈","fútbol americano"],["⚾","béisbol"],["🎾","tenis"],["🏐","voleibol"],["🏓","pimpón"],
            ["🏸","bádminton"],["🥊","boxeo"],["🚴","bici ciclismo"],["🏃","correr"],["🏊","nadar"],["⛷️","esquí"],["🏆","trofeo copa"],["🥇","oro medalla"],
            ["🎮","videojuego mando"],["🕹️","joystick"],["🎲","dado"],["♟️","ajedrez"],["🎯","diana"],["🎨","arte pintura"],["🎬","cine película"],
            ["🎤","micrófono cantar"],["🎧","auriculares música"],["🎸","guitarra"],["🎹","piano"],["🥁","batería tambor"],["🎉","fiesta confeti"],
            ["🎁","regalo"],["🎈","globo"],["🎄","navidad árbol"]] },
        { name: qsTr("Viajes"), icon: "✈️", items: [
            ["🚗","coche"],["🚕","taxi"],["🚌","autobús"],["🚓","policía"],["🚑","ambulancia"],["🚒","bomberos"],["🏍️","moto"],["🚲","bicicleta"],
            ["🚂","tren"],["🚇","metro"],["✈️","avión"],["🚀","cohete"],["🛸","ovni"],["🚢","barco"],["⛵","velero"],["🏠","casa"],["🏢","oficina edificio"],
            ["🏥","hospital"],["🏫","escuela"],["⛪","iglesia"],["🏰","castillo"],["🗽","estatua libertad"],["🗼","torre"],["🌉","puente golden gate"],
            ["🏔️","montaña nieve"],["🏖️","playa"],["🏕️","acampada"],["🌋","volcán"],["🗺️","mapa"],["🧭","brújula"]] },
        { name: qsTr("Objetos"), icon: "💡", items: [
            ["💻","portátil ordenador"],["🖥️","ordenador pantalla"],["⌨️","teclado"],["🖱️","ratón"],["📱","móvil teléfono"],["☎️","teléfono"],
            ["📷","cámara foto"],["🎥","cámara vídeo"],["📺","tele"],["🔋","batería"],["🔌","enchufe"],["💡","bombilla idea"],["🔦","linterna"],
            ["📚","libros"],["📖","libro"],["📝","nota escribir"],["✏️","lápiz"],["📎","clip"],["📌","chincheta"],["📅","calendario"],["📁","carpeta"],
            ["🗑️","papelera"],["🔒","candado cerrado"],["🔓","abierto"],["🔑","llave"],["🔨","martillo"],["🔧","llave inglesa"],["⚙️","engranaje ajustes"],
            ["🧲","imán"],["💰","dinero bolsa"],["💳","tarjeta"],["✉️","sobre correo"],["📦","paquete caja"],["⏰","despertador"],["⌛","reloj de arena"]] },
        { name: qsTr("Símbolos"), icon: "✅", items: [
            ["✅","hecho bien"],["✔️","marca"],["❌","no mal cruz"],["❎","cruz"],["➕","más"],["➖","menos"],["✖️","por"],["➗","dividir"],
            ["❓","pregunta"],["❗","exclamación"],["⚠️","aviso atención"],["🚫","prohibido"],["⛔","sin entrada"],["♻️","reciclar"],["✨","brillo"],
            ["⚡","rayo"],["🔴","rojo círculo"],["🟠","naranja"],["🟡","amarillo"],["🟢","verde"],["🔵","azul"],["🟣","morado"],["⚫","negro"],
            ["⚪","blanco"],["⬆️","flecha arriba"],["⬇️","flecha abajo"],["⬅️","flecha izquierda"],["➡️","flecha derecha"],["🔄","actualizar"],
            ["©️","copyright"],["®️","registrado"],["™️","marca"],["⌘","comando"],["⌥","opción"],["⇧","mayúsculas"],["⌃","control"],["⏎","intro"],
            ["€","euro"],["£","libra"],["$","dólar"],["°","grado"],["±","más menos"],["≠","distinto"],["≈","aproximado"],["∞","infinito"],
            ["→","flecha"],["←","flecha"],["•","punto"],["…","puntos suspensivos"],["«","comillas"],["»","comillas"],["¿","interrogación"],["¡","exclamación"]] }
    ]
    readonly property var shown: {
        const q = asked.trim().toLowerCase()
        if (q === "") return cats[cat].items
        const out = []
        for (const c of cats) for (const it of c.items) if (it[1].indexOf(q) >= 0) out.push(it)
        return out
    }
    Connections { target: UiState; function onEmojiOpenChanged() { if (UiState.emojiOpen) { ep.asked = ""; ep.query = ""; search.text = ""; search.forceActiveFocus() } } }
    Component.onCompleted: if (UiState.emojiOpen) search.forceActiveFocus()   // se crea al abrirse (Lazy)
    function pick(e) {
        UiState.emojiOpen = false
        Quick.copyText(e)
        UiState.whenBack(() => Launcher.run("wtype", [e]))      // cuando el panel ya se cerró y el foco volvió a la app
    }

    MouseArea { anchors.fill: parent; enabled: UiState.emojiOpen; onClicked: UiState.emojiOpen = false }
    Item {
        id: card
        width: px(360); height: px(48) + px(24) + Math.ceil(7 * grid.cell) + px(44)     // siete filas enteras: ninguna a medias al abrir
        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.22
        scale: UiState.emojiOpen || !Render.scaleAnimations ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: Theme.tBase; easing: Theme.springSmooth } }
        MouseArea { anchors.fill: parent }
        Glass { anchors.fill: parent; radius: px(Theme.menuRadius); tintBoost: 0.6 }
        Rectangle {
            id: field
            x: px(12); y: px(12); width: parent.width - px(24); height: px(30); radius: px(8)
            color: Theme.tone(Qt.rgba(1, 1, 1, 0.08), Qt.rgba(0, 0, 0, 0.06))
            Icon { x: px(9); anchors.verticalCenter: parent.verticalCenter; name: Icons.search; size: px(14); color: Theme.labelSecondary }
            TextInput {
                cursorDelegate: TextCursor {}
                id: search
                x: px(30); width: parent.width - px(40); anchors.verticalCenter: parent.verticalCenter
                color: Theme.label; font.family: Theme.font; font.pixelSize: px(13); selectionColor: Theme.textSelection; selectedTextColor: color; clip: true
                onTextChanged: ep.query = text
                Keys.onEscapePressed: UiState.emojiOpen = false
                Keys.onReturnPressed: { ep.asked = ep.query; if (ep.shown.length) ep.pick(ep.shown[0][0]) }
                FieldHint { x: 2; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Buscar emoji")
                       color: Theme.labelSecondary; font: search.font }
            }
        }
        // Desplazamiento continuo por todas las categorías con cabecera flotante translúcida (como el visor de macOS)
        readonly property var sections: ep.asked.trim() !== "" ? [{ name: qsTr("Resultados"), items: ep.shown }] : ep.cats
        // Cada búsqueda, con un fundido
        Connections { target: ep; function onQueryChanged() { if (ep.asked !== ep.query) gridSw.run(0) } }
        Swap { id: gridSw; target: grid; onSwap: { ep.asked = ep.query; grid.contentY = grid.originY } }
        ListView {
            id: grid
            x: px(8); y: px(48); width: parent.width - px(16); height: parent.height - px(48) - px(44)
            clip: true; model: card.sections; cacheBuffer: 100000
            boundsBehavior: Flickable.DragAndOvershootBounds
            readonly property real cell: width / 8
            readonly property int topIdx: Math.max(0, indexAt(px(4), contentY + 1))
            onTopIdxChanged: if (!ep.asked && !jump.running) ep.cat = topIdx
            NumberAnimation { id: jump; target: grid; property: "contentY"; duration: Theme.tSlow; easing: Theme.springSmooth }
            function go(i) {
                const it = itemAtIndex(i); if (!it) { positionViewAtIndex(i, ListView.Beginning); return }
                jump.stop(); jump.from = contentY
                jump.to = Math.max(originY, Math.min(it.y, contentHeight + originY - height)); jump.start()
            }
            delegate: Column {
                id: sec
                required property var modelData
                required property int index
                width: grid.width
                Item { width: 1; height: px(24)
                       Text { x: px(6); anchors.verticalCenter: parent.verticalCenter; text: sec.modelData.name; color: Theme.labelSecondary
                              font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.DemiBold } }
                Grid {
                    columns: 8
                    Repeater {
                        model: sec.modelData.items
                        Item {
                            required property var modelData
                            width: grid.cell; height: grid.cell
                            opacity: Theme.edge(grid, sec.y + px(24) + y, height)      // se desvanecen al salir, en vez de cortarse
                            Rectangle { anchors.fill: parent; anchors.margins: px(2); radius: px(8); color: Theme.accent; opacity: ema.pressed ? 0.55 : ema.containsMouse ? 0.35 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } } }
                            Text { anchors.centerIn: parent; text: modelData[0]; font.pixelSize: px(22); color: Theme.label; font.family: Theme.emojiFont }
                            MouseArea { id: ema; anchors.fill: parent; hoverEnabled: true; onClicked: ep.pick(modelData[0]) }
                        }
                    }
                }
            }
        }
        // Cabecera fija: la siguiente la empuja hacia arriba al llegar
        Item {
            x: grid.x; y: grid.y; width: grid.width; height: px(24); clip: true
            visible: card.sections.length > 0 && ep.shown.length > 0 && grid.contentY > grid.originY + 0.5
            Rectangle {
                id: stick
                width: parent.width; height: parent.height; radius: px(6)
                readonly property Item next: grid.itemAtIndex(grid.topIdx + 1)
                y: next ? Math.min(0, next.y - grid.contentY - height) : 0
                color: Theme.tone(Qt.rgba(0.14, 0.14, 0.17, 0.74), Qt.rgba(0.97, 0.97, 0.98, 0.78))
                Line { anchors.bottom: parent.bottom; width: parent.width; color: Theme.separator }
                Text { x: px(6); anchors.verticalCenter: parent.verticalCenter
                       text: card.sections[grid.topIdx] ? card.sections[grid.topIdx].name : ""; color: Theme.labelSecondary
                       font.family: Theme.font; font.pixelSize: px(11); font.weight: Font.DemiBold }
            }
        }
        OverlayScroll { flick: grid }
        Text { anchors.centerIn: grid; opacity: ep.shown.length === 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
               text: qsTr("Sin resultados"); color: Theme.labelSecondary
               font.family: Theme.font; font.pixelSize: px(13) }
        // Categorías abajo, como el visor de macOS
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: px(8)
            spacing: px(2)
            Repeater {
                model: ep.cats
                Rectangle {
                    required property var modelData
                    required property int index
                    width: px(34); height: px(28); radius: px(7)
                    Behavior on color { ColorAnimation { duration: Theme.cFast } }
                    color: ep.cat === index && !ep.query ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.3) : ctm.containsMouse ? Theme.fillHover : Theme.off(Theme.accent)
                    Text { anchors.centerIn: parent; text: modelData.icon; font.pixelSize: px(16); font.family: Theme.emojiFont }
                    MouseArea { id: ctm; anchors.fill: parent; hoverEnabled: true; onClicked: { search.text = ""; ep.cat = index; grid.go(index) } }
                }
            }
        }
    }
}
