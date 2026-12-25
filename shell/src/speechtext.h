#pragma once
#include <QList>
#include <QString>
#include <QStringList>

struct SpeechWord { QString w; double start = 0, end = 0; };

// De palabras sueltas en minúsculas (lo que da el reconocedor) a texto escrito: mayúsculas, comas y puntos según las pausas,
// «¿…?», cifras, horas y signos dichos en voz alta («coma», «punto y aparte», «arroba»). Va por trozos: cada commit() devuelve
// solo lo que hay que escribir a continuación de lo anterior.
class SpeechText {
public:
    explicit SpeechText(const QString &lang = "es", bool punctuation = true) : m_lang(lang), m_auto(punctuation) {}
    QString commit(const QList<SpeechWord> &words);
    QString preview(const QString &partial) const;      // cómo quedaría lo que aún se está diciendo
    QString finish();                                   // lo que falta al acabar: «.» o «?»
    static QStringList commands(const QString &lang);   // para enseñarlas en Ajustes: «coma» → «,»
private:
    struct Item { enum Kind { Word, Mark, Line } kind = Word; QString text; double start = 0, end = 0; bool glueLeft = false, glueRight = false, stop = false; };
    QList<Item> items(const QList<SpeechWord> &words) const;
    QList<Item> numbers(const QList<SpeechWord> &words) const;
    QString write(const QList<Item> &l);
    QString m_lang; bool m_auto;
    bool m_any = false, m_cap = true, m_glue = true, m_question = false, m_lastIsWord = false, m_manual = false;
    int m_words = 0, m_stops = 0; double m_end = 0; QString m_last;
};
