#pragma once
#include <QDateTime>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QPointer>
#include <QQuickItem>
#include <QSize>
#include <QThread>
#include <QVariantList>
#include <QWaitCondition>
#include <QQuickWindow>
#include <atomic>
#include <functional>
#include <memory>

// Cámara: lee la webcam directamente del núcleo (V4L2), igual en x86 y en ARM. La imagen se descomprime ya al tamaño de la
// ventana, los efectos van en su hilo y el vídeo lo comprime ffmpeg con el sonido del micrófono.
struct CamFormat { quint32 fourcc = 0; int w = 0, h = 0; double fps = 0; };
struct CamDevice { QString path, name; QList<CamFormat> formats; };

// Lo que se pide al núcleo, aparte para poder probarlo con una cámara simulada
class V4l {
public:
    virtual ~V4l() = default;
    virtual QStringList nodes();
    virtual int open(const QByteArray &path);
    virtual void close(int fd);
    virtual int ctl(int fd, unsigned long req, void *arg);
    virtual void *map(size_t len, int fd, qint64 off);
    virtual void unmap(void *p, size_t len);
    virtual int wait(int fd, int ms);
    static V4l *use(V4l *other = nullptr);               // la que se usa; con argumento, la cambia (pruebas)
};

namespace Cam {
    QList<CamDevice> list(V4l *v);
    CamFormat best(const QList<CamFormat> &all, const QSize &want);
    QImage decode(const uchar *data, size_t len, const CamFormat &f, int stride, const QSize &fit);
    QStringList encoder(const CamFormat &in, bool raw, bool flip, const QString &mic, const QString &out, int cores);   // argumentos de ffmpeg
    QByteArray wrapStart(const CamFormat &f, bool raw);  // Matroska en directo: cabecera…
    QByteArray wrap(const QByteArray &frame, qint64 ms); // …y un fotograma con su hora, para que ffmpeg no la invente
    QByteArray exif(const QDateTime &when, const QString &model);
    QVariantMap meaning(const QString &code);            // qué hay en un código QR: {kind: web|wifi|codigo|correo|telefono|texto, …}
}

class CamRecorder;
class CamFeed : public QThread {
    Q_OBJECT
public:
    explicit CamFeed(QObject *parent = nullptr) : QThread(parent) {}
    ~CamFeed() override;
    struct Want { QString path, effect; QSize size, fit; bool mirror = true; double zoom = 1; };
    void want(const Want &w);
    void halt();
    QImage take();                                       // el último fotograma para pintar (vacío si no hay nuevo)
    QImage sample() { QMutexLocker l(&m_lock); return m_small; }   // pequeño y sin efecto, para las muestras
    void sampling(bool on) { m_sampling = on; }
    void still() { m_still = true; }
    void scan(bool on) { m_scan = on; }
    void record(const QString &file, const QString &mic);
    void finish();
signals:
    void live(const QString &path, const CamFormat &f);
    void lost(const QString &reason);                    // sin-camara | ocupada | sin-permiso | perdida | sin-formato
    void frame();
    void shot(const QImage &im);
    void code(const QString &text);
    void recorded(const QString &file, bool ok);
protected:
    void run() override;
private:
    bool stream(const Want &w);                          // false: volver a intentarlo dentro de un rato
    void demo();
    void picture(const uchar *data, size_t len, const CamFormat &f, int stride);
    QImage dress(const QImage &im, const Want &w, const QString &effect, bool flip) const;
    Want now() { QMutexLocker l(&m_lock); return m_want; }
    bool pause(int ms);
    QMutex m_lock; QWaitCondition m_wake;
    Want m_want; QImage m_frame, m_small; bool m_fresh = false;
    QString m_effect, m_from; qint64 m_faded = 0, m_scanned = 0, m_given = 0;
    std::atomic_bool m_stop{false}, m_still{false}, m_scan{false}, m_sampling{false};
    std::shared_ptr<CamRecorder> m_rec, m_past;
    QString m_recFile, m_recMic; bool m_recAsk = false;
};

class Camera : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)            // apagada | abriendo | viva | sin-camara | ocupada | sin-permiso | perdida | sin-formato
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged) // [{k, t}]
    Q_PROPERTY(QString device READ device WRITE setDevice NOTIFY stateChanged)
    Q_PROPERTY(QVariantList sizes READ sizes NOTIFY stateChanged)       // [{k, t}]
    Q_PROPERTY(QString size READ size WRITE setSize NOTIFY stateChanged)
    Q_PROPERTY(QSize live READ live NOTIFY stateChanged)
    Q_PROPERTY(QString effect READ effect WRITE setEffect NOTIFY lookChanged)
    Q_PROPERTY(bool mirror READ mirror WRITE setMirror NOTIFY lookChanged)
    Q_PROPERTY(qreal zoom READ zoom WRITE setZoom NOTIFY lookChanged)
    Q_PROPERTY(bool mic READ mic WRITE setMic NOTIFY lookChanged)
    Q_PROPERTY(bool recording READ recording NOTIFY recordingChanged)
    Q_PROPERTY(QStringList effects READ effects CONSTANT)
    Q_PROPERTY(bool sampling READ sampling WRITE setSampling NOTIFY lookChanged)   // hay muestras de efectos a la vista
