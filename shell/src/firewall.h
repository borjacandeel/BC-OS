#pragma once
#include <QObject>
#include <QStringList>

// Cortafuegos (nftables): qué se deja entrar. Lo aplica /usr/lib/bc/bc-cortafuegos con permiso de administrador.
class Firewall : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool on READ on NOTIFY changed)
    Q_PROPERTY(bool blockAll READ blockAll NOTIFY changed)         // ni siquiera lo permitido
    Q_PROPERTY(bool stealth READ stealth NOTIFY changed)           // no responde a «ping»
    Q_PROPERTY(QStringList services READ services NOTIFY changed)  // ssh, envio, red
    Q_PROPERTY(QStringList ports READ ports NOTIFY changed)        // «8080/tcp»
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool custom READ custom NOTIFY changed)             // reglas propias del usuario: no se tocan
public:
    explicit Firewall(QObject *parent = nullptr);
    bool available() const;
    bool on() const { return m_on; }
    bool blockAll() const { return m_block; }
    bool stealth() const { return m_stealth; }
    QStringList services() const { return m_services; }
    QStringList ports() const { return m_ports; }
    bool busy() const { return m_busy; }
    bool custom() const { return m_custom; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void set(const QString &key, const QVariant &value);   // on, blockAll, stealth
    Q_INVOKABLE void setService(const QString &id, bool allowed);
    Q_INVOKABLE bool addPort(const QString &port, const QString &proto);
    Q_INVOKABLE void removePort(const QString &entry);
    void parse(const QString &conf);
signals:
    void changed();
private:
    void apply();
    bool m_on = true, m_block = false, m_stealth = false, m_busy = false, m_custom = false;
    QStringList m_services{"ssh", "envio", "red"}, m_ports;
};
