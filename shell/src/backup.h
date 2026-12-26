#pragma once
#include "sysbus.h"
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

class Volumes;

// Copias de seguridad. Las hace «bc-copias» (rsync, con enlaces duros) en segundo plano; aquí se elige el disco, se sigue
// lo que va haciendo por su archivo de estado y se miran y recuperan las copias, que son carpetas normales.
class Backup : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool configured READ configured NOTIFY changed)
    Q_PROPERTY(bool present READ present NOTIFY changed)          // el disco está conectado y abierto
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(QString diskName READ diskName NOTIFY changed)
    Q_PROPERTY(bool encrypted READ encrypted NOTIFY changed)       // el disco de las copias va cifrado
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)        // {estado, error, pct, resta, libre, total, n, …}
    Q_PROPERTY(QString summary READ summary NOTIFY changed)        // una línea para la barra y Ajustes
    Q_PROPERTY(QString lastText READ lastText NOTIFY changed)
    Q_PROPERTY(QString oldestText READ oldestText NOTIFY changed)
    Q_PROPERTY(QString every READ every WRITE setEvery NOTIFY changed)          // hora | dia | semana | manual
    Q_PROPERTY(bool onBattery READ onBattery WRITE setOnBattery NOTIFY changed)
    Q_PROPERTY(QStringList excluded READ excluded NOTIFY changed)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY changed)     // busca discos para elegir
    Q_PROPERTY(QVariantList disks READ disks NOTIFY disksChanged)  // [{id, uuid, name, size, ready, note}]
    Q_PROPERTY(QString preparing READ preparing NOTIFY disksChanged)             // disco que se está borrando
    Q_PROPERTY(QString error READ error NOTIFY disksChanged)
    Q_PROPERTY(QVariantList copies READ copies NOTIFY copiesChanged)             // [{id, text, monthName}], de la más antigua a la última
    Q_PROPERTY(QVariantList sources READ sources NOTIFY copiesChanged)           // equipos y usuarios con copias en el disco
    Q_PROPERTY(int source READ source WRITE setSource NOTIFY copiesChanged)
    Q_PROPERTY(bool restoring READ restoring NOTIFY restoringChanged)
public:
    explicit Backup(Volumes *volumes = nullptr, QObject *parent = nullptr);
    bool configured() const { return !m_uuid.isEmpty(); }
    bool encrypted() const { return !m_crypt.isEmpty(); }
    bool present() const { return !m_mount.isEmpty(); }
    bool running() const;
    QString diskName() const { return m_name; }
    QVariantMap state() const { return m_state; }
    QString summary() const;
    QString lastText() const { return when(m_state.value("ultima").toString()); }
    QString oldestText() const { return when(m_state.value("primera").toString()); }
    QString every() const { return m_every; }
    void setEvery(const QString &v);
    bool onBattery() const { return m_battery; }
    void setOnBattery(bool on);
    QStringList excluded() const { return m_excluded; }
    bool watching() const { return m_watchDisks; }
    void setWatching(bool on);
    QVariantList disks() const { return m_disks; }
    QString preparing() const { return m_preparing; }
    QString error() const { return m_error; }
    QVariantList copies() const { return m_copies; }
    QVariantList sources() const { return m_sources; }
    int source() const { return m_source; }
    void setSource(int i);
    bool restoring() const { return m_restoring; }

    void serve();                                                  // el panel: copia al conectar el disco y avisa si algo va mal
    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void use(const QString &id);                       // guardar las copias en este disco tal como está
    Q_INVOKABLE void erase(const QString &id, const QString &pass = {});   // borrarlo entero, prepararlo (cifrado, si hay contraseña) y usarlo
    Q_INVOKABLE void forget();                                     // dejar de usarlo; las copias se quedan en el disco
    Q_INVOKABLE void exclude(const QString &path, bool on);
    Q_INVOKABLE void chooseExcluded(const QString &title);
    // Mirar y recuperar. id vacío: lo que hay ahora en el equipo. rel: ruta dentro de la carpeta personal
    Q_INVOKABLE void loadCopies();
    Q_INVOKABLE QString pathOf(const QString &id, const QString &rel) const;
    Q_INVOKABLE void ls(const QString &id, const QString &rel);
    Q_INVOKABLE void seek(const QString &from, const QString &rel, const QStringList &names, int dir);   // siguiente copia en que cambia
    Q_INVOKABLE QStringList conflicts(const QString &id, const QString &rel, const QStringList &names) const;
    Q_INVOKABLE void restore(const QString &id, const QString &rel, const QStringList &names, const QString &mode);   // sustituir | ambos | omitir
    Q_INVOKABLE void restoreAll(const QString &id);
    Q_INVOKABLE bool has(const QString &id, const QString &rel) const { return QFileInfo::exists(pathOf(id, rel)); }

    static QDateTime stamp(const QString &id);                     // «2026-12-24 18.30.05»
    static QString when(const QString &id, const QDateTime &now = {});
    static QVariantList candidates(const DbusObjects &o);
    static QVariantList list(const QString &dir);
    static QString signature(const QString &dir, const QStringList &names);
    static QString keepName(const QString &path, const QString &id);   // «informe (24 dic 2026).txt»
signals:
    void changed();
    void disksChanged();
    void copiesChanged();
    void restoringChanged();
    void listed(const QString &id, const QString &rel, bool exists, const QVariantList &items);
    void found(const QString &id, bool ok);                        // ok: hay una copia distinta en esa dirección
    void restored(int count, const QString &error);
    void notice(const QString &title, const QString &body);
private:
    QString confPath() const, statePath() const;
    void readConf();
    void writeConf();
    void readState();
    void locate();
    void scanDisks();
    void setFs(const QString &uuid, const QString &name, const QString &crypt = {});
    ObjectMirror *mirror();
    Volumes *m_volumes;
    ObjectMirror *m_mirror = nullptr;
    QFileSystemWatcher m_watch;
    QTimer m_settle, m_overdue;
    QString m_uuid, m_name, m_crypt, m_machine, m_every = QStringLiteral("hora"), m_mount, m_preparing, m_error, m_toldError;
    QStringList m_excluded;
    QVariantMap m_state;
    QVariantList m_disks, m_copies, m_sources;
    int m_source = 0;
    bool m_battery = false, m_watchDisks = false, m_restoring = false, m_serve = false;
};
