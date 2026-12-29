#pragma once
#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QUrl>
#include <functional>

// El panel de elegir archivos (la propia app en otro proceso). Uno a la vez: pulsar dos veces «Guardar…» abría dos.
namespace Pick {
// El programa que se abre: si BC OS se ha actualizado con la sesión en marcha, el que se está ejecutando ya no existe; el nuevo
inline QString program(QString running) { if (running.endsWith(QLatin1String(" (deleted)"))) running.chop(10); return running; }
inline QString program() { const QString env = qEnvironmentVariable("BC_SHELL_BIN"); return env.isEmpty() ? program(QCoreApplication::applicationFilePath()) : env; }
inline void open(QObject *who, const QJsonObject &req, std::function<void(const QStringList &)> then) {
    static QPointer<QProcess> up;
    if (up) return;
    auto *p = new QProcess(who); up = p;
    const auto off = [p] { if (up == p) up.clear(); p->deleteLater(); };
    QObject::connect(p, &QProcess::finished, who, [p, off, then](int code, QProcess::ExitStatus) {
        QStringList l; for (const QByteArray &b : p->readAllStandardOutput().split('\n')) if (b.startsWith("file://")) l << QUrl(QString::fromUtf8(b).trimmed()).toLocalFile();
        off(); if (code == 0 && !l.isEmpty()) then(l);
    });
    QObject::connect(p, &QProcess::errorOccurred, who, [off](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) off(); });
    p->start(program(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}
}
