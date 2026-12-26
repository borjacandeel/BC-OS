// Nada se sale de la curva de la ventana ni deja rendijas: recorte de las fotos (RoundView) y sombra de las ventanas.
#include <QImage>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtTest>
#include "../src/roundview.h"
#include "../src/shadowframe.h"

class TstBordes : public QObject {
    Q_OBJECT
private slots:
    void recorte_data() { QTest::addColumn<double>("dpr"); QTest::addColumn<bool>("left");
        for (double d : {1.0, 1.25, 1.741, 2.0}) for (bool l : {false, true}) QTest::addRow("%.2f %d", d, l) << d << l; }
    void recorte() {
        QFETCH(double, dpr); QFETCH(bool, left);
        const QSizeF s(300, 200); const double r = 26;
        double area = 0;
        const auto list = RoundView::pieces(s, r, dpr, left);
        for (const auto &p : list) {
            QVERIFY(QRectF(-1e-6, -1e-6, s.width() + 2e-6, s.height() + 2e-6).contains(p.r));
            QVERIFY(p.o > 0 && p.o <= 1); area += p.r.width() * p.r.height() * p.o;
        }
        for (int i = 0; i < list.size(); ++i) for (int j = 0; j < i; ++j) { const QRectF x = list[i].r & list[j].r; QVERIFY(x.width() * x.height() < 1e-6); }   // sin solaparse
        const double corner = r * r * (1 - M_PI / 4);
        QVERIFY2(qAbs(area - (s.width() * s.height() - corner * (left ? 2 : 1))) < 1.5, qPrintable(QString::number(area)));
    }
    void sinRadio() { const auto l = RoundView::pieces({100, 50}, 0, 2, true); QCOMPARE(l.size(), 1); QCOMPARE(l[0].r, QRectF(0, 0, 100, 50)); }
    // El marco de la sombra: sin rendijas ni solapes, y lo que se deja fuera (el centro) es transparente en la imagen
    void marco() {
        const QImage i(QStringLiteral(BC_SRC "/assets/window-shadow.png"));
        for (const QSizeF s : {QSizeF(900, 600), QSizeF(130, 700), QSizeF(90, 60)}) {
            const auto l = ShadowFrame::pieces(s, i.size()); QVERIFY(!l.isEmpty());
            for (int a = 0; a < l.size(); ++a) { QVERIFY(QRectF(QPointF(), s).contains(l[a].to)); for (int b = 0; b < a; ++b) { const QRectF x = l[a].to & l[b].to; QVERIFY(x.width() * x.height() < 1e-6); } }
        }
        QImage left = i.convertToFormat(QImage::Format_ARGB32);
        for (const auto &p : ShadowFrame::pieces(i.size(), i.size())) { QCOMPARE(p.to, p.from); for (int y = int(p.from.top()); y < p.from.bottom(); ++y) for (int x = int(p.from.left()); x < p.from.right(); ++x) left.setPixel(x, y, 0); }
        for (int y = 0; y < left.height(); ++y) for (int x = 0; x < left.width(); ++x) QCOMPARE(qAlpha(left.pixel(x, y)), 0);
    }
    // Sin gráfica: las filas finas de la esquina siguen ahí cuando se repinta la ventana de debajo (se perdían a medio punto)
    void repintado() {
        QTemporaryDir t; QImage src(300, 300, QImage::Format_RGB32); src.fill(QColor(20, 200, 40)); QVERIFY(src.save(t.filePath("a.png")));
        qmlRegisterType<RoundView>("T", 1, 0, "RoundView");
        QQmlEngine e; QQmlComponent c(&e);
        c.setData("import QtQuick\nimport T\nRectangle { width: 200; height: 200; color: '#fe1a1a1a'\n Image { id: im; visible: false; width: 150; height: 150; source: '" + QUrl::fromLocalFile(t.filePath("a.png")).toEncoded() + "' }\n"
                  "RoundView { x: 20; y: 20.5; width: 150; height: 150; radius: 14; image: im; place: Qt.rect(0, 0, 150, 150) } }", QUrl());
        QScopedPointer<QQuickItem> r(qobject_cast<QQuickItem *>(c.create())); QVERIFY2(r, qPrintable(c.errorString()));
        QQuickWindow w; w.resize(200, 200); w.setColor(Qt::black); r->setParentItem(w.contentItem()); w.show(); QVERIFY(QTest::qWaitForWindowExposed(&w)); QTest::qWait(50);
        const auto green = [&](const QImage &i) { int n = 0; const qreal k = i.width() / 200.0; for (qreal y = 20.5; y < 170; y += 0.5) n += i.pixelColor(int(90 * k), int(y * k)).green() > 120; return n; };
        const int before = green(w.grabWindow()); QVERIFY2(before > 290, qPrintable(QString::number(before)));
        w.setColor(Qt::white); QCOMPARE(green(w.grabWindow()), before);
    }
    // La imagen cambia, se cierra y vuelve con el recorte puesto: siempre la textura de ahora (con la ya borrada, Fotos se cerraba)
    void cambiaDeImagen() {
        QTemporaryDir t; const QList<QColor> col{QColor(20, 200, 40), QColor(200, 30, 30), QColor(30, 60, 220)};
        for (int i = 0; i < 3; ++i) { QImage m(300, 300, QImage::Format_RGB32); m.fill(col[i]); QVERIFY(m.save(t.filePath(QString("%1.png").arg(i)))); }
        const auto url = [&](int i) { return QUrl::fromLocalFile(t.filePath(QString("%1.png").arg(i))); };
        QQmlEngine e; QQmlComponent c(&e);
        c.setData("import QtQuick\nimport T\nRectangle { width: 200; height: 200; color: 'gray'; property alias pic: l.item; property bool on: true; property url f\n"
                  "Loader { id: l; active: parent.on; sourceComponent: Image { cache: false; visible: false; width: 150; height: 150; source: f } }\n"
                  "RoundView { x: 20; y: 20; width: 150; height: 150; radius: 14; image: l.item; place: Qt.rect(0, 0, 150, 150) } }", QUrl());
        QScopedPointer<QQuickItem> r(qobject_cast<QQuickItem *>(c.createWithInitialProperties({{"f", url(0)}}))); QVERIFY2(r, qPrintable(c.errorString()));
        QQuickWindow w; w.resize(200, 200); r->setParentItem(w.contentItem()); w.show(); QVERIFY(QTest::qWaitForWindowExposed(&w));
        const auto now = [&] { const QImage i = w.grabWindow(); return i.pixelColor(i.width() / 2, i.height() / 2); };
        const auto like = [](const QColor &a, const QColor &b) { return qAbs(a.red() - b.red()) + qAbs(a.green() - b.green()) + qAbs(a.blue() - b.blue()) < 12; };
        for (int k = 0; k < 12; ++k) {
            r->setProperty("f", url(k % 3)); QTRY_VERIFY2(like(now(), col[k % 3]), qPrintable(QString("%1: %2").arg(k).arg(now().name())));
            if (k % 4 == 3) { r->setProperty("on", false); QTRY_VERIFY(like(now(), QColor("gray"))); r->setProperty("on", true); QTRY_VERIFY(like(now(), col[k % 3])); }
            if (k % 4 == 1) { r->setProperty("f", QUrl()); QTRY_VERIFY(like(now(), QColor("gray"))); }
        }
    }
    // La sombra llega por debajo del marco (32 px hacia dentro) en los cuatro lados: había 1 px sin sombra a la derecha y abajo
    void sombra() {
        const QImage i(QStringLiteral(BC_SRC "/assets/window-shadow.png")); QVERIFY(!i.isNull());
        const int w = i.width(), h = i.height();
        for (int k = 64; k < w - 64; ++k) for (int d = 28; d < 34; ++d)
            QVERIFY(qAlpha(i.pixel(d, k)) > 25 && qAlpha(i.pixel(w - 1 - d, k)) > 25 && qAlpha(i.pixel(k, d)) > 15 && qAlpha(i.pixel(k, h - 1 - d)) > 25);
    }
};
int main(int argc, char **argv) { qputenv("QT_QUICK_BACKEND", "software"); QGuiApplication a(argc, argv); TstBordes t; return QTest::qExec(&t, argc, argv); }
#include "tst_bordes.moc"
