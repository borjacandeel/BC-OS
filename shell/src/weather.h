#pragma once
#include <QDateTime>
#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Tiempo para el widget (como el de macOS): Open-Meteo, sin clave ni cuenta. Privacidad: no se usa la ubicación ni la IP
// del equipo; solo se envían las coordenadas de la ciudad elegida (por defecto, la de la zona horaria del sistema).
// Solo consulta mientras algún widget de Tiempo está a la vista, como mucho cada 30 min; la última respuesta se guarda.
class Weather : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY changed)            // hay datos que mostrar
    Q_PROPERTY(bool failed READ failed NOTIFY changed)          // última consulta fallida (sin red…)
    Q_PROPERTY(QString city READ city NOTIFY changed)
    Q_PROPERTY(QVariantMap now READ now NOTIFY changed)         // {temp, code, day, icon, text, max, min}
    Q_PROPERTY(QVariantList hours READ hours NOTIFY changed)    // seis próximas horas: [{time (ISO), temp, icon}]
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)   // búsqueda de ciudad: [{name, detail, lat, lon}]
public:
    explicit Weather(QObject *parent = nullptr, const QString &file = QString());
    bool active() const { return m_active; }
    void setActive(bool on);
    bool ready() const { return !m_now.isEmpty(); }
    bool failed() const { return m_failed; }
    QString city() const { return m_city; }
    bool coords(double &lat, double &lon) const { if (m_hasCoords) { lat = m_lat; lon = m_lon; } return m_hasCoords; }
    QVariantMap now() const { return m_now; }
    QVariantList hours() const { return m_hours; }
    QVariantList results() const { return m_results; }
    Q_INVOKABLE void search(const QString &name);
    Q_INVOKABLE void setCity(const QString &name, double lat, double lon);
    Q_INVOKABLE void refresh(bool force = false);

    static QString iconFor(int code, bool day, double wind = 0);
    static QString textFor(int code, double wind = 0);
    // Interpreta la respuesta de Open-Meteo; «at» fija la hora actual (pruebas)
    bool parse(const QByteArray &json, const QDateTime &at = QDateTime());
    static QString cityFromZone(const QString &zone);           // «Europe/Madrid» → «Madrid»
    void load();          // relee la última consulta guardada
signals:
    void changed();
    void activeChanged();
    void resultsChanged();
private:
    void save() const;
    void locate();
    QNetworkAccessManager *net();
    QString m_file, m_city;
    double m_lat = 0, m_lon = 0;
    bool m_active = false, m_failed = false, m_busy = false, m_hasCoords = false;
    QVariantMap m_now;
    QVariantList m_hours, m_results;
    QByteArray m_raw;
    QDateTime m_at;
    QTimer m_timer;
    int m_searchId = 0;
    QNetworkAccessManager *m_net = nullptr;
};
