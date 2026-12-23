#pragma once
#include <QFile>
#include <QGuiApplication>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTextStream>
#include <functional>

// Revisión de textos (BC_TEXTOS=<archivo>): al salir escribe los textos visibles que no caben. Una línea por texto:
//   cortado   acaba en «…» o pierde líneas · desborda  más ancho o alto que su sitio
//   recortado lo tapa el borde de un contenedor · pisa  se dibuja encima de otro texto
namespace Revision {
inline QRectF pintado(QQuickItem *t) {      // lo que ocupa la tinta, en coordenadas de la ventana
    const qreal cw = t->property("contentWidth").toReal(), ch = t->property("contentHeight").toReal();
    const int h = t->property("effectiveHorizontalAlignment").toInt(), v = t->property("verticalAlignment").toInt();
    const qreal x = h & Qt::AlignRight ? t->width() - cw : h & Qt::AlignHCenter ? (t->width() - cw) / 2 : 0;
    const qreal y = v & Qt::AlignBottom ? t->height() - ch : v & Qt::AlignVCenter ? (t->height() - ch) / 2 : 0;
    return t->mapRectToScene(QRectF(x, y, cw, ch));
}
inline void textos(const QString &file) {
    QFile f(file);
    if (!f.open(QIODevice::WriteOnly)) return;
    QTextStream out(&f);
    for (QWindow *w : QGuiApplication::allWindows()) {
        auto *qw = qobject_cast<QQuickWindow *>(w);
        if (!qw || !qw->isVisible()) continue;
        QList<QPair<QRectF, QQuickItem *>> vistos;
        std::function<void(QQuickItem *, qreal, QRectF)> ver = [&](QQuickItem *it, qreal op, QRectF clip) {
            if (!it->isVisible()) return;
            op *= it->opacity();
            if (op < 0.05) return;
            if (it->clip()) clip = clip.intersected(it->mapRectToScene(QRectF(0, 0, it->width(), it->height())));
            // Lo que se desplaza puede quedar a medias en su dirección (y pasar por debajo de una barra): solo cuenta la otra
            if (it->inherits("QQuickFlickable")) {
                const QRectF r = it->mapRectToScene(QRectF(0, 0, it->width(), it->height()));
                if (!r.intersects(clip)) return;
                if (it->property("contentHeight").toReal() > it->height() + 1) { clip.setTop(-1e6); clip.setBottom(1e6); }
                if (it->property("contentWidth").toReal() > it->width() + 1) { clip.setLeft(-1e6); clip.setRight(1e6); }
            }
            if (it->inherits("QQuickText") && !it->property("text").toString().trimmed().isEmpty()) {
                const QRectF r = pintado(it);
                const qreal cw = it->property("contentWidth").toReal(), ch = it->property("contentHeight").toReal();
                const QString t = it->property("text").toString().simplified().left(90);
                const auto di = [&](const char *q, const QString &mas = {}) {
                    out << q << '\t' << t << '\t' << qRound(r.x()) << ',' << qRound(r.y()) << ' ' << qRound(it->width()) << "/" << qRound(it->implicitWidth()) << '\t' << mas << '\n'; };
                if (!clip.intersects(r)) return;          // fuera de la vista: no se ve nada, ni bien ni mal
                if (it->property("truncated").toBool()) di("cortado");
                else if (cw > it->width() + 1.5 && it->width() > 0) di("desborda");
                else if (ch > it->height() + 3 && it->height() > 0) di("desborda", "alto");
                const QRectF v = r.intersected(clip);
                if (r.width() - v.width() > 1.5 || r.height() - v.height() > 4) di("recortado");
                for (const auto &o : vistos) {
                    const QRectF x = o.first.intersected(v);
                    if (x.width() > 3 && x.height() > 5) di("pisa", o.second->property("text").toString().simplified().left(50));
                }
                vistos.append({v, it});
            }
            for (QQuickItem *c : it->childItems()) ver(c, op, clip);
        };
        ver(qw->contentItem(), 1, QRectF(0, 0, qw->width(), qw->height()));
    }
}
}
