#pragma once
#include <QDir>
#include <QFile>
#include <QObject>
#include <QTimer>

// ¿Está puesto Bloq Mayús? Wayland no se lo cuenta a las apps de Qt: se mira la luz del teclado (/sys/class/leds),
// que cualquiera puede leer. Solo mientras haya un campo de contraseña a la vista (`watching`).
class CapsLock : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool on READ on NOTIFY onChanged)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)
public:
    explicit CapsLock(QObject *parent = nullptr) : QObject(parent) {
        m_t.setInterval(250);
        connect(&m_t, &QTimer::timeout, this, &CapsLock::look);
    }
    bool on() const { return m_on; }
    bool watching() const { return m_t.isActive(); }
    void setWatching(bool w) {
        if (w == watching()) return;
        if (w) {
            const QString base = qEnvironmentVariable("BC_LEDS", "/sys/class/leds");
            m_leds.clear();
            for (const QString &n : QDir(base).entryList({"*capslock*"}, QDir::Dirs | QDir::NoDotAndDotDot)) m_leds << base + "/" + n + "/brightness";
            if (m_leds.isEmpty()) return;      // sin teclado con luz no hay nada que vigilar
            m_t.start();
            look();
        } else {
            m_t.stop();
            set(false);
        }
        emit watchingChanged();
    }
signals:
    void onChanged();
    void watchingChanged();

private:
    void look() {
        for (const QString &p : m_leds) {
            QFile f(p);
            if (f.open(QIODevice::ReadOnly) && f.readAll().trimmed().toInt() > 0) { set(true); return; }
        }
        set(false);
    }
    void set(bool v) { if (v != m_on) { m_on = v; emit onChanged(); } }
    QTimer m_t;
    QStringList m_leds;
    bool m_on = false;
};