public:
    explicit Camera(QObject *parent = nullptr);
    ~Camera() override;
    QString state() const { return m_state; }
    QVariantList devices() const;
    QString device() const { return m_device; }
    void setDevice(const QString &path);
    QVariantList sizes() const;
    QString size() const { return m_size.isValid() ? QStringLiteral("%1x%2").arg(m_size.width()).arg(m_size.height()) : QString(); }
    void setSize(const QString &s);
    QSize live() const { return m_live; }
    QString effect() const { return m_want.effect; }
    void setEffect(const QString &e);
    bool mirror() const { return m_want.mirror; }
    void setMirror(bool on);
    qreal zoom() const { return m_want.zoom; }
    void setZoom(qreal z);
    bool mic() const { return m_mic; }
    void setMic(bool on);
    bool recording() const { return !m_file.isEmpty(); }
    static QStringList effects();
    bool sampling() const { return m_sampling; }
    void setSampling(bool on) { if (on == m_sampling) return; m_sampling = on; m_feed.sampling(on); emit lookChanged(); }

    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void shoot(int of = 1);                                 // of = 4: la foto cuenta para una tira de cuatro
    Q_INVOKABLE void record();
    Q_INVOKABLE void finish();
    Q_INVOKABLE void scan(bool on) { m_feed.scan(on); }
    Q_INVOKABLE QVariantMap meaning(const QString &code) const { return Cam::meaning(code); }
    Q_INVOKABLE void forgetStrip() { m_strip.clear(); }
    Q_INVOKABLE static QString folder(bool video = false);
    Q_INVOKABLE static void discard(const QString &path);              // a la papelera

    void fit(const QSize &s, QQuickWindow *w);
    QImage take() { return m_feed.take(); }
    QImage sample() { return m_feed.sample(); }
signals:
    void stateChanged();
    void devicesChanged();
    void lookChanged();
    void recordingChanged();
    void frame();
    void taken(const QString &path, bool video);
    void counted(int n);                                                // fotos que lleva la tira
    void failed(const QString &what);                                   // foto | video
    void scanned(const QString &code);
private:
    void setState(const QString &s) { if (s == m_state) return; m_state = s; emit stateChanged(); }
    void look();
    void refresh();
    void keep(const QImage &im);
    void watch();                                                      // minimizada, tapada o con la pantalla bloqueada: la cámara se apaga
    void run(bool on);
    static QString fresh(bool video);
    CamFeed m_feed; CamFeed::Want m_want;
    QString m_state = "apagada", m_device, m_chosen, m_file; QSize m_size, m_live;
    QList<CamDevice> m_devices; QList<QImage> m_strip; QList<int> m_queue;
    bool m_on = false, m_running = false, m_mic = true, m_sampling = false; int m_away = 0; QPointer<QQuickWindow> m_window;
};

// Lo que ve la cámara, pintado a pantalla completa del elemento y recortado al centro
class CameraView : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QObject *source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(qreal radius MEMBER m_radius NOTIFY sourceChanged)                  // esquinas de la ventana
    Q_PROPERTY(bool frozen READ frozen WRITE setFrozen NOTIFY sourceChanged)
    Q_PROPERTY(bool sample MEMBER m_sample NOTIFY sourceChanged)                   // muestra pequeña, con su propio efecto
    Q_PROPERTY(QString effect READ effect WRITE setEffect NOTIFY sourceChanged)
public:
    explicit CameraView(QQuickItem *parent = nullptr);
    QObject *source() const { return m_source; }
    void setSource(QObject *s);
    bool ready() const { return !m_image.isNull(); }
    bool frozen() const { return m_frozen; }
    void setFrozen(bool f) { if (f == m_frozen) return; m_frozen = f; emit sourceChanged(); }
    QString effect() const { return m_effect; }
    void setEffect(const QString &e) { if (e == m_effect) return; m_effect = e; emit sourceChanged(); }
    Q_INVOKABLE void copy(QObject *view) { if (auto *v = qobject_cast<CameraView *>(view)) { m_image = v->m_image; m_dirty = true; emit readyChanged(); update(); } }
    Q_INVOKABLE void clear() { m_image = {}; m_dirty = true; emit readyChanged(); update(); }
    const QImage &image() const { return m_image; }
    void show(const QImage &im);
signals:
    void sourceChanged();
    void readyChanged();
    void shown();
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override;
private:
    void ask();
    QPointer<QObject> m_source; QImage m_image; QString m_effect; bool m_dirty = false, m_frozen = false, m_sample = false; qreal m_radius = 0; double m_cut = 0;
};
