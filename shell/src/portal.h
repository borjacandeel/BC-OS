#pragma once
#include <QObject>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QJsonObject>
#include <QVariantMap>

class QProcess;

// Diálogos Abrir y Guardar propios de BC OS para TODAS las apps (GTK, Qt, Firefox, Flatpak…): backend de
// xdg-desktop-portal con la interfaz org.freedesktop.impl.portal.FileChooser. Cada petición abre el panel de BC
// («bc-shell --app chooser») y responde con lo elegido. Se arranca solo por activación D-Bus: «bc-shell --portal».

// Una petición en marcha: si la app se cierra o se arrepiente, el portal pide que su panel se vaya
class PortalRequest : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public:
    explicit PortalRequest(QProcess *p, QObject *parent) : QObject(parent), m_p(p) {}
public slots:
    void Close();
private:
    QProcess *m_p;
};

class FileChooserPortal : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
    Q_PROPERTY(uint version READ version CONSTANT)
public:
    explicit FileChooserPortal(QObject *parent = nullptr) : QObject(parent) {}
    uint version() const { return 3; }
    // Opciones del portal → JSON que entiende ChooserApp.qml (también usado por las pruebas)
    static QJsonObject requestJson(bool save, const QString &title, const QVariantMap &options);
    // Lo que se responde a la app según cómo ha acabado el panel: 0 elegido, 1 cancelado, 2 el panel ha fallado (la app
    // puede entonces sacar el suyo, en vez de creer que se ha cancelado o quedarse esperando para siempre)
    static uint answer(bool ran, int code, bool chosen) { return !ran || (code != 0 && code != 1) ? 2u : code == 0 && chosen ? 0u : 1u; }

public slots:
    uint OpenFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                  const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results);
    uint SaveFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                  const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results);

private:
    void run(bool save, const QString &handle, const QString &title, const QVariantMap &options, const QDBusMessage &msg);
};

int runPortal(int argc, char **argv);
