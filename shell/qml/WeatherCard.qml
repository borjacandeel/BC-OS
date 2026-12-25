import QtQuick
import BCShell

// Widget de Tiempo mediano (344×164) de macOS 27: degradado según la hora y el cielo, ciudad, temperatura grande,
// estado y seis próximas horas. Datos: Open-Meteo.com (servicio Weather). Clic en la ciudad: elegir otra.
Item {
    id: wc
    property real u: 1
    property real radius: px(23)
    signal cityClicked()
    function px(v) { return Math.round(v * u) }
    readonly property var n: Weather.now
    readonly property bool day: Weather.ready ? n.day : true
    readonly property bool grey: Weather.ready && n.code >= 3
    function hourText(iso) {
        const h = new Date(iso).getHours()
        return Settings.clock24 ? h + " h" : (h % 12 || 12) + (h < 12 ? "\u202fa.\u202fm." : "\u202fp.\u202fm.")
    }
    component T: Text { color: "white"; font.family: Theme.font; font.pixelSize: wc.px(13); font.weight: Font.DemiBold }

    RoundGrad {
        anchors.fill: parent; radius: wc.radius
        from: !wc.day ? (wc.grey ? "#232137" : "#15172F") : wc.grey ? "#4C6A88" : "#2C78C4"
        to: !wc.day ? (wc.grey ? "#3B4568" : "#2D3B6B") : wc.grey ? "#8399AE" : "#6FB2E8"
    }
    Rectangle { anchors.fill: parent; radius: wc.radius; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12) }
    Item {
        anchors.fill: parent; opacity: Weather.ready ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.tSlow } }
        Row {
            x: wc.px(18); y: wc.px(24) - height / 2; spacing: wc.px(4)
            T { id: city; text: Weather.city; font.pixelSize: wc.px(14); width: Math.min(implicitWidth, wc.px(200)); elide: Text.ElideRight }
            Icon { opacity: cityMa.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durHover) } }
                   anchors.verticalCenter: parent.verticalCenter; name: "pan-down-symbolic"; size: wc.px(12); color: "white" }
        }
        MouseArea { id: cityMa; x: wc.px(12); y: wc.px(12); width: city.width + wc.px(28); height: wc.px(24); hoverEnabled: true; onClicked: wc.cityClicked() }
        T { x: wc.px(17); y: wc.px(56) - height / 2; text: Math.round(wc.n.temp) + "°"; font.family: Theme.displayFor(wc.px(38)); font.pixelSize: wc.px(38); font.weight: Font.Normal; font.letterSpacing: Theme.track(wc.px(38)) }
        Icon { x: parent.width - wc.px(18) - width; y: wc.px(27) - height / 2; name: wc.n.icon || "weather-clear-symbolic"; size: wc.px(20); color: "white" }
        T { anchors.right: parent.right; anchors.rightMargin: wc.px(18); y: wc.px(50) - height / 2; text: qsTr("Máx.: %1° Mín.: %2°").arg(Math.round(wc.n.max)).arg(Math.round(wc.n.min)); font.pixelSize: wc.px(12); font.weight: Font.Medium; opacity: 0.75 }
        T { anchors.right: parent.right; anchors.rightMargin: wc.px(18); y: wc.px(68) - height / 2; text: hov.hovered ? qsTr("Datos: Open-Meteo.com") : wc.n.text || "" }
        Repeater {
            model: Weather.hours
            Item {
                required property var modelData
                required property int index
                x: wc.px(37) + index * (wc.width - wc.px(72)) / 5 - width / 2; width: wc.px(52); height: wc.height
                T { anchors.horizontalCenter: parent.horizontalCenter; y: wc.px(93) - height / 2; text: wc.hourText(parent.modelData.time); font.pixelSize: wc.px(11); opacity: 0.7 }
                Icon { anchors.horizontalCenter: parent.horizontalCenter; y: wc.px(116) - height / 2; name: parent.modelData.icon; size: wc.px(20); color: "white" }
                T { anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: wc.px(2); y: wc.px(141) - height / 2; text: Math.round(parent.modelData.temp) + "°"; font.pixelSize: wc.px(14) }
            }
        }
    }
    Column {
        opacity: Weather.ready ? 0 : 1; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.tFast } }
        anchors.centerIn: parent; width: parent.width - wc.px(40); spacing: wc.px(6)
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "weather-few-clouds-symbolic"; size: wc.px(30); color: "white" }
        T { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            text: Weather.city === "" ? qsTr("Elige tu ciudad") : Weather.failed ? qsTr("Sin datos del tiempo") : qsTr("Cargando el tiempo de %1…").arg(Weather.city) }
        T { visible: Weather.city === "" || Weather.failed; width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: wc.px(12); font.weight: Font.Medium; opacity: 0.8
            text: Weather.city === "" ? qsTr("Haz clic para buscarla") : qsTr("Haz clic para reintentar") }
    }
    MouseArea { visible: !Weather.ready; anchors.fill: parent; onClicked: Weather.city === "" ? wc.cityClicked() : Weather.refresh(true) }
    HoverHandler { id: hov }
}
