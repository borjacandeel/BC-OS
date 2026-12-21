#include "weather.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimeZone>
#include <QUrlQuery>

static constexpr int kEvery = 30 * 60;   // segundos entre consultas

Weather::Weather(QObject *parent, const QString &file) : QObject(parent), m_file(file) {
    if (m_file.isEmpty()) m_file = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/tiempo.json";
    m_timer.setInterval(5 * 60 * 1000);   // refresh() decide si toca consultar
    connect(&m_timer, &QTimer::timeout, this, [this] { refresh(); });
    load();
}

QNetworkAccessManager *Weather::net() {
    if (!m_net) { m_net = new QNetworkAccessManager(this); m_net->setTransferTimeout(12000); }
    return m_net;
}

QString Weather::cityFromZone(const QString &zone) {
    const QString z = zone.section('/', -1).replace('_', ' ');
    static const QHash<QString, QString> es{{"London", "Londres"}, {"Paris", "París"}, {"Berlin", "Berlín"}, {"Lisbon", "Lisboa"}, {"Rome", "Roma"},
        {"New York", "Nueva York"}, {"Mexico City", "Ciudad de México"}, {"Bogota", "Bogotá"}, {"Canary", "Las Palmas"}, {"Tokyo", "Tokio"}};
    return es.value(z, z);
}

void Weather::load() {
    QFile f(m_file);
    if (f.open(QIODevice::ReadOnly)) {
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
        m_city = o["ciudad"].toString();
        if (o.contains("lat") && o.contains("lon")) { m_lat = o["lat"].toDouble(); m_lon = o["lon"].toDouble(); m_hasCoords = true; }
        m_at = QDateTime::fromString(o["fecha"].toString(), Qt::ISODate);
        m_raw = QJsonDocument(o["datos"].toObject()).toJson(QJsonDocument::Compact);
        // Datos de más de 6 h: mejor sin datos que un tiempo que ya no es
        if (m_at.isValid() && m_at.secsTo(QDateTime::currentDateTime()) < 6 * 3600) parse(m_raw);
    }
    if (m_city.isEmpty()) {
        const QString zone = QString::fromUtf8(QTimeZone::systemTimeZoneId());
        if (zone.contains('/') && !zone.startsWith("Etc/")) m_city = cityFromZone(zone);
    }
}

void Weather::save() const {
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    QJsonObject o{{"ciudad", m_city}, {"fecha", m_at.toString(Qt::ISODate)}, {"datos", QJsonDocument::fromJson(m_raw).object()}};
    if (m_hasCoords) { o["lat"] = m_lat; o["lon"] = m_lon; }
    QSaveFile f(m_file);
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); f.commit(); }
}

void Weather::setActive(bool on) {
    if (on == m_active) return;
    m_active = on;
    if (on) { m_timer.start(); refresh(); } else m_timer.stop();
    emit activeChanged();
}

void Weather::setCity(const QString &name, double lat, double lon) {
    m_city = name; m_lat = lat; m_lon = lon; m_hasCoords = true;
    m_now.clear(); m_hours.clear(); m_raw.clear(); m_at = {}; m_busy = false;
    m_results.clear();
    save();
    emit resultsChanged(); emit changed();
    refresh(true);
}

void Weather::search(const QString &name) {
    const int id = ++m_searchId;
    if (name.trimmed().size() < 2) { m_results.clear(); emit resultsChanged(); return; }
    QUrl u("https://geocoding-api.open-meteo.com/v1/search");
    QUrlQuery q; q.addQueryItem("name", QString::fromLatin1(QUrl::toPercentEncoding(name.trimmed()))); q.addQueryItem("count", "6"); q.addQueryItem("language", "es");
    u.setQuery(q);
    QNetworkReply *r = net()->get(QNetworkRequest(u));
    connect(r, &QNetworkReply::finished, this, [this, r, id] {
        r->deleteLater();
        if (id != m_searchId) return;   // ya se ha escrito otra cosa
        QVariantList out;
        const QJsonArray a = QJsonDocument::fromJson(r->readAll()).object()["results"].toArray();
        for (const QJsonValue &v : a) {
            const QJsonObject o = v.toObject();
            QStringList d; for (const char *k : {"admin1", "country"}) if (!o[QLatin1String(k)].toString().isEmpty()) d << o[QLatin1String(k)].toString();
            out << QVariantMap{{"name", o["name"].toString()}, {"detail", d.join(", ")}, {"lat", o["latitude"].toDouble()}, {"lon", o["longitude"].toDouble()}};
        }
        m_results = out; emit resultsChanged();
    });
}

// Coordenadas de la ciudad por defecto (la de la zona horaria): una sola vez
void Weather::locate() {
    QUrl u("https://geocoding-api.open-meteo.com/v1/search");
    QUrlQuery q; q.addQueryItem("name", QString::fromLatin1(QUrl::toPercentEncoding(m_city))); q.addQueryItem("count", "1"); q.addQueryItem("language", "es");
    u.setQuery(q);
    m_busy = true;
    const QString asked = m_city;
    QNetworkReply *r = net()->get(QNetworkRequest(u));
    connect(r, &QNetworkReply::finished, this, [this, r, asked] {
        r->deleteLater();
        if (asked != m_city || m_hasCoords) return;
        m_busy = false;
        const QJsonArray a = QJsonDocument::fromJson(r->readAll()).object()["results"].toArray();
        if (a.isEmpty()) { m_failed = true; emit changed(); return; }
        m_lat = a[0].toObject()["latitude"].toDouble(); m_lon = a[0].toObject()["longitude"].toDouble(); m_hasCoords = true;
        refresh(true);
    });
}

