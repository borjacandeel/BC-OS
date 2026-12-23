#include "../src/desktopdata.h"
#include "../src/mpris.h"
#include "../src/sysbus.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusReply>
#include <QTemporaryDir>
#include <QTest>

class TstMpris : public QObject {
    Q_OBJECT
    QTemporaryDir d;
private slots:
    void initTestCase() {
        const QString bin = d.filePath("bin"), mus = d.filePath("Música/Disco");
        QVERIFY(QDir().mkpath(bin) && QDir().mkpath(mus));
        QFile f(bin + "/mpv");
        QVERIFY(f.open(QIODevice::WriteOnly)); f.write("#!/bin/sh\nexec sleep 30\n"); f.close();
        QVERIFY(f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));
        for (const char *n : {"Uno.mp3", "Dos.mp3", "cover.jpg"}) { QFile a(mus + "/" + n); QVERIFY(a.open(QIODevice::WriteOnly)); a.write("x"); }
        qputenv("HOME", d.path().toUtf8()); qputenv("PATH", bin.toUtf8() + ":" + qgetenv("PATH")); qputenv("XDG_RUNTIME_DIR", d.path().toUtf8());
    }
    void anunciada() {
        const QString name = "org.mpris.MediaPlayer2.bcmusica";
        MediaLive *live = MediaLive::instance();
        MusicPlayer m;
        MprisPlayer::attach(&m);
        m.scan();
        QTRY_COMPARE(m.songs().size(), 2);
        QVERIFY(!QDBusConnection::sessionBus().interface()->isServiceRegistered(name).value());      // en silencio no aparece
        m.play(0);
        QTRY_COMPARE(live->media().value("title").toString(), QString("Dos"));
        QVERIFY(live->media().value("playing").toBool());
        QVERIFY2(live->media().value("art").toString().endsWith("/Disco/cover.jpg"), qPrintable(live->media().value("art").toString()));
        QVERIFY(live->command("play-pause"));
        QTRY_VERIFY(!live->media().value("playing").toBool());
        QVERIFY(live->command("next"));
        QTRY_COMPARE(live->media().value("title").toString(), QString("Uno"));
        QVERIFY(live->media().value("playing").toBool());
        QDBusInterface p(name, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player");
        QVERIFY(p.property("CanPlay").toBool() && !p.property("CanGoNext").toBool());
    }
};
QTEST_MAIN(TstMpris)
#include "tst_mpris.moc"
