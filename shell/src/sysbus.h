#pragma once
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

class QSocketNotifier;

// Estado del sistema por avisos, sin sondeos ni programas auxiliares: NetworkManager y BlueZ (bus del sistema), los
// reproductores MPRIS (bus de la sesión) y el núcleo (batería, brillo y cámara). Si un servicio no está, live() es false
// y quien lo usa vuelve a las órdenes de siempre (nmcli, bluetoothctl…).
using DbusIfaces = QMap<QString, QVariantMap>;                 // interfaz → propiedades
using DbusObjects = QMap<QDBusObjectPath, DbusIfaces>;         // objeto → interfaces
Q_DECLARE_METATYPE(DbusIfaces)
Q_DECLARE_METATYPE(DbusObjects)

// Copia de los objetos de un servicio con ObjectManager, puesta al día con sus señales (una consulta, agrupando avisos)
class ObjectMirror : public QObject {
    Q_OBJECT
public:
    ObjectMirror(const QString &service, const QString &root, QObject *parent = nullptr, bool start = false);   // start: arrancar el servicio si está parado
    bool live() const { return m_live; }
    const DbusObjects &objects() const { return m_objs; }
    QString error() const { return m_error; }       // nombre del error de la última respuesta (vale dentro de «done»)
    void fetch();
    void call(const QString &path, const QString &iface, const QString &method, const QVariantList &args, std::function<void(bool)> done = {}, int timeoutMs = 25000);
    void set(const QString &path, const QString &iface, const QString &prop, const QVariant &v, std::function<void(bool)> done = {});
signals:
    void changed();
private slots:
    void onProps(const QDBusMessage &m);
    void onIfaces(const QDBusMessage &m);
private:
    QString m_service, m_root, m_error;
    DbusObjects m_objs;
    bool m_live = false, m_busy = false, m_again = false, m_start = false;
    QTimer m_settle, m_note;
};

class NetLive : public QObject {
    Q_OBJECT
public:
    static NetLive *instance();
    struct State { bool hasWifi = false, wifiEnabled = false, online = false, wired = false; QString connection; int signal = -1; };
    static State read(const DbusObjects &o);
    static QVariantList networks(const DbusObjects &o);         // [{ssid, signal, secure, active}] de más a menos señal, la activa primero
    bool live() const { return m_mirror.live(); }
    const DbusObjects &objects() const { return m_mirror.objects(); }
    void setWifi(bool on);
    void scan();
signals:
    void changed();
private:
    explicit NetLive(QObject *parent);
    ObjectMirror m_mirror;
};

class BtLive : public QObject {
    Q_OBJECT
public:
    static BtLive *instance();
    static bool hardware();                                     // ¿hay algún adaptador?
    static bool available(const DbusObjects &o, bool *on = nullptr);
    static QVariantList devices(const DbusObjects &o);          // [{mac, name, connected, paired}]
    bool live() const { return m_mirror.live(); }
    const DbusObjects &objects() const { return m_mirror.objects(); }
    void setPowered(bool on);
    void scan();                                                // busca 10 s; los que aparecen llegan por changed()
    bool connectDevice(const QString &mac, bool on, std::function<void(bool)> done);   // false: no emparejado o sin BlueZ
signals:
    void changed();
private:
    explicit BtLive(QObject *parent);
    QString adapter() const;
    ObjectMirror m_mirror;
    QTimer m_stop;
};

class MediaLive : public QObject {
    Q_OBJECT
public:
    static MediaLive *instance();
    bool live() const { return m_live; }
    QVariantMap media() const;                                  // {available, playing, title, artist, art}
    bool command(const QString &cmd);                           // play-pause, next, previous
    static QVariantMap describe(const QVariantMap &props);
signals:
    void changed();
private slots:
    void onProps(const QDBusMessage &m);
    void onOwner(const QString &name, const QString &before, const QString &now);
private:
    explicit MediaLive(QObject *parent);
    void add(const QString &service);
    void load(const QString &service, const QString &owner);
    QString current() const;
    struct Player { QString service; QVariantMap props; qint64 stamp = 0; };
    QMap<QString, Player> m_players;                            // nombre único (:1.23) → reproductor
    bool m_live = false;
};

// Avisos del núcleo: «power_supply» y «backlight» (netlink) y apertura o cierre de las cámaras (inotify)
class KernelLive : public QObject {
    Q_OBJECT
public:
    static KernelLive *instance();
    bool live() const { return m_nl >= 0; }
    bool cameraLive() const { return m_ino >= 0; }
    static QString subsystem(const QByteArray &uevent);
    // Brillo de la pantalla por /sys: fracción 0–1, o −1 sin pantalla regulable
    static double brightness(const QString &root = QStringLiteral("/sys/class/backlight"));
    static void setBrightness(double v);                        // por logind (sin contraseña); si no puede, brightnessctl
signals:
    void power();
    void backlight();
    void camera();
private:
    explicit KernelLive(QObject *parent);
    void watchCameras();
    int m_nl = -1, m_ino = -1;
};
