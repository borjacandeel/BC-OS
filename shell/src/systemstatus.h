#pragma once
#include <QObject>
#include <QSet>
#include <QStringList>
#include <QTimer>
#include <functional>

// Estado real del sistema para la barra y el Centro de control: audio, red, batería, brillo, Bluetooth y No molestar.
// Llega por avisos (sysbus.h, pulse.h); wpctl, nmcli, bluetoothctl y brightnessctl quedan de reserva si falta el servicio.
// No empieza a trabajar hasta que algo lee su primer dato: las apps que no enseñan nada de esto no gastan nada.
class SystemStatus : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool audioAvailable READ audioAvailable NOTIFY changed)
    Q_PROPERTY(double volume READ volume NOTIFY changed)
    Q_PROPERTY(bool muted READ muted NOTIFY changed)
    Q_PROPERTY(bool hasWifi READ hasWifi NOTIFY changed)
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY changed)
    Q_PROPERTY(bool online READ online NOTIFY changed)
    Q_PROPERTY(bool wired READ wired NOTIFY changed)
    Q_PROPERTY(QString connection READ connection NOTIFY changed)
    Q_PROPERTY(int signal READ signal NOTIFY changed)
    Q_PROPERTY(bool hasBattery READ hasBattery NOTIFY changed)
    Q_PROPERTY(int batteryPercent READ batteryPercent NOTIFY changed)
    Q_PROPERTY(bool batteryCharging READ batteryCharging NOTIFY changed)
    Q_PROPERTY(bool hasBacklight READ hasBacklight NOTIFY changed)
    Q_PROPERTY(double brightness READ brightness NOTIFY changed)
    Q_PROPERTY(bool bluetoothAvailable READ bluetoothAvailable NOTIFY changed)
    Q_PROPERTY(bool bluetoothOn READ bluetoothOn NOTIFY changed)
    Q_PROPERTY(bool dnd READ dnd WRITE setDnd NOTIFY changed)
    // Punto naranja (micrófono) o verde (cámara) en la barra mientras se usan, como macOS
    Q_PROPERTY(bool micActive READ micActive NOTIFY changed)
    Q_PROPERTY(bool camActive READ camActive NOTIFY changed)
public:
    explicit SystemStatus(QObject *parent = nullptr);
    bool audioAvailable() const { ensure(); return m_audio; }
    double volume() const { ensure(); return m_volume; }
    bool muted() const { ensure(); return m_muted; }
    bool hasWifi() const { ensure(); return m_hasWifi; }
    bool wifiEnabled() const { ensure(); return m_wifiEnabled; }
    bool online() const { ensure(); return m_online; }
    bool wired() const { ensure(); return m_wired; }
    QString connection() const { ensure(); return m_connection; }
    int signal() const { ensure(); return m_signal; }
    bool hasBattery() const { ensure(); return m_hasBattery; }
    int batteryPercent() const { ensure(); return m_batteryPercent; }
    bool batteryCharging() const { ensure(); return m_batteryCharging; }
    bool hasBacklight() const { ensure(); return m_hasBacklight; }
    double brightness() const { ensure(); return m_brightness; }
    bool bluetoothAvailable() const { ensure(); return m_btAvailable; }
    bool bluetoothOn() const { ensure(); return m_btOn; }
    bool dnd() const { return m_dnd; }

    Q_INVOKABLE void setVolume(double v);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void setWifi(bool on);
    Q_INVOKABLE void setBrightness(double v);
    Q_INVOKABLE void setBluetooth(bool on);
    void setDnd(bool on);
    Q_INVOKABLE void refresh();
    bool micActive() const { ensure(); return m_mic; }
    bool camActive() const { ensure(); return m_cam; }

    // Analizadores puros (probados en tst_shell).
    struct Volume { bool ok = false; double value = 0; bool muted = false; };
    static Volume parseWpctl(const QString &out);
    struct Net { bool hasWifi = false; bool online = false; bool wired = false; QString connection; };
    static Net parseNmcliDevices(const QString &out);
    static int parseNmcliSignal(const QString &out);  // % de la red activa, -1 si ninguna
    Q_INVOKABLE static int signalBars(int percent);   // 0..3
    static bool parseBluetoothPowered(const QString &out);
    static void parseBrightnessctl(const QString &out, bool &ok, double &frac);

signals:
    void changed();

private:
    void run(const QString &program, const QStringList &args, std::function<void(int, const QString &)> done);
    void readBattery();
    static bool cameraInUse();
    bool m_mic = false, m_cam = false;
    QTimer m_timer;
    void ensure() const { if (!m_started) { m_started = true; QMetaObject::invokeMethod(const_cast<SystemStatus *>(this), &SystemStatus::begin, Qt::QueuedConnection); } }
    void begin();
    mutable bool m_started = false;
    void readAudio();
    void readNet();
    void readBt();
    void readLight();
    void readCamera();
    void refreshAudio();
    void refreshSlow();
    void refreshWifi();
    bool m_audio = false, m_muted = false, m_hasWifi = false, m_wifiEnabled = false, m_online = false, m_wired = false;
    QSet<QString> m_running;
    bool m_camBusy = false;
    int m_tick = 0;
    bool m_hasBattery = false, m_batteryCharging = false, m_hasBacklight = false, m_btAvailable = false, m_btOn = false, m_dnd = false;
    double m_volume = 0, m_brightness = 0;
    int m_signal = -1, m_batteryPercent = 0;
    QString m_connection;
};
