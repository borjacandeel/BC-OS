#include "../src/htmlview.h"
#include <QPainter>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QtTest>

static const char *kLetter = R"(<html><head><style>.x{color:red}</style></head><body><div>Hola, <b>Ana</b>:</div><div><br></div><div>Te paso el <a href="https://bc.es/informe">informe del mes</a> y las fotos.</div><ul><li>Uno</li><li>Dos</li></ul><p style="color:#000000">Un saludo</p><script>alert(1)</script><blockquote type="cite"><div>El 3 dic, Ana escribió:</div><div>¿Lo tienes?</div><blockquote type="cite">Primero</blockquote></blockquote></body></html>)";
static const char *kNews = R"(<html><body style="margin:0;background:#f2f4f7"><table width="100%" cellpadding="0" cellspacing="0" bgcolor="#f2f4f7"><tr><td align="center" style="padding:24px"><table width="600" cellpadding="0" cellspacing="0" style="background:#fff;border-radius:16px;border:1px solid #dfe3ea"><tr><td style="background:linear-gradient(90deg,#1c5cff,#7a2cff);border-radius:16px 16px 0 0;padding:36px;color:#fff;font:700 28px Helvetica,Arial,sans-serif">Ofertas de invierno</td></tr><tr><td style="padding:28px;font:16px/1.5 Helvetica,Arial"><p>Todo lo que buscabas, a mitad de precio.</p><img src="https://tienda.es/foto.jpg" width="540" height="120"><table align="center" style="margin:24px auto"><tr><td style="background:#1c5cff;border-radius:22px;padding:12px 28px"><a href="https://tienda.es" style="color:#fff;text-decoration:none;font-weight:600">Ver la tienda</a></td></tr></table></td></tr></table></td></tr></table></body></html>)";
class TstHtml : public QObject {
    Q_OBJECT
    std::shared_ptr<HtmlPage> page(const QString &h, double w, bool hide = false, QStringList *asked = nullptr) { std::unique_ptr<HtmlEngine> e(HtmlView::engine()); if (!e) return nullptr; HtmlAsk a; a.family = "Inter"; a.hideQuote = hide; a.want = [asked](const QString &u) { if (asked) *asked << u; }; e->load(h, a); return e->run(w); }
    static QString words(const HtmlPage &p) { QString t; for (const HtmlOp &o : p.ops) if (o.kind == HtmlOp::Text) t += o.text; return t; }
    static void save(const HtmlPage &p, bool dark, const char *name) { if (!qEnvironmentVariableIsSet("BC_FOTO")) return; QImage i(QSize(int(p.width), int(p.height)) * 2, QImage::Format_ARGB32_Premultiplied); i.fill(dark && !p.styled ? QColor("#1e1e20") : Qt::white); QPainter q(&i); q.scale(2, 2); HtmlView::paint(q, p, QRectF(0, 0, p.width, p.height), {}, dark); q.end(); i.save(qEnvironmentVariable("BC_FOTO") + '/' + name + ".png"); }
private slots:
    void carta() {
        const auto p = page(kLetter, 600); if (!p) QSKIP("sin bc-html.so"); const QString t = words(*p); QVERIFY(t.contains("informe del mes")); QVERIFY(!t.contains("alert")); QVERIFY(!t.contains("color:red")); QVERIFY(t.contains("¿Lo tienes?")); QVERIFY(p->quoted); QVERIFY(!p->styled); QCOMPARE(p->urls, QStringList{"https://bc.es/informe"}); QCOMPARE(p->links.size(), 1); QVERIFY(p->links[0].r.width() > 60); save(*p, false, "carta"); save(*p, true, "carta-oscura");
        const auto h = page(kLetter, 600, true); QVERIFY(!words(*h).contains("¿Lo tienes?")); QVERIFY(h->height < p->height); QVERIFY(h->quoted);
        // Contestado entre líneas: no se esconde nada
        const auto m = page("<div>Arriba</div><blockquote type=\"cite\">cita</blockquote><div>respuesta</div>", 600, true); QVERIFY(words(*m).contains("cita")); QVERIFY(!m->quoted);
    }
    void boletin() { QStringList asked; const auto p = page(kNews, 700, false, &asked); if (!p) QSKIP("sin bc-html.so"); QVERIFY(p->styled); QVERIFY(p->remote); QVERIFY(asked.isEmpty()); QCOMPARE(p->urls, QStringList{"https://tienda.es"}); save(*p, false, "boletin"); const auto n = page(kNews, 380); QVERIFY(n->width >= 600); }
    void raro() {        // nada de lo que llegue puede tirar la app
        QString deep; for (int i = 0; i < 3000; ++i) deep += "<div><b><i>"; QStringList l{"", "<", "<table><tr><td><table>", deep + "fin", "<img src=\"data:image/png;base64,AAAA\">", "<a href=\"javascript:alert(1)\">x</a>", "<style>@import url(https://x.es/a.css); * { width: 99999999px; font-size: 1e9px }</style>hola", "<div style=\"position:absolute;top:-1e9px\">x</div>", QString("<td>&#0;&#xffffff;</td>"), "<table width=\"-5\" cellpadding=\"99999\"><td colspan=\"100000\" rowspan=\"65000\">x", "<svg><path d='M0 0'/></svg><iframe src='https://x.es'></iframe>", "<div style='background:url(cid:x) repeat;width:50000px;height:50000px'>a</div>", "<ol start=\"99999999999\"><li>a</ol><p style=\"margin:-9999em;line-height:0\">b" };
        QRandomGenerator r(7); const QString bits[]{"<table>", "<tr>", "<td width=10%>", "</td>", "<div style='float:left;width:50%'>", "</div>", "<p>", "texto ", "<span style='display:flex'>", "</span>", "<li>", "<b>", "<center>", "</table>", "&nbsp;", "<br>", "<blockquote type=cite>", "<div style='display:inline-block;height:100%'>", "<h1 style='position:relative;left:9px'>"}; for (int k = 0; k < 150; ++k) { QString s; for (int i = 0; i < 80; ++i) s += bits[r.bounded(int(std::size(bits)))]; l << s; }
        for (const QString &s : std::as_const(l)) { const auto p = page(s, 500); if (!p && s.isEmpty()) QSKIP("sin bc-html.so"); QVERIFY(p); QImage i(200, 200, QImage::Format_ARGB32_Premultiplied); i.fill(0); QPainter q(&i); HtmlView::paint(q, *p, QRectF(0, 0, 200, 200), {}, true); QVERIFY(p->urls.isEmpty()); }
    }
    void sinModulo() { const auto p = HtmlView::plain(kLetter, 500, "Inter", 14); QVERIFY(words(*p).contains("informe del mes")); QCOMPARE(p->urls, QStringList{"https://bc.es/informe"}); QVERIFY(p->height > 60); }
    void vista() {
        QQuickWindow w; w.resize(640, 480); w.show(); auto *v = new HtmlView(w.contentItem()); v->setFamily("Inter"); v->setWidth(600); QString big = "<p>Principio</p>"; for (int i = 0; i < 3000; ++i) big += "<p>Párrafo número " + QString::number(i) + " con unas cuantas palabras y un <a href=\"https://bc.es/" + QString::number(i) + "\">enlace</a>.</p>"; QElapsedTimer t; t.start(); v->setViewHeight(480); v->setHtml(big); QTRY_VERIFY_WITH_TIMEOUT(v->ready(), 20000); qInfo() << "3000 párrafos listos en" << t.elapsed() << "ms";
        QVERIFY(v->implicitHeight() > 20000); t.start(); v->setViewTop(20000); qInfo() << "salto:" << t.nsecsElapsed() / 1000 << "µs en el hilo de la ventana"; QCOMPARE(v->find("párrafo número 2999"), 1); QVERIFY(v->showMatch(0) > 20000); v->selectAll(); QVERIFY(v->selectedText().startsWith("Principio\n\nPárrafo número 0 con unas cuantas")); v->setHtml("<p>Otro</p>"); QTRY_VERIFY(v->ready()); QCOMPARE(v->text(), QString("Otro")); QVERIFY(!v->selected());
    }
    // Sin gráfica, los trozos del mensaje y lo seleccionado salían un instante en la esquina de la ventana (Qt hasta la 6.12.1)
    void enSuSitio() {
        QQuickWindow w; w.setColor(Qt::black); w.resize(640, 480); w.show(); auto *v = new HtmlView(w.contentItem()); v->setFamily("Inter"); v->setPosition({300, 200}); v->setWidth(300); v->setViewHeight(280);
        const auto clean = [&](const char *when) { const QImage i = w.grabWindow().convertToFormat(QImage::Format_RGB32); const qreal k = i.width() / 640.; int bad = 0; for (int y = 0; y < 199 * k; ++y) for (int x = 0; x < i.width(); ++x) bad += i.pixel(x, y) != 0xff000000; if (bad) qWarning() << when << bad << "puntos fuera de sitio"; return !bad; };
        QVERIFY(clean("vacío")); QString t; for (int i = 0; i < 200; ++i) t += "<p style=\"background:#fff;color:#f00\">Un párrafo de prueba con su texto</p>"; v->setHtml(t);
        for (int i = 0; i < 40; ++i) { QTest::qWait(16); QVERIFY(clean("al llegar")); } QVERIFY(v->ready()); const QImage i = w.grabWindow().convertToFormat(QImage::Format_RGB32); int seen = 0; for (int y = i.height() / 2; y < i.height(); ++y) for (int x = i.width() / 2; x < i.width(); ++x) seen += i.pixel(x, y) != 0xff000000; QVERIFY(seen > 5000);        // y en el suyo, sí
        v->selectAll(); QVERIFY(clean("al seleccionar")); v->clearSelection(); QVERIFY(clean("al soltar")); v->find("prueba"); QVERIFY(clean("al buscar"));
    }
};
QTEST_MAIN(TstHtml)
#include "tst_html.moc"
