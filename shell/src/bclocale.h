#pragma once
#include <QLocale>
#include <QTime>
// Formatos de número y fecha del idioma de la interfaz (español, o inglés si se elige en Ajustes ▸ Idioma y región)
inline bool bcEnglish() { return QLocale().language() == QLocale::English; }
// La hora como la quiere cada uno (Ajustes ▸ General ▸ Fecha y hora): «20:30», «8:30 p. m.» o «8:30 PM». AppSettings la pone al leerse y al cambiar
inline bool bcHours24 = false;
inline QString bcHour(const QTime &t, bool h24 = bcHours24) {
    const int h = t.hour(); const QString mm = QString::number(t.minute()).rightJustified(2, u'0');
    if (h24) return QString::number(h) + u':' + mm;
    return QString::number(h % 12 ? h % 12 : 12) + u':' + mm + (bcEnglish() ? (h < 12 ? QStringLiteral(" AM") : QStringLiteral(" PM")) : h < 12 ? QStringLiteral("\u202fa.\u202fm.") : QStringLiteral("\u202fp.\u202fm."));
}
inline QLocale bcLocale() { return bcEnglish() ? QLocale(QLocale::English, QLocale::UnitedStates) : QLocale(QLocale::Spanish, QLocale::Spain); }
