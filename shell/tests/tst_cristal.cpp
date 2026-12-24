// El cristal de las barras laterales sale igual con la columna guardada (al cambiar el alto de la ventana) que calculado entero
#include <QImage>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QtTest>
#include "../src/glassprovider.h"

class TstCristal : public QObject {
    Q_OBJECT
    QTemporaryDir m_dir;
private slots:
    void initTestCase() {
        qputenv("XDG_CONFIG_HOME", m_dir.path().toUtf8()); qputenv("XDG_CACHE_HOME", (m_dir.path() + "/c").toUtf8());
        QImage im(640, 400, QImage::Format_RGB32);
        for (int y = 0; y < 400; ++y) for (int x = 0; x < 640; ++x) im.setPixel(x, y, qRgb(x * 255 / 640, y * 255 / 400, 255 - x * 200 / 640));
        QVERIFY(im.save(m_dir.path() + "/f.png")); QVERIFY(QDir().mkpath(m_dir.path() + "/bc"));
        QFile f(m_dir.path() + "/bc/wallpaper"); QVERIFY(f.open(QIODevice::WriteOnly)); f.write((m_dir.path() + "/f.png\n").toUtf8());
    }
    void columna_data() {
        QTest::addColumn<int>("x"); QTest::addColumn<int>("y"); QTest::addColumn<QString>("tinte");
        QTest::newRow("dentro") << 100 << 60 << "601c1c1e"; QTest::newRow("claro") << 100 << 60 << "60f5f5f7";
        QTest::newRow("sale por la izquierda") << -40 << 60 << "601c1c1e"; QTest::newRow("sale por abajo") << 100 << 520 << "601c1c1e";
        QTest::newRow("sale por la derecha y arriba") << 1200 << -30 << "601c1c1e";
    }
    void columna() {
        QFETCH(int, x); QFETCH(int, y); QFETCH(QString, tinte);
        GlassProvider seguido;
        for (int h = 300; h < 360; h += 13) {
            const QString id = QString("%1_%2_210_%3_12_1280_800_0_L_M_%4_40_0_21ffffff_0dffffff_0_73000000_0").arg(x).arg(y).arg(h).arg(tinte);
            GlassProvider suelto; QSize a, b;
            const QImage uno = suelto.requestImage(id, &a, {}), otro = seguido.requestImage(id, &b, {});
            QCOMPARE(a, b); QVERIFY(!uno.isNull()); QCOMPARE(otro, uno);
        }
    }
};
QTEST_GUILESS_MAIN(TstCristal)
#include "tst_cristal.moc"