void Weather::refresh(bool force) {
    if (m_busy || m_city.isEmpty()) return;
    // Las horas que se muestran avanzan aunque no toque consultar
    if (!m_raw.isEmpty() && ready()) { parse(m_raw); emit changed(); }
    if (!force && !m_failed && m_at.isValid() && m_at.secsTo(QDateTime::currentDateTime()) < kEvery) return;
    if (!m_hasCoords) { locate(); return; }
    QUrl u("https://api.open-meteo.com/v1/forecast");
    QUrlQuery q;
    // Dos decimales (≈1 km): suficiente para el tiempo
    q.addQueryItem("latitude", QString::number(m_lat, 'f', 2)); q.addQueryItem("longitude", QString::number(m_lon, 'f', 2));
    q.addQueryItem("current", "temperature_2m,weather_code,is_day,wind_speed_10m");
    q.addQueryItem("hourly", "temperature_2m,weather_code,is_day,wind_speed_10m");
    q.addQueryItem("daily", "temperature_2m_max,temperature_2m_min");
    q.addQueryItem("timeformat", "unixtime"); q.addQueryItem("timezone", "auto"); q.addQueryItem("forecast_days", "2");
    u.setQuery(q);
    m_busy = true;
    const QString asked = m_city;
    QNetworkReply *r = net()->get(QNetworkRequest(u));
    connect(r, &QNetworkReply::finished, this, [this, r, asked] {
        r->deleteLater();
        if (asked != m_city) return;
        m_busy = false;
        const QByteArray b = r->readAll();
        m_failed = r->error() != QNetworkReply::NoError || !parse(b);
        if (!m_failed) { m_raw = b; m_at = QDateTime::currentDateTime(); save(); }
        emit changed();
    });
}

bool Weather::parse(const QByteArray &json, const QDateTime &at) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    const QJsonObject c = o["current"].toObject(), h = o["hourly"].toObject(), d = o["daily"].toObject();
    if (!c.contains("temperature_2m")) return false;
    const int code = c["weather_code"].toInt();
    const bool day = c["is_day"].toInt(1) != 0;
    const double wind = c["wind_speed_10m"].toDouble();
    m_now = {{"temp", qRound(c["temperature_2m"].toDouble())}, {"code", code}, {"day", day}, {"icon", iconFor(code, day, wind)}, {"text", textFor(code, wind)}};
    const QJsonArray mx = d["temperature_2m_max"].toArray(), mn = d["temperature_2m_min"].toArray();
    if (!mx.isEmpty() && !mn.isEmpty()) { m_now["max"] = qRound(mx[0].toDouble()); m_now["min"] = qRound(mn[0].toDouble()); }
    m_hours.clear();
    const qint64 from = (at.isValid() ? at : QDateTime::currentDateTime()).toSecsSinceEpoch();
    const QJsonArray t = h["time"].toArray(), te = h["temperature_2m"].toArray(), co = h["weather_code"].toArray(), da = h["is_day"].toArray(), wi = h["wind_speed_10m"].toArray();
    // Hora local de la ciudad, no la del equipo
    const int offset = o["utc_offset_seconds"].toInt();
    for (int i = 0; i < t.size() && m_hours.size() < 6; ++i) {
        const qint64 s = qint64(t[i].toDouble());
        if (s <= from) continue;
        m_hours << QVariantMap{{"time", QDateTime::fromSecsSinceEpoch(s + offset, Qt::UTC).toString("yyyy-MM-ddTHH:mm:ss")}, {"temp", qRound(te.at(i).toDouble())},
                               {"icon", iconFor(co.at(i).toInt(), da.at(i).toInt(1) != 0, wi.at(i).toDouble())}};
    }
    return true;
}

// Códigos WMO de Open-Meteo
QString Weather::iconFor(int c, bool day, double wind) {
    if (c >= 95) return "weather-storm-symbolic";
    if ((c >= 71 && c <= 77) || c == 85 || c == 86) return "weather-snow-symbolic";
    if (c >= 51) return "weather-showers-symbolic";
    if (c == 45 || c == 48) return "weather-fog-symbolic";
    if (wind >= 38) return "weather-windy-symbolic";      // solo si no llueve ni nieva
    if (c == 3) return "weather-overcast-symbolic";
    if (c == 2) return day ? "weather-few-clouds-symbolic" : "weather-few-clouds-night-symbolic";
    return day ? "weather-clear-fill-symbolic" : "weather-clear-night-fill-symbolic";
}

QString Weather::textFor(int c, double wind) {
    if (c >= 95) return tr("Tormenta");
    if ((c >= 71 && c <= 77) || c == 85 || c == 86) return tr("Nieve");
    if (c >= 80) return tr("Chubascos");
    if (c >= 61) return tr("Lluvia");
    if (c >= 51) return tr("Llovizna");
    if (c == 45 || c == 48) return tr("Niebla");
    if (wind >= 38) return tr("Viento");
    if (c == 3) return tr("Nublado");
    if (c == 2) return tr("Parcialmente nublado");
    if (c == 1) return tr("Mayormente despejado");
    return tr("Despejado");
}
