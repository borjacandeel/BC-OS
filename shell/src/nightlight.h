#pragma once
#include <QDateTime>
#include <QObject>
#include <QTimer>
#include <functional>

// Turno de noche: calienta el color de las pantallas cambiando su curva de gamma, como Night Shift. No cuesta nada por
// fotograma y los negros siguen siendo negros. Donde el compositor o la gráfica no lo permiten (casi todas las máquinas
// virtuales), `veil` pide el velo ámbar de siempre.
class NightLight : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY changed)             // modo del panel: night | relax | …
    Q_PROPERTY(QString schedule READ schedule WRITE setSchedule NOTIFY changed) // "" | "sol" | "22:00-07:00"
    Q_PROPERTY(int temperature READ temperature WRITE setTemperature NOTIFY changed)
    Q_PROPERTY(bool on READ on NOTIFY changed)
    Q_PROPERTY(bool due READ due NOTIFY changed)       // el horario dice que toca
    Q_PROPERTY(bool skip READ skip WRITE setSkip NOTIFY changed)   // apagado a mano hasta el próximo cambio del horario
    Q_PROPERTY(bool veil READ veil NOTIFY changed)
public:
    explicit NightLight(QObject *parent = nullptr);
    ~NightLight() override;
    QString mode() const { return m_mode; }
    void setMode(const QString &m) { if (m != m_mode) { m_mode = m; update(); } }
    QString schedule() const { return m_schedule; }
    void setSchedule(const QString &s) { if (s != m_schedule) { m_schedule = s; m_skip = false; update(); } }
    int temperature() const { return m_temp; }
    void setTemperature(int k) { if (k != m_temp) { m_temp = k; update(); } }
    bool due() const { return m_due; }
    bool skip() const { return m_skip; }
    void setSkip(bool s) { if (s != m_skip) { m_skip = s; update(); } }
    bool on() const { return m_mode == "night" || (m_due && !m_skip); }
    bool veil() const { return m_veil; }
    std::function<bool(double &lat, double &lon)> place;   // ciudad del Tiempo; sin ella se calcula por la zona horaria
    // ¿Toca a esta hora? Puro, para las pruebas
    static bool dueAt(const QString &schedule, const QDateTime &now, double lat, double lon);
    static bool sun(const QDate &d, double lat, double lon, QDateTime &rise, QDateTime &set);   // false: no sale o no se pone
    static void whitePoint(int kelvin, double rgb[3]);
signals:
    void changed();

private:
    void update();
    void step();
    struct Private;
    Private *d = nullptr;
    QTimer m_minute, m_fade;
    QString m_mode, m_schedule;
    int m_temp = 4000;
    double m_now = 6500, m_goal = 6500;
    bool m_due = false, m_skip = false, m_veil = false;
};
