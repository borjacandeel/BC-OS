#pragma once
#include <QDateTime>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

class QFileSystemWatcher;

// Lista de fichas en un archivo JSON que comparten varios procesos (la app, el panel y el que sincroniza): cada cambio
// se hace con el archivo bloqueado y sobre lo último que haya escrito cualquiera, así nadie pisa a nadie.
class JsonStore : public QObject {
    Q_OBJECT
public:
    explicit JsonStore(const QString &file, QObject *parent = nullptr);
    const QVariantList &list() const & { return m_list; }
    QVariantList list() && { return m_list; }      // de uno temporal, una copia: se recorría una lista ya borrada
    bool edit(const std::function<bool(QVariantList &)> &change);   // false: no se ha escrito nada
    bool reload();                                                  // true si ha cambiado
    void watch();
    QString file() const { return m_file; }
    static QString dir();
    static QString newId();
signals:
    void changed();
private:
    QString m_file;
    QVariantList m_list;
    QByteArray m_stamp;
    QFileSystemWatcher *m_watch = nullptr;
    QByteArray stamp() const;
};

// Pide a «bc-cuentas» que sincronice un momento después del último cambio (y al salir, si quedaba algo)
class SyncKick : public QObject {
    Q_OBJECT
public:
    static SyncKick *instance();
    void soon();
    void now();
    static QString helper();
private:
    explicit SyncKick(QObject *parent);
    QTimer m_t;
};

// Calendario: eventos propios y de las cuentas de internet, ya con sus repeticiones calculadas.
//   calendario.json   [{id, uid, cal, title, date, time, dur, days, color, place, notes, url, alarms, rrule, ex, over, tz, …}]
//   calendarios.json  [{id, name, color, on, account, url, …}]
// «dirty» lleva los campos cambiados aquí que faltan por subir; «dead», que está borrado y falta decírselo al servidor.
class Agenda : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList calendars READ calendars NOTIFY changed)
    Q_PROPERTY(int rev READ rev NOTIFY changed)                      // para que lo calculado en QML se rehaga
    Q_PROPERTY(bool festivos READ festivos WRITE setFestivos NOTIFY changed)
    Q_PROPERTY(bool cumples READ cumples WRITE setCumples NOTIFY changed)
    Q_PROPERTY(bool hasCumples READ hasCumples NOTIFY changed)        // hay contactos con la fecha puesta
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY changed)
    Q_PROPERTY(QString undoText READ undoText NOTIFY changed)
public:
    explicit Agenda(QObject *parent = nullptr, const QString &dir = QString());
    QVariantList calendars();
    int rev() { ready(); return m_rev; }
    bool festivos();
    bool cumples();
    void setCumples(bool on);
    bool hasCumples() { ready(); return !m_births.isEmpty(); }
    void setFestivos(bool on);
    // Lo que se ve entre dos días («yyyy-MM-dd», ambos incluidos), en hora local y ordenado
    Q_INVOKABLE QVariantList range(const QString &from, const QString &to, bool all = false);
    Q_INVOKABLE QVariantList today(const QDateTime &now, int days = 1);   // lo que queda por delante
    Q_INVOKABLE QVariantList search(const QString &text, const QString &near = QString(), int max = 12);
    Q_INVOKABLE QVariantMap get(const QString &id, const QString &occ = QString());
    Q_INVOKABLE QString add(const QVariantMap &e);
    // scope: «este», «futuros» o «todos»; con eventos sin repetición da igual
    Q_INVOKABLE QString change(const QString &id, const QString &occ, const QVariantMap &c, const QString &scope = QString());
    Q_INVOKABLE void remove(const QString &id, const QString &occ = QString(), const QString &scope = QString());
    Q_INVOKABLE QString addCalendar(const QString &name, const QString &color, const QString &account = QString());
    Q_INVOKABLE void setCalendar(const QString &id, const QVariantMap &c);
    Q_INVOKABLE void removeCalendar(const QString &id);
    Q_INVOKABLE QVariantMap calendar(const QString &id);
    Q_INVOKABLE void undo();
    bool canUndo() const { return !m_undo.isEmpty(); }
    QString undoText() const { return m_undo.isEmpty() ? QString() : m_undo.last().first; }
    Q_INVOKABLE QString ruleText(const QString &rrule);               // «Cada semana, los lunes y miércoles»
    Q_INVOKABLE int importFile(const QString &path, const QString &cal);   // .ics; devuelve cuántos
    // Avisos: el panel los pide; llegan por «alarm»
    Q_INVOKABLE void watchAlarms();
    struct Alarm { QDateTime at; QString id, title, body; };
    QList<Alarm> alarms(const QDateTime &from, const QDateTime &to);
    static QList<int> readAlarms(const QVariant &v);
    static bool overlaps(const QString &fromA, int daysA, const QString &a, const QString &b);
    static const QStringList &fields();                               // los que viajan al servidor
    static QVariantList holidays(int year);                           // festivos nacionales de España, como eventos
    JsonStore *store() { ready(); return m_ev; }
    JsonStore *calStore() { ready(); return m_cal; }
    void reloadForTest() { ready(); m_ev->reload(); m_cal->reload(); after(true); }
