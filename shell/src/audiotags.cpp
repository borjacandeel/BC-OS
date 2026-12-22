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

static void readId3(QFile &f, AudioTags &t) {
    const QByteArray h = f.read(10);
    const int ver = h.size() == 10 ? h[3] : 0;
    if (ver < 2 || ver > 4) return;
    const bool unsync = h[5] & 0x80;
    QByteArray b = f.read(qMin<quint32>(safe7(be32(h, 6)), 4 << 20));    // la carátula puede ocupar varios MB
    if (unsync && ver < 4) b.replace(QByteArray("\xFF\x00", 2), QByteArray("\xFF", 1));
    qsizetype p = 0;
    if (ver > 2 && (h[5] & 0x40)) p = ver == 4 ? safe7(be32(b, 0)) : be32(b, 0) + 4;    // cabecera ampliada
    const int idLen = ver == 2 ? 3 : 4, head = ver == 2 ? 6 : 10;
    while (p >= 0 && p + head <= b.size() && b[p] != 0) {
        const QByteArray id = b.mid(p, idLen);
        const quint32 n = ver == 2 ? be24(b, p + 3) : ver == 4 ? safe7(be32(b, p + 4)) : be32(b, p + 4);
        p += head;
        if (n == 0) continue;
        if (n > quint32(b.size() - p)) return;
        if (id == "TIT2" || id == "TT2") t.title = id3Text(b.mid(p, n));
        else if (id == "TPE1" || id == "TP1") t.artist = id3Text(b.mid(p, n));
        else if (id == "TALB" || id == "TAL") t.album = id3Text(b.mid(p, n));
        if (!t.title.isEmpty() && !t.artist.isEmpty() && !t.album.isEmpty()) return;
        p += n;
    }
}

static void readVorbis(const QByteArray &b, qsizetype p, AudioTags &t) {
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
        const QString v = QString::fromUtf8(c.mid(eq + 1)).trimmed();
        if (k == "TITLE" && t.title.isEmpty()) t.title = v;
        else if (k == "ARTIST" && t.artist.isEmpty()) t.artist = v;
        else if (k == "ALBUM" && t.album.isEmpty()) t.album = v;
    }
}

static void readFlac(QFile &f, AudioTags &t) {
    f.seek(4);
    for (int i = 0; i < 64; ++i) {
        const QByteArray h = f.read(4);
        if (h.size() < 4) return;
        const quint32 n = be24(h, 1);
        if ((h[0] & 0x7F) == 4) { readVorbis(f.read(n), 0, t); return; }
        if ((h[0] & 0x80) || !f.seek(f.pos() + n)) return;
    }
}

static void readOgg(QFile &f, AudioTags &t) {
    // Se quitan las cabeceras de página: los comentarios empiezan en la segunda y pueden seguir en otras
    QByteArray b;
    for (int page = 0; page < 64 && b.size() < (1 << 20); ++page) {
        const QByteArray h = f.read(27);
        if (h.size() < 27 || !h.startsWith("OggS")) break;
        const QByteArray seg = f.read(quint8(h[26]));
        int n = 0;
        for (char c : seg) n += quint8(c);
        b += f.read(n);
    }
    qsizetype p = b.indexOf("OpusTags");
    if (p >= 0) { readVorbis(b, p + 8, t); return; }
    p = b.indexOf(QByteArray("\x03vorbis", 7));
    if (p >= 0) readVorbis(b, p + 7, t);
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

static void readMp4(QFile &f, AudioTags &t) {
    qint64 from = 0, to = f.size();
    if (!mp4Child(f, "moov", from, to) || !mp4Child(f, "udta", from, to) || !mp4Child(f, "meta", from, to)) return;
    from += 4;      // versión y marcas
    if (!mp4Child(f, "ilst", from, to)) return;
    const auto value = [&](const char *name) {
        qint64 a = from, z = to;
        if (!mp4Child(f, QByteArray(name, 4), a, z) || !mp4Child(f, "data", a, z) || z - a < 8 || z - a > 65536) return QString();
        f.seek(a + 8);
        return QString::fromUtf8(f.read(z - a - 8)).trimmed();
    };
    t.title = value("\xA9nam"); t.artist = value("\xA9" "ART"); t.album = value("\xA9" "alb");
}

AudioTags AudioTags::read(const QString &path) {
    AudioTags t;
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return t;
    const QByteArray m = f.peek(12);
    if (m.startsWith("ID3")) readId3(f, t);
    else if (m.startsWith("fLaC")) readFlac(f, t);
    else if (m.startsWith("OggS")) readOgg(f, t);
    else if (m.mid(4, 4) == "ftyp") readMp4(f, t);
    return t;
}
