#include <QtTest>
#include <QJsonArray>
#include "../src/portal.h"

// Portal de archivos: opciones de xdg-desktop-portal → petición del panel Abrir/Guardar
class TstPortal : public QObject {
    Q_OBJECT
private slots:
    void guardarArchivoExistente() {
        const QJsonObject j = FileChooserPortal::requestJson(true, "Guardar", {
            {"accept_label", "_Guardar"}, {"current_file", QByteArray("/home/ana/Documentos/Carta.odt\0", 31)}});
        QCOMPARE(j["mode"].toString(), QString("save"));
        QCOMPARE(j["accept"].toString(), QString("Guardar"));            // sin el mnemónico de GTK
        QCOMPARE(j["folder"].toString(), QString("/home/ana/Documentos"));
        QCOMPARE(j["name"].toString(), QString("Carta.odt"));
        QCOMPARE(j["multiple"].toBool(), false);
    }
    void abrirVarios() {
        const QJsonObject j = FileChooserPortal::requestJson(false, "Abrir", {
            {"multiple", true}, {"directory", false}, {"current_folder", QByteArray("/tmp\0", 5)}});
        QCOMPARE(j["mode"].toString(), QString("open"));
        QCOMPARE(j["multiple"].toBool(), true);
        QCOMPARE(j["folder"].toString(), QString("/tmp"));
        QCOMPARE(j["filters"].toArray().size(), 0);
        QCOMPARE(j["current"].toInt(), 0);
    }
};
QTEST_GUILESS_MAIN(TstPortal)
#include "tst_portal.moc"
