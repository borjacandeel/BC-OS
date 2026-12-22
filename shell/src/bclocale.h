#pragma once
#include <QLocale>
// Formatos de número y fecha del idioma de la interfaz (español, o inglés si se elige en Ajustes ▸ Idioma y región)
inline bool bcEnglish() { return QLocale().language() == QLocale::English; }
inline QLocale bcLocale() { return bcEnglish() ? QLocale(QLocale::English, QLocale::UnitedStates) : QLocale(QLocale::Spanish, QLocale::Spain); }
