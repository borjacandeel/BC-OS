#pragma once
#include <QDateTime>
#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QHash>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <array>
#include <functional>
// Tiempo de uso: cuánto se usa cada app, hora a hora, y los límites. El panel apunta la app de delante mientras el equipo está
// en uso; Ajustes lee lo mismo y guarda los límites. Nada sale del equipo:
//   ~/.local/share/bc/uso/AAAA-MM-DD.json   un día (solo lo escribe el panel; se guardan cinco semanas)
//   ~/.config/bc/tiempo-uso.json            ajustes, límites y código (solo los escribe Ajustes)
struct UsageApp { QString name, cat; std::array<int, 24> h{}; int total() const { int t = 0; for (int x : h) t += x; return t; } };
struct UsageDay {
    QMap<QString, UsageApp> apps, notes, opens;      // segundos en pantalla · avisos recibidos · primera app tras volver al equipo
    std::array<int, 24> wakes{};                     // veces que se ha vuelto al equipo
    QMap<QString, qint64> skip; QStringList told;    // límites saltados (hasta cuándo; −1 = todo el día) · avisos ya dados
    int total() const { int t = 0; for (const UsageApp &a : apps) t += a.total(); return t; }
    static UsageDay read(const QByteArray &json); QByteArray write() const;
};

class Usage : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool on READ on WRITE setOn NOTIFY changed)
    Q_PROPERTY(bool weekly READ weekly WRITE setWeekly NOTIFY changed)            // informe semanal
    Q_PROPERTY(bool hasCode READ hasCode NOTIFY changed)
    Q_PROPERTY(QVariantList limits READ limits NOTIFY changed)                    // {id, on, apps, cats, min: [lunes…domingo]}
    Q_PROPERTY(QVariantMap downtime READ downtime NOTIFY changed)                 // {on, from, to, days: [lunes…domingo]}
    Q_PROPERTY(QStringList allowed READ allowed NOTIFY changed)
    Q_PROPERTY(int rev READ rev NOTIFY dataChanged)                               // sube cuando hay datos nuevos
    Q_PROPERTY(QVariantMap block READ block NOTIFY blockChanged)                  // la app de delante ha llegado a su límite
    Q_PROPERTY(QString shut READ shut NOTIFY shutChanged)                         // qué está cerrado ahora (límites acabados, inactividad); cambia con isBlocked
public:
    explicit Usage(QObject *parent = nullptr);
    ~Usage() override;
    std::function<QDateTime()> clock = [] { return QDateTime::currentDateTime(); }; std::function<qint64()> steady;      // para las pruebas
    static QString configFile(); static QString dir(); static constexpr int kKeep = 36;
    bool on() const { return m_on; } void setOn(bool v); bool weekly() const { return m_weekly; } void setWeekly(bool v); bool hasCode() const { return !m_code.isEmpty(); }
    QVariantList limits() const { return m_limits; } QVariantMap downtime() const { return m_down; } QStringList allowed() const { return m_allowed; } int rev() const { return m_rev; } QVariantMap block() const { return m_block; } QString shut() const { return m_shut; }
    // ---- El panel
    Q_INVOKABLE void record();                       // empieza a apuntar (también vigila los ajustes)
    Q_INVOKABLE void front(const QString &id, const QString &name = {}, const QString &cat = {});      // vacío: el escritorio
    Q_INVOKABLE void away(bool v);                   // bloqueado, sin nadie delante o con la pantalla apagada
    Q_INVOKABLE void note(const QString &id, const QString &name, const QString &cat = {});
    Q_INVOKABLE void ignore(int seconds);            // salta el límite de la app de delante; −1: por hoy
    Q_INVOKABLE bool isBlocked(const QString &id, const QString &cat = {}) const { return !blockFor(id, cat).isEmpty(); }
    void flush(bool save = true);
    // ---- Ajustes
    Q_INVOKABLE void watch();                        // avisa (rev) cuando el panel guarda datos nuevos
    // Lo que enseña la gráfica: what = uso | avisos | consultas; un día por horas o la semana de ese día por días
    Q_INVOKABLE QVariantMap report(const QString &what, const QDate &day, bool week) const;
    Q_INVOKABLE void setLimit(const QVariantMap &l); Q_INVOKABLE void removeLimit(const QString &id); Q_INVOKABLE void setDowntime(const QVariantMap &d); Q_INVOKABLE void setAllowed(const QStringList &l);
    Q_INVOKABLE QVariantMap limitFor(const QString &app) const;       // el límite que es solo de esa app
    Q_INVOKABLE int usedToday(const QVariantMap &limit);
    Q_INVOKABLE bool setCode(const QString &old, const QString &code); Q_INVOKABLE bool tryCode(const QString &code); Q_INVOKABLE int codeWait() const;      // segundos de espera tras varios fallos
    Q_INVOKABLE void clear();
    Q_INVOKABLE static QDate weekStart(const QDate &d); Q_INVOKABLE QDate oldest() const;
    Q_INVOKABLE static QString span(int seconds);    // «4 h 12 min»
    Q_INVOKABLE static QStringList cats(); Q_INVOKABLE static QString catName(const QString &id);
    Q_INVOKABLE void demo();
    static bool resting(const QVariantMap &down, const QDateTime &t); QVariantMap blockFor(const QString &id, const QString &cat = {}) const;
signals:
    void changed(); void dataChanged(); void blockChanged(); void shutChanged();
    void warned(const QString &kind, const QString &app, int minutes);            // quedan cinco minutos
    void weeklyReport(int perDay, int percent);                                   // percent: cambio respecto a la semana anterior (0 si no se sabe)
private:
    void load(); void save(); void roll(const QDate &d); void store(); void arm(); void judge(); void tell(); static UsageDay readDay(const QDate &d); bool matches(const QVariantMap &l, const QString &id, const QString &cat = {}) const; int used(const QVariantMap &l) const; bool skipped(const QString &key) const;
    bool m_on = false, m_weekly = true, m_rec = false, m_away = false, m_dirty = false; QVariantList m_limits; QVariantMap m_down, m_block; QStringList m_allowed; QString m_code;
    QDate m_date; UsageDay m_day; QString m_front, m_informed, m_shut; qint64 m_mark = 0, m_saved = 0; int m_rev = 0, m_bad = 0; qint64 m_badAt = 0; bool m_woke = true;
    QTimer m_tick; QElapsedTimer m_run; QFileSystemWatcher *m_watch = nullptr, *m_data = nullptr;
};
