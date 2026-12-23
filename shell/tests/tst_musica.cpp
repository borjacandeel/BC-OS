#include "../src/audiotags.h"
#include <QTest>
#include <QTemporaryDir>
#include <QtEndian>

static QByteArray be(quint32 v) { QByteArray b(4, 0); qToBigEndian(v, b.data()); return b; }
static QByteArray le(quint32 v) { QByteArray b(4, 0); qToLittleEndian(v, b.data()); return b; }
static QByteArray atom(const char *n, const QByteArray &d) { return be(d.size() + 8) + QByteArray(n, 4) + d; }
static QByteArray comments() {
    QByteArray b = le(2) + "BC" + le(3);
    for (const QByteArray &c : {QByteArray("title=Última ola"), QByteArray("ARTIST=Los Pinares"), QByteArray("Album=Verano")}) b += le(c.size()) + c;
    return b;
}

class TstMusica : public QObject {
    Q_OBJECT
    QTemporaryDir d;
    AudioTags tags(const QByteArray &b) {
        QFile f(d.filePath("x")); if (!f.open(QIODevice::WriteOnly)) return {};
        f.write(b); f.close(); return AudioTags::read(f.fileName());
    }
    void check(const AudioTags &t) { QCOMPARE(t.title, QString("Última ola")); QCOMPARE(t.artist, QString("Los Pinares")); QCOMPARE(t.album, QString("Verano")); }
private slots:
    void id3() {
        const auto frame = [](const char *id, const QByteArray &t) { return QByteArray(id) + be(t.size()) + QByteArray(2, 0) + t; };
        const QByteArray title = QByteArray("\x03", 1) + QString("Última ola").toUtf8();
        QByteArray u16("\x01\xFF\xFE", 3);
        for (QChar c : QString("Los Pinares")) { u16 += char(c.unicode() & 0xFF); u16 += char(c.unicode() >> 8); }
        const QByteArray b = frame("TIT2", title) + frame("TPE1", u16) + frame("TALB", QByteArray(1, 0) + "Verano") + QByteArray(20, 0);
        check(tags(QByteArray("ID3\x03\x00\x00", 6) + QByteArray(2, 0) + char(b.size() >> 7) + char(b.size() & 0x7F) + b));
    }
    void flac() {
        const QByteArray c = comments();
        check(tags("fLaC" + be(34) + QByteArray(34, 0) + char(0x84) + be(c.size()).mid(1) + c));
    }
    void opus() {
        const auto page = [](const QByteArray &b) { return QByteArray("OggS") + QByteArray(22, 0) + char(1) + char(b.size()) + b; };
        check(tags(page("OpusHead") + page("OpusTags" + comments())));
    }
    void mp4() {
        const auto item = [](const char *n, const QByteArray &v) { return atom(n, atom("data", QByteArray(8, 0) + v)); };
        const QByteArray l = atom("ilst", item("\xA9nam", QString("Última ola").toUtf8()) + item("\xA9" "ART", "Los Pinares") + item("\xA9" "alb", "Verano"));
        check(tags(atom("ftyp", "M4A ") + atom("free", "xx") + atom("moov", atom("udta", atom("meta", QByteArray(4, 0) + l)))));
    }
    void caratulasYLetras() {
        const QByteArray img = QByteArray("\xFF\xD8\xFF\xE0", 4) + QByteArray(300, 'j');
        const auto save = [&](const QByteArray &b) { QFile f(d.filePath("c")); if (f.open(QIODevice::WriteOnly)) f.write(b); return f.fileName(); };
        const auto frame = [](const char *id, const QByteArray &t) { return QByteArray(id) + be(t.size()) + QByteArray(2, 0) + t; };
        const QByteArray b = frame("TIT2", QByteArray(1, 3) + "Bruma") + frame("TPE1", QByteArray(1, 3) + "A") + frame("TALB", QByteArray(1, 3) + "M") + frame("TRCK", QByteArray(1, 3) + "2/9")
                             + frame("APIC", QByteArray(1, 0) + "image/png" + QByteArray(1, 0) + char(4) + QByteArray(1, 0) + "detras") + frame("APIC", QByteArray(1, 1) + "image/jpeg" + QByteArray(1, 0) + char(3) + QByteArray("\xFF\xFEx\0\0\0", 6) + img)
                             + frame("USLT", QByteArray(1, 3) + "spa" + QByteArray(1, 0) + "La la") + QByteArray(20, 0);
        const QString mp3 = save(QByteArray("ID3\x03\x00\x00", 6) + QByteArray(2, 0) + char(b.size() >> 7) + char(b.size() & 0x7F) + b);
        QCOMPARE(AudioTags::cover(mp3), img); QCOMPARE(AudioTags::lyrics(mp3), QString("La la")); QCOMPARE(AudioTags::read(mp3).track, 2);
        const QByteArray pic = be(3) + be(10) + "image/jpeg" + be(0) + QByteArray(16, 0) + be(img.size()) + img;
        QCOMPARE(AudioTags::cover(save("fLaC" + be(34) + QByteArray(34, 0) + char(0x86) + be(pic.size()).mid(1) + pic)), img);
        const QByteArray l = atom("ilst", atom("covr", atom("data", QByteArray(8, 0) + img)));
        QCOMPARE(AudioTags::cover(save(atom("ftyp", "M4A ") + atom("moov", atom("udta", atom("meta", QByteArray(4, 0) + l))))), img);
        // Tamaños falsos: nada, sin salirse del archivo
        QVERIFY(AudioTags::cover(save("fLaC" + QByteArray("\x86\x00\x00\x10", 4) + be(3) + be(0xFFFFFFFF) + be(9) + be(9))).isEmpty());
        QVERIFY(AudioTags::cover(d.filePath("no-existe")).isEmpty());
    }
    void rotos() {      // cortados o con tamaños falsos: vacío, sin colgarse
        const QByteArray c = comments();
        for (const QByteArray &b : {QByteArray(), QByteArray("ID3"), QByteArray("ID3\x03\x00\x40\x7F\x7F\x7F\x7F\xFF\xFF\xFF\xFF", 14), QByteArray("fLaC\x04\xFF\xFF\xFF", 8),
                                    "fLaC" + QByteArray("\x84\x00\x00\x08", 4) + le(0xFFFFFFFF) + le(0xFFFFFFFF), QByteArray("OggS"), be(0) + "ftyp", be(8) + "ftyp" + be(4) + "moov"}) {
            const AudioTags t = tags(b);
            QVERIFY(t.title.isEmpty() && t.artist.isEmpty() && t.album.isEmpty());
        }
    }
};
QTEST_GUILESS_MAIN(TstMusica)
#include "tst_musica.moc"
