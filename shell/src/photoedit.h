#pragma once
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QQuickImageProvider>
#include <QRectF>
#include <QVariantMap>

// Edición de Fotos, sin perder el original: la primera vez que se guarda, el original pasa a ~/.local/share/bc/fotos/
// originales (con los ajustes al lado, para seguir donde se dejó) y en su sitio queda la foto revelada, con su EXIF.
// Ajustes de -1 a 1 (0 = sin tocar): exposicion, brillantez, altas, sombras, contraste, brillo, negro, saturacion,
// intensidad, calidez, tinte; de 0 a 1: nitidez, vineta. filtro: nombre y fuerza (0 a 1). Giro: giro (0-3 a la
// izquierda), espejo, nivel (grados, -45 a 45) y recorte (x, y, w, h de 0 a 1 sobre la foto ya girada).
class PhotoEdit : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY opened)
    Q_PROPERTY(QVariantMap params READ params NOTIFY paramsChanged)
    Q_PROPERTY(QString preview READ preview NOTIFY previewChanged)      // image://revelado/<n>
    Q_PROPERTY(QString before READ before NOTIFY opened)                // el original, para comparar
    Q_PROPERTY(bool ready READ ready NOTIFY opened)
    Q_PROPERTY(bool saving READ saving NOTIFY savingChanged)
    Q_PROPERTY(bool dirty READ dirty NOTIFY paramsChanged)
    Q_PROPERTY(bool edited READ edited NOTIFY opened)                   // hay un original al que volver
    Q_PROPERTY(qreal ratio READ ratio NOTIFY previewChanged)            // ancho / alto de lo que se enseña
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY paramsChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY paramsChanged)
    Q_PROPERTY(bool cropping READ cropping WRITE setCropping NOTIFY paramsChanged)   // enseña la foto entera, sin recortar
public:
    explicit PhotoEdit(QObject *parent = nullptr);
    QString path() const { return m_path; }
    QVariantMap params() const { return m_params; }
    QString preview() const { return m_shown ? QStringLiteral("image://revelado/%1").arg(m_shown) : QString(); }
    QString before() const { return m_small.isNull() ? QString() : QStringLiteral("image://revelado/0-%1").arg(m_serial); }
    bool ready() const { return !m_small.isNull(); }
    bool saving() const { return m_saving; }
    bool dirty() const { return m_params != m_saved; }
    bool edited() const { return m_edited; }
    qreal ratio() const { return m_ratio; }
    bool canUndo() const { return m_undo.size() > 0; }
    bool canRedo() const { return m_redo.size() > 0; }
    bool cropping() const { return m_cropping; }
    void setCropping(bool on) { if (on == m_cropping) return; m_cropping = on; emit paramsChanged(); render(); }

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void set(const QString &key, const QVariant &value);     // mientras se arrastra (no entra en «deshacer»)
    Q_INVOKABLE void commit();                                          // al soltar: un paso de «deshacer»
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    Q_INVOKABLE void reset(const QStringList &keys = {});               // sin claves, todo
    Q_INVOKABLE void rotate();                                          // 90° a la izquierda
    Q_INVOKABLE void flip();
    Q_INVOKABLE void enhance();                                         // «Mejorar»: mira la foto y elige los ajustes
    Q_INVOKABLE void save();
    Q_INVOKABLE void revert();                                          // vuelve al original
    Q_INVOKABLE void rotateFile(const QString &path);                   // girar desde la biblioteca, sin abrir la edición
    Q_INVOKABLE static bool hasOriginal(const QString &path);
    Q_INVOKABLE QString thumb(const QString &filter) const { return QStringLiteral("image://revelado/f-%1-%2").arg(m_serial).arg(filter); }
    Q_INVOKABLE QVariantList histogram() const { return m_hist; }        // 64 columnas de 0 a 1
    Q_INVOKABLE static QVariantMap constrain(const QVariantMap &crop, qreal photoRatio, qreal want);   // recorte con proporción fija, centrado

    // Partes puras (pruebas)
    static QImage develop(const QImage &src, const QVariantMap &p, bool crop = true, qreal scale = 1);
    static QVariantMap autoParams(const QImage &src);
    static QByteArray exifOf(const QByteArray &jpeg);                   // bloque APP1 con la orientación puesta a «normal»
    static bool writeImage(const QImage &im, const QString &path, const QByteArray &exif);
    static QStringList filters();
    static QImage served(const QString &id);
signals:
    void opened();
    void paramsChanged();
    void previewChanged();
    void savingChanged();
    void saved(const QString &from, const QString &to);
    void failed(const QString &message);
private:
    void render();
    void show(const QImage &im);
    static QVariantMap clean(QVariantMap p);
    static QString store();
    static QString linkOf(const QString &path);
    static bool link(const QString &path, const QString &id);
    static QString writeEdited(const QString &path, const QVariantMap &params, QString *to);   // devuelve el error
    QString m_path, m_source;
    QVariantMap m_params, m_saved, m_last;
    QList<QVariantMap> m_undo, m_redo;
    QImage m_small;
    QVariantList m_hist;
    bool m_edited = false, m_saving = false, m_busy = false, m_again = false, m_cropping = false, m_enhance = false;
    int m_serial = 0, m_shown = 0;
    qreal m_ratio = 1, m_scale = 1;
};

class PhotoEditProvider : public QQuickImageProvider {
public:
    PhotoEditProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &) override { const QImage im = PhotoEdit::served(id); if (size) *size = im.size(); return im; }
};
