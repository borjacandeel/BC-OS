#include "speechtext.h"
#include <QHash>
#include <QSet>

namespace {
struct Cmd { const char *say, *text; int kind; };      // kind: 0 signo pegado a lo anterior · 1 abre (pegado a lo siguiente) · 2 pegado por los dos lados · 3 suelto · 4 fin de frase · 5 línea
const Cmd kEs[] = {
    {"punto y coma", ";", 0}, {"punto y aparte", ".\n", 5}, {"punto y seguido", ".", 4}, {"puntos suspensivos", "…", 0}, {"dos puntos", ":", 0},
    {"signo de interrogación", "?", 4}, {"abrir interrogación", "¿", 1}, {"abre interrogación", "¿", 1}, {"cerrar interrogación", "?", 4}, {"cierra interrogación", "?", 4},
    {"signo de exclamación", "!", 4}, {"signo de admiración", "!", 4}, {"abrir exclamación", "¡", 1}, {"abre exclamación", "¡", 1}, {"cerrar exclamación", "!", 4}, {"cierra exclamación", "!", 4},
    {"abrir admiración", "¡", 1}, {"cerrar admiración", "!", 4}, {"abrir paréntesis", "(", 1}, {"abre paréntesis", "(", 1}, {"cerrar paréntesis", ")", 0}, {"cierra paréntesis", ")", 0},
    {"abrir comillas", "«", 1}, {"abre comillas", "«", 1}, {"cerrar comillas", "»", 0}, {"cierra comillas", "»", 0}, {"nueva línea", "\n", 5}, {"nuevo párrafo", "\n\n", 5}, {"punto aparte", ".\n", 5},
    {"guion bajo", "_", 2}, {"guión bajo", "_", 2}, {"guion", "-", 2}, {"guión", "-", 2}, {"barra", "/", 2}, {"arroba", "@", 2}, {"almohadilla", "#", 1}, {"asterisco", "*", 3},
    {"símbolo de euro", "€", 3}, {"símbolo del euro", "€", 3}, {"símbolo de dólar", "$", 3}, {"signo igual", "=", 3}, {"signo más", "+", 3},
    {"emoji corazón", "❤️", 3}, {"emoji de corazón", "❤️", 3}, {"emoji sonriente", "🙂", 3}, {"emoji triste", "🙁", 3}, {"emoji de risa", "😂", 3},
    {"punto", ".", 4}, {"coma", ",", 0}};
const Cmd kEn[] = {
    {"semicolon", ";", 0}, {"semi colon", ";", 0}, {"ellipsis", "…", 0}, {"colon", ":", 0}, {"question mark", "?", 4}, {"exclamation mark", "!", 4}, {"exclamation point", "!", 4},
    {"open parenthesis", "(", 1}, {"close parenthesis", ")", 0}, {"open quote", "“", 1}, {"close quote", "”", 0}, {"new line", "\n", 5}, {"new paragraph", "\n\n", 5}, {"underscore", "_", 2},
    {"hyphen", "-", 2}, {"slash", "/", 2}, {"at sign", "@", 2}, {"hashtag", "#", 1}, {"asterisk", "*", 3}, {"full stop", ".", 4}, {"period", ".", 4}, {"comma", ",", 0}};
const Cmd kCa[] = {{"punt i coma", ";", 0}, {"punt i a part", ".\n", 5}, {"dos punts", ":", 0}, {"signe d'interrogació", "?", 4}, {"signe d'exclamació", "!", 4}, {"nova línia", "\n", 5}, {"nou paràgraf", "\n\n", 5},
    {"obre parèntesi", "(", 1}, {"tanca parèntesi", ")", 0}, {"arrova", "@", 2}, {"punt", ".", 4}, {"coma", ",", 0}};
const Cmd kFr[] = {{"point virgule", ";", 3}, {"points de suspension", "…", 0}, {"point d'interrogation", "?", 4}, {"point d'exclamation", "!", 4}, {"deux points", ":", 3}, {"à la ligne", "\n", 5}, {"nouvelle ligne", "\n", 5},
    {"nouveau paragraphe", "\n\n", 5}, {"ouvrir la parenthèse", "(", 1}, {"fermer la parenthèse", ")", 0}, {"arobase", "@", 2}, {"point", ".", 4}, {"virgule", ",", 0}};
const Cmd kIt[] = {{"punto e virgola", ";", 0}, {"punto e a capo", ".\n", 5}, {"puntini di sospensione", "…", 0}, {"punto interrogativo", "?", 4}, {"punto esclamativo", "!", 4}, {"due punti", ":", 0}, {"a capo", "\n", 5},
    {"nuovo paragrafo", "\n\n", 5}, {"apri parentesi", "(", 1}, {"chiudi parentesi", ")", 0}, {"chiocciola", "@", 2}, {"punto", ".", 4}, {"virgola", ",", 0}};
const Cmd kPt[] = {{"ponto e vírgula", ";", 0}, {"ponto de interrogação", "?", 4}, {"ponto de exclamação", "!", 4}, {"dois pontos", ":", 0}, {"nova linha", "\n", 5}, {"novo parágrafo", "\n\n", 5},
    {"abrir parênteses", "(", 1}, {"fechar parênteses", ")", 0}, {"arroba", "@", 2}, {"ponto final", ".", 4}, {"ponto", ".", 4}, {"vírgula", ",", 0}};
const Cmd kDe[] = {{"semikolon", ";", 0}, {"fragezeichen", "?", 4}, {"ausrufezeichen", "!", 4}, {"doppelpunkt", ":", 0}, {"neue zeile", "\n", 5}, {"neuer absatz", "\n\n", 5}, {"klammer auf", "(", 1}, {"klammer zu", ")", 0},
    {"bindestrich", "-", 2}, {"punkt", ".", 4}, {"komma", ",", 0}};
template <size_t N> QList<Cmd> list(const Cmd (&a)[N]) { return QList<Cmd>(a, a + N); }
QList<Cmd> cmds(const QString &l) {
    if (l == "en") return list(kEn); if (l == "ca") return list(kCa); if (l == "fr") return list(kFr); if (l == "it") return list(kIt); if (l == "pt") return list(kPt); if (l == "de") return list(kDe); return list(kEs);
}
const QHash<QString, int> &units() {
    static const QHash<QString, int> h{{"cero", 0}, {"uno", 1}, {"un", 1}, {"una", 1}, {"dos", 2}, {"tres", 3}, {"cuatro", 4}, {"cinco", 5}, {"seis", 6}, {"siete", 7}, {"ocho", 8}, {"nueve", 9}, {"diez", 10}, {"once", 11},
        {"doce", 12}, {"trece", 13}, {"catorce", 14}, {"quince", 15}, {"dieciséis", 16}, {"dieciseis", 16}, {"diecisiete", 17}, {"dieciocho", 18}, {"diecinueve", 19}, {"veinte", 20}, {"veintiuno", 21}, {"veintiún", 21}, {"veintiuna", 21},
        {"veintidós", 22}, {"veintidos", 22}, {"veintitrés", 23}, {"veintitres", 23}, {"veinticuatro", 24}, {"veinticinco", 25}, {"veintiséis", 26}, {"veintiseis", 26}, {"veintisiete", 27}, {"veintiocho", 28}, {"veintinueve", 29}};
    return h;
}
const QHash<QString, int> &tens() { static const QHash<QString, int> h{{"treinta", 30}, {"cuarenta", 40}, {"cincuenta", 50}, {"sesenta", 60}, {"setenta", 70}, {"ochenta", 80}, {"noventa", 90}}; return h; }
const QHash<QString, int> &hundreds() {
    static const QHash<QString, int> h{{"cien", 100}, {"ciento", 100}, {"doscientos", 200}, {"doscientas", 200}, {"trescientos", 300}, {"trescientas", 300}, {"cuatrocientos", 400}, {"cuatrocientas", 400}, {"quinientos", 500}, {"quinientas", 500},
        {"seiscientos", 600}, {"seiscientas", 600}, {"setecientos", 700}, {"setecientas", 700}, {"ochocientos", 800}, {"ochocientas", 800}, {"novecientos", 900}, {"novecientas", 900}};
    return h;
}
const QStringList kMonths{"enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "setiembre", "octubre", "noviembre", "diciembre"};
struct Num { qint64 v = 0; int n = 0; bool digit = false, article = false; };       // n: palabras que ocupa
Num number(const QList<SpeechWord> &l, int i) {
    qint64 total = 0, cur = 0; int k = i, step = 0; bool thousand = false; Num r;     // step: 0 nada, 1 centenas, 2 decenas, 3 unidades
    const auto at = [&](int j) { return j < l.size() ? l[j].w : QString(); };
    while (k < l.size()) {
        const QString w = at(k);
        if (hundreds().contains(w) && step == 0) { cur += hundreds()[w]; step = w == "cien" ? 3 : 1; k++; continue; }
        if (tens().contains(w) && step < 2) { cur += tens()[w]; k++; step = 3; if (at(k) == "y") { const int u = units().value(at(k + 1), -1); if (u >= 1 && u <= 9) { cur += u; k += 2; } } continue; }
        if (units().contains(w) && step < 2 && !(units()[w] == 0 && k > i)) { cur += units()[w]; k++; step = 3; if (units()[w] == 0) break; continue; }
        if (w == "mil" && !thousand && (k == i || step)) { cur = qMax<qint64>(1, cur) * 1000; total += cur; cur = 0; thousand = true; step = 0; k++; continue; }
        if ((w == "millón" || w == "millones") && k > i && step && total < 1000000) { total = (total + cur) * 1000000; cur = 0; thousand = false; step = 0; k++; continue; }
        break;
    }
    r.n = k - i; r.v = total + cur; const QString f = at(i); r.digit = r.n == 1 && r.v < 10; r.article = r.n == 1 && (f == "un" || f == "una" || f == "uno"); return r;
}
QString grouped(qint64 v) { QString s = QString::number(v); if (v >= 10000) for (int i = s.size() - 3; i > 0; i -= 3) s.insert(i, '.'); return s; }
// Tras estas palabras no se acaba una frase: la pausa es para pensar
const QSet<QString> &openEnded(const QString &lang) {
    static const QSet<QString> es{"el", "la", "los", "las", "lo", "un", "una", "unos", "unas", "de", "del", "a", "al", "en", "con", "por", "para", "sin", "sobre", "entre", "hasta", "desde", "y", "e", "o", "u", "ni", "que", "si", "pero", "porque", "como", "cuando",
        "mi", "tu", "su", "mis", "tus", "sus", "me", "te", "se", "le", "les", "nos", "os", "es", "son", "muy", "más", "este", "esta", "ese", "esa", "cada", "qué", "cuál", "dónde", "no", "ha", "he", "hay", "va", "voy"};
    static const QSet<QString> en{"the", "a", "an", "of", "to", "in", "on", "at", "with", "for", "from", "by", "and", "or", "but", "that", "if", "because", "my", "your", "his", "her", "our", "their", "is", "are", "was", "very", "this", "it", "i", "we", "you", "not", "as"};
    static const QSet<QString> none; return lang == "es" ? es : lang == "en" ? en : none;
}
// Y si la pausa va antes de estas, la frase sigue
const QSet<QString> &goesOn(const QString &lang) {
    static const QSet<QString> es{"y", "e", "o", "u", "ni", "que", "de", "del", "a", "al", "en", "con", "por", "para", "sin", "sobre", "hasta", "desde"};
    static const QSet<QString> en{"and", "or", "of", "to", "in", "on", "at", "with", "for", "from", "that", "by"};
    static const QSet<QString> none; return lang == "es" ? es : lang == "en" ? en : none;
}
bool asks(const QString &lang, const QString &w, const QString &next) {
    if (lang == "es") {
        static const QSet<QString> one{"cómo", "cuándo", "dónde", "adónde", "quién", "quiénes", "cuál", "cuáles", "cuánto", "cuánta", "cuántos", "cuántas"};
        static const QSet<QString> after{"hora", "tal", "día", "es", "son", "haces", "hace", "hacemos", "vas", "quieres", "quieren", "te", "le", "os", "se", "significa", "pasa", "ha", "hay", "tienes", "tienen", "piensas", "opinas", "prefieres", "necesitas", "tiempo", "vamos", "puedo", "podemos", "tengo", "número", "color"};
        return one.contains(w) || (w == "qué" && after.contains(next)) || (w == "por" && next == "qué") || (w == "a" && next == "qué") || (w == "de" && next == "quién");
    }
    if (lang == "en") { static const QSet<QString> one{"what", "when", "where", "who", "why", "how", "which", "can", "could", "would", "will", "do", "does", "did", "is", "are"}; return one.contains(w); }
    return false;
}
QString capital(const QString &s) { if (s.isEmpty()) return s; QString r = s; r[0] = r[0].toUpper(); return r; }
}

QStringList SpeechText::commands(const QString &lang) { QStringList l; for (const Cmd &c : cmds(lang)) l << QString::fromUtf8(c.say) << QString::fromUtf8(c.text); return l; }

QList<SpeechText::Item> SpeechText::numbers(const QList<SpeechWord> &w) const {
    QList<Item> out; const auto at = [&](int j) { return j >= 0 && j < w.size() ? w[j].w : QString(); };
    const auto word = [&](int j) { Item it; it.text = w[j].w; it.start = w[j].start; it.end = w[j].end; return it; };
    for (int i = 0; i < w.size();) {
        if (m_lang != "es") { out << word(i++); continue; }
        const Num a = number(w, i); if (!a.n) { out << word(i++); continue; }
        Item it = word(i); int k = i + a.n;
        const auto done = [&](const QString &text) { it.text = text; it.end = w[k - 1].end; out << it; i = k; };
        // Horas: «a las ocho», «las cinco y media», «a las diez y veinte», «las siete menos cuarto»
        const bool the = at(i - 1) == "las" || at(i - 1) == "la"; static const QSet<QString> when{"a", "sobre", "desde", "hasta", "hacia", "son", "es", "de"};
        if (the && a.v >= 1 && a.v <= 24 && a.n <= 1) {
            const bool sure = when.contains(at(i - 2)); int mins = -1, n = 0;
            if (at(k) == "y" && at(k + 1) == "media") { mins = 30; n = 2; } else if (at(k) == "y" && at(k + 1) == "cuarto") { mins = 15; n = 2; } else if (at(k) == "menos" && at(k + 1) == "cuarto") { mins = -15; n = 2; }
            else if (sure && at(k) == "y") { const Num m = number(w, k + 1); if (m.n && m.v > 0 && m.v < 60) { mins = int(m.v); n = 1 + m.n; } }
            else if (sure && at(k) == "menos") { const Num m = number(w, k + 1); if (m.n && m.v > 0 && m.v < 30) { mins = -int(m.v); n = 1 + m.n; } }
            else if (sure) { const Num m = number(w, k); if (m.n && m.v >= 10 && m.v < 60) { mins = int(m.v); n = m.n; } }
            if (n || (sure && !(a.article && at(i - 1) == "las"))) { int h = int(a.v); if (n && mins < 0) { mins += 60; h = h == 1 ? 12 : h - 1; } k += n; done(n ? QString("%1:%2").arg(h).arg(mins, 2, 10, QChar('0')) : QString::number(h)); continue; }
        }
        // Teléfonos y códigos: varios números seguidos
        int j = k, groups = 1, digits = QString::number(a.v).size(); bool single = a.digit; QStringList parts{QString::number(a.v)};
        while (true) { const Num b = number(w, j); if (!b.n || w[j].start - w[j - 1].end > 0.9) break; groups++; j += b.n; single = single && b.digit; parts << QString::number(b.v); digits += parts.last().size(); }
        if ((single && groups >= 5) || (!single && groups >= 3 && digits >= 6)) { k = j; done(parts.join(single ? "" : " ")); continue; }
        // Decimales, tanto por ciento, euros y fechas
        QString text = grouped(a.v); bool force = !a.digit;
        if (a.v >= 1000000 && a.v % 1000000 == 0) text = a.v == 1000000 ? QStringLiteral("un millón") : grouped(a.v / 1000000) + " millones";
        if (at(k) == "coma") { const Num d = number(w, k + 1); if (d.n && d.v < 1000) { text += "," + QString::number(d.v); k += 1 + d.n; force = true; } }
        if (at(k) == "por" && at(k + 1) == "ciento") { text += QChar(0x00a0) + QStringLiteral("%"); k += 2; done(text); continue; }
        if (at(k) == "euros" || (at(k) == "euro" && a.v == 1)) { text += QChar(0x00a0) + QStringLiteral("€"); k++; done(text); continue; }
        if (a.v >= 1 && a.v <= 31 && at(k) == "de" && kMonths.contains(at(k + 1))) force = true;
        if (!force) { out << word(i++); continue; }
        done(text);
    }
    return out;
}

QList<SpeechText::Item> SpeechText::items(const QList<SpeechWord> &words) const {
    static QHash<QString, QList<Cmd>> cache; if (!cache.contains(m_lang)) cache[m_lang] = cmds(m_lang);
    const QList<Cmd> &all = cache[m_lang]; const QList<Item> src = numbers(words); QList<Item> out;
    static const QSet<QString> notStop{"el", "un", "al", "del", "este", "ese", "aquel", "cada", "su", "mi", "tu", "en", "primer", "segundo", "tercer", "último", "a", "buen", "mejor", "ningún", "algún", "otro", "qué", "the", "a", "un", "le", "il", "o", "der"};
    static const QSet<QString> notComma{"que", "en", "no", "un", "el", "del", "se", "le", "lo", "una", "la"}; static const QSet<QString> tld{"com", "es", "net", "org", "eu", "cat", "info", "io", "dev"};
    for (int i = 0; i < src.size();) {
        const Cmd *hit = nullptr; int used = 0;
        for (const Cmd &c : all) {
            const QStringList say = QString::fromUtf8(c.say).split(' '); if (i + say.size() > src.size()) continue; bool same = true;
            for (int k = 0; same && k < say.size(); k++) same = src[i + k].text == say[k];
            if (same) { hit = &c; used = say.size(); break; }
        }
        const QString before = i ? src[i - 1].text : m_lastIsWord ? m_last : QString(), next = i + used < src.size() ? src[i + used].text : QString();
        if (hit && used == 1) {
            const QString t = QString::fromUtf8(hit->text);
            if (t == "." && !before.isEmpty() && tld.contains(next)) { Item it; it.kind = Item::Mark; it.text = "."; it.glueLeft = it.glueRight = true; it.start = src[i].start; it.end = src[i].end; out << it; i++; continue; }
            if ((t == "." && (notStop.contains(before) || next == "de")) || (t == "," && notComma.contains(before)) || (hit->kind == 2 && t != "@" && t != "_" && (notStop.contains(before) || before == "la" || before == "una" || next == "de"))) hit = nullptr;
        }
        if (!hit) { out << src[i++]; continue; }
        Item it; it.text = QString::fromUtf8(hit->text); it.start = src[i].start; it.end = src[i + used - 1].end; it.kind = hit->kind == 5 ? Item::Line : hit->kind == 3 ? Item::Word : Item::Mark;
        it.glueLeft = hit->kind != 1 && hit->kind != 3; it.glueRight = hit->kind == 1 || hit->kind == 2; it.stop = hit->kind == 4; out << it; i += used;
    }
    return out;
}

QString SpeechText::write(const QList<Item> &l) {
    QString out;
    for (int i = 0; i < l.size(); i++) {
        const Item &it = l[i]; const QString next = i + 1 < l.size() ? l[i + 1].text : QString();
        if (it.kind == Item::Line) {
            QString t = it.text; if (m_question && t.startsWith('.')) t[0] = '?'; else if (m_question) t.prepend('?');
            if (!m_lastIsWord && t.startsWith('.')) t.remove(0, 1);
            out += t; m_question = m_lastIsWord = false; m_cap = m_glue = m_any = m_manual = true; m_end = it.end; continue;
        }
        if (it.kind == Item::Mark) {
            QString t = it.text; if (it.stop && m_question && t == ".") t = "?"; if (it.stop) m_question = false;
            if (t == "¿" || t == "¡") { out += (m_glue ? "" : " ") + t; if (!m_any) m_cap = true; }
            else out += (it.glueLeft || m_glue ? "" : " ") + t;
            m_any = true; m_glue = it.glueRight; if (it.stop) m_cap = m_manual = true; m_lastIsWord = false; m_end = it.end; continue;
        }
        const double gap = m_lastIsWord ? it.start - m_end : 0;
        if (m_auto && m_lastIsWord && gap >= 0.3 && !openEnded(m_lang).contains(m_last) && !goesOn(m_lang).contains(it.text)) {
            if (gap >= 0.75) { out += m_question ? "?" : "."; m_question = false; m_cap = true; m_stops++; } else out += ",";
        }
        if (!m_glue) out += " ";
        if (m_auto && m_cap && asks(m_lang, it.text, next)) { if (m_lang == "es") out += "¿"; m_question = true; }
        const bool en1 = m_lang == "en" && (it.text == "i" || it.text.startsWith("i'"));
        out += m_cap || en1 ? capital(it.text) : it.text;
        m_any = m_lastIsWord = true; m_cap = m_glue = false; m_last = it.text; m_end = it.end; m_words++;
    }
    return out;
}
// Nombres propios que el reconocedor no tiene en su diccionario y oye como otras palabras
static QList<SpeechWord> names(const QList<SpeechWord> &in) {
    static const QList<QStringList> heard{{"vece", "o", "ese"}, {"bece", "o", "ese"}, {"be", "ce", "o", "ese"}, {"ve", "ce", "o", "ese"}, {"uve", "ce", "o", "ese"}, {"b", "c", "o", "s"}};
    QList<SpeechWord> out;
    for (int i = 0; i < in.size();) {
        int n = 0; for (const QStringList &h : heard) { bool same = i + h.size() <= in.size(); for (int k = 0; same && k < h.size(); k++) same = in[i + k].w == h[k]; if (same) { n = h.size(); break; } }
        if (n) out << SpeechWord{QStringLiteral("BC OS"), in[i].start, in[i + n - 1].end}; else out << in[i]; i += qMax(1, n);
    }
    return out;
}
QString SpeechText::commit(const QList<SpeechWord> &words) { return write(items(names(words))); }
QString SpeechText::preview(const QString &partial) const {
    QList<SpeechWord> l; double t = m_end; for (const QString &w : partial.split(' ', Qt::SkipEmptyParts)) l << SpeechWord{w, t, t};
    SpeechText copy = *this; return copy.commit(l).trimmed();
}
QString SpeechText::finish() {
    if (!m_auto || !m_lastIsWord) return {};
    const bool q = m_question; m_question = false; m_lastIsWord = false; m_cap = true;
    return q ? QStringLiteral("?") : !m_manual && (m_stops > 0 || m_words >= 9) ? QStringLiteral(".") : QString();        // una búsqueda corta no lleva punto, y quien dicta los signos pone también el último
}
