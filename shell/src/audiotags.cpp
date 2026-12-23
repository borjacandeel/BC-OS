#include "audiotags.h"
#include <QFile>
#include <QStringDecoder>
#include <QtEndian>

static quint32 be32(const QByteArray &b, qsizetype p) { return p >= 0 && p + 4 <= b.size() ? qFromBigEndian<quint32>(b.constData() + p) : 0; }
static quint32 le32(const QByteArray &b, qsizetype p) { return p >= 0 && p + 4 <= b.size() ? qFromLittleEndian<quint32>(b.constData() + p) : 0; }
static quint32 be24(const QByteArray &b, qsizetype p) { return p >= 0 && p + 3 <= b.size() ? (quint32(quint8(b[p])) << 16) | (quint32(quint8(b[p + 1])) << 8) | quint8(b[p + 2]) : 0; }
static quint32 safe7(quint32 v) { return ((v >> 3) & 0x0FE00000) | ((v >> 2) & 0x001FC000) | ((v >> 1) & 0x3F80) | (v & 0x7F); }   // ID3: 7 bits por byte

static QString id3Text(const QByteArray &d) {
    if (d.size() < 2) return {};
    const QByteArray b = d.mid(1);
    QString s;
    switch (d[0]) {
    case 1: s = QStringDecoder(QStringDecoder::Utf16)(b); break;       // con marca de orden
    case 2: s = QStringDecoder(QStringDecoder::Utf16BE)(b); break;
    case 3: s = QString::fromUtf8(b); break;
    default: s = QString::fromLatin1(b);
    }
    const qsizetype nul = s.indexOf(QChar(0));      // v2.4 separa varios valores con un nulo: el primero
    return (nul >= 0 ? s.left(nul) : s).trimmed();
}

// Carátula y letra: solo se recogen si se piden
struct Extra { QByteArray cover; QString lyrics; bool front = false; };

static void takeCover(Extra *x, const QByteArray &d, int type) {
    if (!x || d.isEmpty() || x->front || (type != 3 && !x->cover.isEmpty())) return;   // 3: la portada; otras, solo a falta de ella
    x->cover = d; x->front = type == 3;
}
// Fin de un texto ID3 terminado en nulo (doble en UTF-16)
static qsizetype id3End(const QByteArray &b, qsizetype p, int enc) {
    if (enc == 0 || enc == 3) { const qsizetype e = b.indexOf('\0', p); return e < 0 ? b.size() : e + 1; }
    for (; p + 1 < b.size(); p += 2) if (!b[p] && !b[p + 1]) return p + 2;
    return b.size();
}
static void id3Extra(const QByteArray &id, const QByteArray &d, int ver, Extra *x) {
    if (d.size() < 6) return;
    const int enc = d[0];
    if (id == "APIC" || id == "PIC") {
        const qsizetype m = ver == 2 ? 4 : id3End(d, 1, 0);
        if (m >= d.size()) return;
        takeCover(x, d.mid(id3End(d, m + 1, enc)), quint8(d[m]));
    } else if ((id == "USLT" || id == "ULT") && x->lyrics.isEmpty()) x->lyrics = id3Text(d.left(1) + d.mid(id3End(d, 4, enc)));
}
// Bloque de imagen de FLAC (el mismo que OGG y Opus llevan en base64)
static void flacPicture(const QByteArray &b, Extra *x) {
    const quint32 mime = be32(b, 4);
    if (mime > quint32(b.size())) return;
    const quint32 desc = be32(b, 8 + mime);
    if (desc > quint32(b.size())) return;
    const qsizetype p = 12 + qsizetype(mime) + desc + 16;
    const quint32 n = be32(b, p);
    if (n && p + 4 + qsizetype(n) <= b.size()) takeCover(x, b.mid(p + 4, n), be32(b, 0));
}

