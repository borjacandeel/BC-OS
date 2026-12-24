#pragma once
#include <QObject>
#include "sysbus.h"
#include <QVariantList>

// VPN con NetworkManager: WireGuard (.conf) y OpenVPN (.ovpn) importados del archivo que da el proveedor.
class Vpn : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)       // [{uuid, name, kind, active, busy}]
    Q_PROPERTY(bool active READ active NOTIFY changed)           // hay alguna conectada
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    explicit Vpn(QObject *parent = nullptr);
    QVariantList list() const { return m_list; }
    bool active() const { return !m_mark.active.isEmpty(); }
    QString error() const { return m_error; }
    Q_INVOKABLE void watch();                                    // avisa de cambios desde aquí (barra de menús, Ajustes)
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void chooseFile(const QString &title);
    Q_INVOKABLE void importFile(const QString &path);
    Q_INVOKABLE void toggle(const QString &uuid, bool on);
    Q_INVOKABLE void remove(const QString &uuid);
    Q_INVOKABLE void setAuto(const QString &uuid, bool on);
    Q_INVOKABLE void setCredentials(const QString &uuid, const QString &user, const QString &password);
    struct Mark { QStringList active; int saved = 0; bool operator==(const Mark &o) const { return active == o.active && saved == o.saved; } };
    static Mark mark(const DbusObjects &objects);   // qué VPN hay conectada, sin lanzar nada
    static QVariantList parse(const QString &nmcli);
    static QString interfaceName(const QString &file);
    static QString explain(const QString &error);
signals:
    void changed();
    void needCredentials(const QString &uuid, const QString &name, const QString &user);
private:
    void fail(const QString &e) { m_error = e; emit changed(); }
    void setBusy(const QString &uuid, bool on);
    QVariantList m_list; QString m_error; QStringList m_busyIds; Mark m_mark; bool m_begun = false;
};
