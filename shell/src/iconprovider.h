#pragma once
// image://icono/<nombre>/<rrggbb>: icono «symbolic» del tema BC teñido de un color. Antes iba como «data:», que Qt carga
// siempre en segundo plano: al cambiar de color (elegir una fila, pasar a claro…) el icono desaparecía un par de fotogramas.
#include <QBuffer>
#include <QColor>
#include <QFile>
#include <QImageReader>
#include <QQuickImageProvider>

class IconProvider : public QQuickImageProvider {
public:
    IconProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &want) override {
        QFile f(QStringLiteral(":/BCShell/icons/%1.svg").arg(id.section('/', 0, 0)));
        const QColor c('#' + id.section('/', 1, 1));
        if (!f.open(QIODevice::ReadOnly) || !c.isValid()) return {};
        QByteArray svg = f.readAll();
        svg.replace("currentColor", QByteArrayLiteral("rgb(") + QByteArray::number(c.red()) + ',' + QByteArray::number(c.green()) + ',' + QByteArray::number(c.blue()) + ')');
        QBuffer b(&svg); b.open(QIODevice::ReadOnly);
        QImageReader r(&b, "svg");
        const QSize own = r.size();
        if (size) *size = own;
        if (want.isValid() && own.isValid()) r.setScaledSize(own.scaled(want, Qt::KeepAspectRatio));
        return r.read();
    }
};
