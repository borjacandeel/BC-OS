import QtQuick
import BCShell

// Direcciones de las conexiones activas (IP, router, DNS…), para el panel de Red y para Ajustes. Solo lee mientras se ve.
QtObject {
    id: ni
    property bool active: false
    property var list: []
    readonly property string sig: SystemStatus.online + "|" + SystemStatus.wired + "|" + SystemStatus.connection
    onActiveChanged: read()
    onSigChanged: read()
    function read() { if (!active) return; const n = Quick.netInfo(); if (JSON.stringify(n) !== JSON.stringify(list)) list = n }
    // La IP puede llegar unos segundos después de conectar
    property Timer again: Timer { interval: 2000; repeat: true; running: ni.active; onTriggered: ni.read() }
    Component.onCompleted: read()
    function rows(n) {
        return [ { k: qsTr("Dirección IP"), v: n.ip || n.ip6 }, { k: qsTr("Máscara de subred"), v: n.mask }, { k: qsTr("Router"), v: n.router },
                 { k: qsTr("DNS"), v: n.dns }, { k: qsTr("IPv6"), v: n.ip ? n.ip6 : "" }, { k: qsTr("Dirección física"), v: n.mac } ].filter(r => r.v)
    }
}