signals:
    void changed();
    void alarm(const QString &id, const QString &title, const QString &body);
private:
    struct Ev { int row; QDateTime start; bool allDay; int days, dur; bool repeats; QString from, to; };
    QString m_dir;
    JsonStore *m_ev = nullptr, *m_cal = nullptr, *m_people = nullptr;
    struct Birth { QString id, name; int year, month, day; };
    QList<Birth> m_births;                                             // de Contactos (contactos.json)
    void births();
    void setFixed(const QString &id, const QString &name, const QString &color, bool on);
    QList<Ev> m_index;
    QHash<QString, int> m_calRow;
    int m_rev = 0;
    QList<QPair<QString, QVariantMap>> m_undo;                        // {texto, id → como estaba (vacío: no existía)}
    QTimer m_alarm;
    QDateTime m_seen;
    void ready();
    void rebuild();
    void after(bool wrote);
    QVariantMap occurrence(const QVariantMap &e, const QString &key, const QDateTime &start, const QVariantMap &over) const;
    void remember(const QString &text, const QVariantMap &before);
    void checkAlarms();
};

// Recordatorios: listas propias y de las cuentas, con fecha, hora, notas, prioridad, indicador y repetición.
//   recordatorios.json  [{id, title, done, list, notes, due, time, prio, flag, url, rrule, order, parent, doneAt, …}]
//   listas.json         [{id, name, color, icon, account, url, …}]
class Reminders : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)
    Q_PROPERTY(QVariantList lists READ lists NOTIFY changed)
    Q_PROPERTY(int pending READ pending NOTIFY changed)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY changed)
public:
    explicit Reminders(QObject *parent = nullptr, const QString &file = QString());
    QVariantList items() const { return m_items; }
    QVariantList lists() const;
    int pending() const;
    Q_INVOKABLE void add(const QString &title) { create({{"title", title}}); }
    Q_INVOKABLE QString create(const QVariantMap &r);
    Q_INVOKABLE QVariantMap get(const QString &id) const;
    Q_INVOKABLE void change(const QString &id, const QVariantMap &c);
    Q_INVOKABLE void toggle(const QString &id);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void clearDone(const QString &list = QString());
    Q_INVOKABLE void move(const QString &id, const QString &before);  // antes de otro; vacío: al final
    Q_INVOKABLE QString addList(const QString &name, const QString &color, const QString &icon, const QString &account = QString());
    Q_INVOKABLE void setList(const QString &id, const QVariantMap &c);
    Q_INVOKABLE void removeList(const QString &id);
    Q_INVOKABLE void undo();
    bool canUndo() const { return !m_undo.isEmpty(); }
    Q_INVOKABLE void watchAlarms();
    QList<Agenda::Alarm> alarms(const QDateTime &from, const QDateTime &to) const;
    static const QStringList &fields();
    QString file() const { return m_it->file(); }
    JsonStore *store() { return m_it; }
    JsonStore *listStore() { return m_li; }
    void reloadForTest() { m_it->reload(); m_li->reload(); after(true); }
signals:
    void changed();
    void alarm(const QString &id, const QString &title, const QString &body);
private:
    JsonStore *m_it, *m_li;
    QVariantList m_items;
    QList<QVariantMap> m_undo;
    QTimer m_alarm;
    QDateTime m_seen;
    void rebuild();
    void after(bool wrote);
    void checkAlarms();
};
