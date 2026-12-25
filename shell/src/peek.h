#pragma once
#include <QImage>
#include <QObject>
#include <QProcess>
#include <QQuickImageProvider>
#include <QVariantMap>

// Vista rápida (Espacio): datos del archivo leídos en otro hilo —nada bloquea la animación, tampoco en un USB lento—,
// páginas de PDF (pdftoppm, de poppler) y fotograma de los vídeos (ffmpeg, que trae mpv).
class Peek : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString playing READ playing NOTIFY playingChanged)   // audio que suena en la Vista rápida
public:
    explicit Peek(QObject *parent = nullptr) : QObject(parent) {}
    ~Peek() override { stop(); }
    static QVariantMap read(const QString &path);
    Q_INVOKABLE void load(const QString &path);                      // al acabar, loaded(datos)
    Q_INVOKABLE static QString page(const QString &path, int n);     // image://vista/pdf/<n>/<ruta>
    Q_INVOKABLE static QString image(const QString &path, qreal radius, qint64 stamp = 0);   // radio de las esquinas (fracción del ancho); stamp: fecha, para releerla si cambia
    Q_INVOKABLE static QString frame(const QString &path);           // image://vista/video/0/<ruta>
    Q_INVOKABLE void play(const QString &path);
    Q_INVOKABLE void stop();
    QString playing() const { return m_playing; }
signals:
    void loaded(const QVariantMap &info);
    void playingChanged();
private:
    QProcess *m_player = nullptr;
    QString m_playing;
};

class PeekProvider : public QQuickImageProvider {
public:
    PeekProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
};
