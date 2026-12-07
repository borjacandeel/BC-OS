#pragma once
#include <QObject>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QJsonObject>
#include <QVariantMap>

// Diálogos Abrir y Guardar propios de BC OS para TODAS las apps (GTK, Qt, Firefox, Flatpak…): backend de
// xdg-desktop-portal con la interfaz org.freedesktop.impl.portal.FileChooser. Cada petición abre el panel de BC
// («bc-shell --app chooser») y responde con lo elegido. Se arranca solo por activación D-Bus: «bc-shell --portal».
class FileChooserPortal : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
    Q_PROPERTY(uint version READ version CONSTANT)
public:
    explicit FileChooserPortal(QObject *parent = nullptr) : QObject(parent) {}
    uint version() const { return 3; }
    // Opciones del portal → JSON que entiende ChooserApp.qml (también usado por las pruebas)
    static QJsonObject requestJson(bool save, const QString &title, const QVariantMap &options);

public slots:
    uint OpenFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                  const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results);
    uint SaveFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title,
                  const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results);

private:
    void run(bool save, const QString &title, const QVariantMap &options, const QDBusMessage &msg);
};

int runPortal(int argc, char **argv);
