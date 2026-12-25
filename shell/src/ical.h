#pragma once
#include <QByteArray>
#include <QDateTime>
#include <QList>
#include <QMap>
#include <QString>
#include <QStringList>
#include <QTimeZone>
#include <QVariantMap>

// iCalendar (RFC 5545) sin bibliotecas: leer, escribir y calcular repeticiones. Lo que no se entiende se conserva tal cual,
// para que al cambiar la hora de un evento no se pierdan sus invitados ni sus archivos.
struct IcalProp {
    QString name;                                  // en mayúsculas
    QMap<QString, QString> params;                 // nombre en mayúsculas → valor sin comillas
    QString value;                                 // tal cual, con sus «\,» y «\n»
    QString group = {};                            // en las tarjetas de contacto, «item1» de «item1.EMAIL»
    QString text() const;                          // ya legible
};
struct IcalComp {
    QString name;
    QList<IcalProp> props;
    QList<IcalComp> comps;
    const IcalProp *prop(const QString &n) const;
    QString text(const QString &n) const;          // vacío si no está
    void set(const QString &n, const QString &value, const QMap<QString, QString> &params = {});   // vacío: la quita
    void setText(const QString &n, const QString &t);
    void drop(const QString &n);
    QList<const IcalComp *> all(const QString &n) const;
    QByteArray toBytes() const;
    static IcalComp parse(const QByteArray &data, bool *ok = nullptr);
    static QString escape(const QString &t);
};

// Fecha u hora de iCalendar: solo día, hora flotante, UTC u hora de una zona
struct IcalTime {
    QDateTime at;                                  // en su propia zona
    bool allDay = false;
    bool valid() const { return at.isValid(); }
    QDateTime local() const { return allDay ? QDateTime(at.date(), QTime(0, 0)) : at.toLocalTime(); }
    static IcalTime read(const IcalProp &p);
    static IcalTime parse(const QString &v, const QString &tzid, bool date);
    static QTimeZone zone(const QString &tzid);    // también los nombres de Windows que manda Outlook
    void write(IcalComp &c, const QString &name) const;
    QString key() const;                           // «20261224» o «20261224T173000Z»: identifica una repetición
};

struct Rrule {
    enum Freq { None, Daily, Weekly, Monthly, Yearly };
    Freq freq = None;
    int interval = 1, count = 0;                   // count 0: sin límite
    QDateTime until;                               // incluida; no válida: sin límite
    bool untilDate = false;
    QList<QPair<int, int>> byDay;                  // {orden, día 1…7}; orden 0: todos
    QList<int> byMonthDay, byMonth, bySetPos, byYearDay, byWeekNo;
    int wkst = 1;
    static Rrule parse(const QString &v);
    QString toString() const;
    // Fechas (en la zona de «start») que caen en [from, to]
    QList<QDateTime> expand(const QDateTime &start, const QDateTime &from, const QDateTime &to, bool allDay = false) const;
    bool endless() const { return !count && !until.isValid(); }
};

namespace Ical {
IcalComp calendar();                               // VCALENDAR vacío con su cabecera
IcalComp timezone(const QTimeZone &z, const QDate &near);   // VTIMEZONE con las reglas de ese año
void addTimezones(IcalComp &cal);                  // los VTIMEZONE que hagan falta
QTimeZone systemZone();
QString uid();
int durationSecs(const QString &v);                // «PT1H30M», «-P1D»
QString duration(int secs);
// Fichas del calendario y de recordatorios (ver agenda.h) ⇄ iCalendar
QVariantList events(const IcalComp &cal);          // una por UID, con sus excepciones dentro
QVariantList todos(const IcalComp &cal);
// Pone en «cal» los campos indicados («*»: todos) y deja lo demás como estaba
void applyEvent(IcalComp &cal, const QVariantMap &e, const QStringList &fields);
void applyTodo(IcalComp &cal, const QVariantMap &r, const QStringList &fields);
}
