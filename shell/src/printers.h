#pragma once
#include <QObject>
#include <QTemporaryDir>
#include <QVariantList>
#include <functional>
#include <memory>

// Impresoras (CUPS): las del equipo con su estado y su tinta, buscar en la red y por USB, añadir sin controlador (IPP) o con
// el PPD que mejor encaje, trabajos en cola, y la hoja «Imprimir» de las apps (todo pasa por un PDF propio, con vista previa).
class Printers : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)          // está CUPS
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)            // [{name, title, model, location, state, note, isDefault, jobs, inks, color, duplex, papers, paper, accepting}]
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY changed)            // [{id, printer, title, user, state}]
    Q_PROPERTY(QVariantList found READ found NOTIFY foundChanged)     // impresoras por añadir
    Q_PROPERTY(bool scanning READ scanning NOTIFY foundChanged)
    Q_PROPERTY(QString adding READ adding NOTIFY foundChanged)        // la que se está añadiendo
    Q_PROPERTY(QString error READ error NOTIFY foundChanged)
    Q_PROPERTY(QVariantMap doc READ doc NOTIFY docChanged)            // {title, pages, page, image, busy, error}
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY changed)   // consulta cada 3 s mientras se ve
public:
    explicit Printers(QObject *parent = nullptr);
    bool available() const;
    QVariantList list() const { return m_list; }
    QVariantList jobs() const { return m_jobs; }
    QVariantList found() const { return m_found; }
    bool scanning() const { return m_scanning; }
    QString adding() const { return m_adding; }
    QString error() const { return m_error; }
    QVariantMap doc() const { return m_doc; }
    bool watching() const { return m_watch != 0; }
    void setWatching(bool on);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void scan();
    Q_INVOKABLE void add(const QVariantMap &device);
    Q_INVOKABLE void addAddress(const QString &host);                 // por IP o nombre, sin buscarla
    Q_INVOKABLE void remove(const QString &name);
    Q_INVOKABLE void setDefault(const QString &name);
    Q_INVOKABLE void setPaused(const QString &name, bool paused);
    Q_INVOKABLE void cancelJob(int id);
    Q_INVOKABLE void testPage(const QString &name);
    // Hoja «Imprimir»
    Q_INVOKABLE void openFiles(const QStringList &paths, const QString &paper = QStringLiteral("A4"));
    Q_INVOKABLE void openText(const QString &title, const QString &text, const QString &paper = QStringLiteral("A4"));
    Q_INVOKABLE void showPage(int n);
    Q_INVOKABLE void print(const QString &printer, const QVariantMap &options);   // {copies, pages, mono, duplex, paper, landscape}
    Q_INVOKABLE void savePdf(const QString &title);
    Q_INVOKABLE void closeDoc();
    Q_INVOKABLE static bool canPrint(const QString &path);

    static QVariantMap describe(const QVariantMap &ipp, const QString &defaultName);
    static QVariantList parseDevices(const QString &lpinfo, const QStringList &knownUris);
    static QString queueName(const QString &title, const QStringList &taken);
    static QString reasonText(const QStringList &reasons, int state);
    static QString bestDriver(const QString &lpinfo, const QString &model);
signals:
    void changed();
    void foundChanged();
    void docChanged();
    void added(const QString &name);
    void printed(bool ok, const QString &message);
    void saved(const QString &path);
protected:
    void timerEvent(QTimerEvent *) override { refresh(); }
private:
    void admin(const QStringList &args, std::function<void(bool, const QString &)> done, int timeoutMs = 60000);
    void install(const QString &name, const QVariantMap &d, const QString &driver, bool retry);
    void setDoc(const QVariantMap &patch);
    void makePdf(std::function<QString(const QString &)> work, const QString &title);
    void finishAdd(const QString &error, const QString &name = {});
    QVariantList m_list, m_jobs, m_found; bool m_scanning = false, m_reading = false; QString m_adding, m_error; int m_watch = 0;
    QVariantMap m_doc; std::unique_ptr<QTemporaryDir> m_dir; QString m_pdf; int m_turn = 0;
};