static void readId3(QFile &f, AudioTags &t, Extra *x) {
    const QByteArray h = f.read(10);
    const int ver = h.size() == 10 ? h[3] : 0;
    if (ver < 2 || ver > 4) return;
    const bool unsync = h[5] & 0x80;
    QByteArray b = f.read(qMin<quint32>(safe7(be32(h, 6)), x ? 24 << 20 : 4 << 20));    // la carátula puede ocupar varios MB
    if (unsync && ver < 4) b.replace(QByteArray("\xFF\x00", 2), QByteArray("\xFF", 1));
    qsizetype p = 0;
    if (ver > 2 && (h[5] & 0x40)) p = ver == 4 ? safe7(be32(b, 0)) : be32(b, 0) + 4;    // cabecera ampliada
    const int idLen = ver == 2 ? 3 : 4, head = ver == 2 ? 6 : 10;
    while (p >= 0 && p + head <= b.size() && b[p] != 0) {
        const QByteArray id = b.mid(p, idLen);
        const quint32 n = ver == 2 ? be24(b, p + 3) : ver == 4 ? safe7(be32(b, p + 4)) : be32(b, p + 4);
        const int flags = ver == 4 ? quint8(b[p + 9]) : 0;
        p += head;
        if (n == 0) continue;
        if (n > quint32(b.size() - p)) return;
        if (x) {
            QByteArray d = b.mid(p, n);
            if (flags & 1) d.remove(0, 4);                                          // v2.4: tamaño real delante
            if (flags & 2) d.replace(QByteArray("\xFF\x00", 2), QByteArray("\xFF", 1));
            id3Extra(id, d, ver, x);
            p += n; continue;
        }
        if (id == "TIT2" || id == "TT2") t.title = id3Text(b.mid(p, n));
        else if (id == "TPE1" || id == "TP1") t.artist = id3Text(b.mid(p, n));
        else if (id == "TALB" || id == "TAL") t.album = id3Text(b.mid(p, n));
        else if (id == "TRCK" || id == "TRK") t.track = id3Text(b.mid(p, n)).section('/', 0, 0).toInt();
        if (t.track && !t.title.isEmpty() && !t.artist.isEmpty() && !t.album.isEmpty()) return;
        p += n;
    }
}

static void readVorbis(const QByteArray &b, qsizetype p, AudioTags &t, Extra *x) {
    const quint32 vendor = le32(b, p);
    if (vendor > quint32(b.size())) return;
    p += 4 + vendor;
    const quint32 count = le32(b, p);
    p += 4;
    for (quint32 i = 0; i < count && p + 4 <= b.size(); ++i) {
        const quint32 n = le32(b, p);
        p += 4;
        if (n > quint32(b.size() - p)) return;
        const QByteArray c = b.mid(p, n);
        p += n;
        const qsizetype eq = c.indexOf('=');
        if (eq <= 0) continue;
        const QByteArray k = c.left(eq).toUpper();
        if (x) {
            if (k == "METADATA_BLOCK_PICTURE") flacPicture(QByteArray::fromBase64(c.mid(eq + 1)), x);
            else if ((k == "LYRICS" || k == "UNSYNCEDLYRICS") && x->lyrics.isEmpty()) x->lyrics = QString::fromUtf8(c.mid(eq + 1)).trimmed();
            continue;
        }
        const QString v = QString::fromUtf8(c.mid(eq + 1)).trimmed();
        if (k == "TITLE" && t.title.isEmpty()) t.title = v;
        else if (k == "ARTIST" && t.artist.isEmpty()) t.artist = v;
        else if (k == "ALBUM" && t.album.isEmpty()) t.album = v;
        else if (k == "TRACKNUMBER") t.track = v.section('/', 0, 0).toInt();
    }
}

