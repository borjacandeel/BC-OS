#pragma once
#include <QObject>
#include <QVariantList>

struct pa_threaded_mainloop;
struct pa_context;

// Sonido por la biblioteca de PipeWire/PulseAudio (libpulse): volumen, silencio, salidas y micrófono en uso, por avisos y
// sin lanzar wpctl ni pactl. Si se compila sin libpulse o no hay servidor, live() es false y se usan las órdenes.
class PulseLive : public QObject {
    Q_OBJECT
public:
    static PulseLive *instance();
    bool live() const { return m_live; }
    bool hasSink() const { return m_has; }
    double volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    bool micInUse() const { return m_mic; }
    QVariantList outputs() const { return m_outputs; }          // [{id, name, icon, active}]
    // Una fila por app que suena, junte los flujos que junte: [{id, name, icon, volume, muted}]
    QVariantList apps() const { return m_apps; }
    void setAppVolume(const QString &id, double v);
    void toggleAppMute(const QString &id);
    void setVolume(double v);
    void toggleMute();
    void setOutput(const QString &id);
    static QString iconFor(const QString &what);
    struct Private;
signals:
    void changed();
private:
    explicit PulseLive(QObject *parent);
    ~PulseLive() override;
    void connectServer();
    bool m_live = false, m_has = false, m_muted = false, m_mic = false;
    double m_volume = 0;
    QVariantList m_outputs, m_apps;
    Private *d = nullptr;
};
