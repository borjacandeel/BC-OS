#pragma once
#include <QElapsedTimer>
#include <QObject>
#include <QStringList>
#include <atomic>
#include <functional>
#include <memory>

// Operaciones largas con archivos: de una en una, en un hilo aparte y con su progreso, comunes a todas las ventanas del programa.
// Antes, mover o copiar a otro disco dejaba la ventana (o el escritorio entero) sin responder hasta que acababa.
class FileWork : public QObject {
    Q_OBJECT
public:
    static FileWork *self();
    bool busy() const { return m_busy; }
    double progress() const { return m_progress; }          // 0–1
    QString label() const { return m_label; }
    QString detail() const { return m_detail; }             // «128 MB de 2,1 GB · quedan unos 40 segundos»
    bool stoppable() const { return m_busy && !m_steady; }
    void stop();                                            // la que está en marcha; las que esperan siguen

    // Lo que una operación usa desde su hilo
    class Run {
    public:
        bool stopped() const { return m_stop && *m_stop; }
        void of(qint64 total) { m_total = total; }          // bytes que hay por delante
        void at(qint64 done, const QString &say = {});      // bytes hechos hasta ahora
        void steady();                                      // desde aquí ya no se puede parar (quitando los originales)
        // Un programa de fuera: suma al progreso los bytes que va leyendo. 0: bien · −1: no arrancó · −2: parado
        int exec(const QString &prog, const QStringList &args, QString *errors = nullptr);
    private:
        friend class FileWork;
        void tell(bool steady, const QString &say);
        std::shared_ptr<std::atomic<bool>> m_stop;          // nulo: se hace en el sitio, sin que nadie mire
        qint64 m_total = 0, m_done = 0;
        QElapsedTimer m_last;
    };
    void add(const QString &label, std::function<void(Run &)> work, std::function<void()> done);

    // Llevar algo a otra carpeta, moviéndolo o (keep) copiándolo. Dentro del mismo disco mover es al momento; lo demás se copia
    // entero al lado, con otro nombre, y solo entonces ocupa su sitio: nunca queda medio archivo con el nombre bueno.
    struct Haul {
        QString from, dir; bool keep = true;
        std::function<QString()> place;                     // dónde queda, mirado justo antes de ponerlo («»: en ningún sitio)
        std::function<void(const QString &, bool)> settled; // cómo ha acabado ese sitio (puede faltar)
        QString to; bool ok = false;
    };
    using Hauls = QList<Haul>;
    void haul(Hauls l, const QString &label, std::function<void(const Hauls &, const QString &why)> done);
    static bool haulNow(Haul h);                            // en el mismo hilo que lo pide
    static qint64 weigh(const QString &path, const std::function<bool()> &stop = {}, qint64 *biggest = nullptr, int *items = nullptr);
    static QString nameOf(const QString &dir);              // «FOTOS», «Descargas»
    static QString left(qint64 seconds);                    // «quedan unos 40 segundos»
    static QString sizes(qint64 done, qint64 total);
signals:
    void changed();
private:
    FileWork();
    struct Job { QString label; std::function<void(Run &)> work; std::function<void()> done; };
    void next();
    void hear(qint64 done, qint64 total, bool steady, const QString &say);
    static int slide(const QString &from, const QString &to);
    static QString carry(Hauls &l, Run &run);
    static bool drop(const QString &path);
    QList<Job> m_line;
    std::shared_ptr<std::atomic<bool>> m_stop;
    bool m_busy = false, m_steady = false;
    double m_progress = 0;
    QString m_label, m_detail;
    QElapsedTimer m_since;
    class QThread *m_thread = nullptr;
};