static void readFlac(QFile &f, AudioTags &t, Extra *x) {
    f.seek(4);
    for (int i = 0; i < 64; ++i) {
        const QByteArray h = f.read(4);
        if (h.size() < 4) return;
        const quint32 n = be24(h, 1);
        if ((h[0] & 0x7F) == 4) { readVorbis(f.read(n), 0, t, x); if (!x) return; }
        else if (x && (h[0] & 0x7F) == 6) flacPicture(f.read(n), x);
        else if (!f.seek(f.pos() + n)) return;
        if (h[0] & 0x80) return;
    }
}

static void readOgg(QFile &f, AudioTags &t, Extra *x) {
    // Se quitan las cabeceras de página: los comentarios empiezan en la segunda y pueden seguir en otras
    QByteArray b;
    for (int page = 0; page < (x ? 512 : 64) && b.size() < (x ? 24 << 20 : 1 << 20); ++page) {
        const QByteArray h = f.read(27);
        if (h.size() < 27 || !h.startsWith("OggS")) break;
        const QByteArray seg = f.read(quint8(h[26]));
        int n = 0;
        for (char c : seg) n += quint8(c);
        b += f.read(n);
    }
    qsizetype p = b.indexOf("OpusTags");
    if (p >= 0) { readVorbis(b, p + 8, t, x); return; }
    p = b.indexOf(QByteArray("\x03vorbis", 7));
    if (p >= 0) readVorbis(b, p + 7, t, x);
}

// Busca un átomo hijo entre [from, to); devuelve su contenido en from/to
static bool mp4Child(QFile &f, const QByteArray &name, qint64 &from, qint64 &to) {
    for (qint64 p = from; p + 8 <= to;) {
        if (!f.seek(p)) return false;
        const QByteArray h = f.read(16);
        if (h.size() < 8) return false;
        qint64 n = be32(h, 0), head = 8;
        if (n == 1 && h.size() == 16) { n = qFromBigEndian<qint64>(h.constData() + 8); head = 16; }
        else if (n == 0) n = to - p;
        if (n < head || n > to - p) return false;
        if (h.mid(4, 4) == name) { from = p + head; to = p + n; return true; }
        p += n;
    }
    return false;
}

static void readMp4(QFile &f, AudioTags &t, Extra *x) {
    qint64 from = 0, to = f.size();
    if (!mp4Child(f, "moov", from, to) || !mp4Child(f, "udta", from, to) || !mp4Child(f, "meta", from, to)) return;
    from += 4;      // versión y marcas
    if (!mp4Child(f, "ilst", from, to)) return;
    const auto raw = [&](const char *name, qint64 max) {
        qint64 a = from, z = to;
        if (!mp4Child(f, QByteArray(name, 4), a, z) || !mp4Child(f, "data", a, z) || z - a < 8 || z - a > max) return QByteArray();
        f.seek(a + 8);
        return f.read(z - a - 8);
    };
    const auto value = [&](const char *name) { return QString::fromUtf8(raw(name, 1 << 20)).trimmed(); };
    if (x) { takeCover(x, raw("covr", 24 << 20), 3); x->lyrics = value("\xA9" "lyr"); return; }
    t.title = value("\xA9nam"); t.artist = value("\xA9" "ART"); t.album = value("\xA9" "alb");
    const QByteArray n = raw("trkn", 64);
    if (n.size() >= 4) t.track = (quint8(n[2]) << 8) | quint8(n[3]);
}

static AudioTags readFile(const QString &path, Extra *x) {
    AudioTags t;
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return t;
    const QByteArray m = f.peek(12);
    if (m.startsWith("ID3")) readId3(f, t, x);
    else if (m.startsWith("fLaC")) readFlac(f, t, x);
    else if (m.startsWith("OggS")) readOgg(f, t, x);
    else if (m.mid(4, 4) == "ftyp") readMp4(f, t, x);
    return t;
}
AudioTags AudioTags::read(const QString &path) { return readFile(path, nullptr); }
QByteArray AudioTags::cover(const QString &path) { Extra x; readFile(path, &x); return x.cover; }
QString AudioTags::lyrics(const QString &path) { Extra x; readFile(path, &x); return x.lyrics; }
