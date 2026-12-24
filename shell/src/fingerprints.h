#pragma once
#include <QDBusConnection>
#include <QObject>
#include <QStringList>

// Huellas del usuario (servicio fprintd por D-Bus): si hay lector, qué dedos están registrados, registrar y borrar.
class Fingerprints : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)       // hay lector
    Q_PROPERTY(QStringList fingers READ fingers NOTIFY changed)
    Q_PROPERTY(QString enrolling READ enrolling NOTIFY changed)    // dedo en curso o vacío
    Q_PROPERTY(int stages READ stages NOTIFY changed)
    Q_PROPERTY(int done READ done NOTIFY changed)
    Q_PROPERTY(QString hint READ hint NOTIFY changed)
public:
    explicit Fingerprints(QObject *parent = nullptr);
    bool available() const { return !m_device.isEmpty(); }
    QStringList fingers() const { return m_fingers; }
    QString enrolling() const { return m_enrolling; }
    int stages() const { return m_stages; }
    int done() const { return m_done; }
    QString hint() const { return m_hint; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void enroll(const QString &finger);                // p. ej. right-index-finger
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void verify();                                     // «pon el dedo»: → verified (app Contraseñas)
    Q_INVOKABLE void stopVerify();
    Q_INVOKABLE void remove(const QString &finger);
    Q_INVOKABLE static QString nameOf(const QString &finger);
signals:
    void changed();
    void enrolled(const QString &finger);
    void verified(bool ok);
private slots:
    void onStatus(const QString &result, bool finished);
    void onVerify(const QString &result, bool finished);
private:
    void release();
    void fail(const QString &m) { m_hint = m; m_enrolling.clear(); emit changed(); }
    QString m_device, m_enrolling, m_hint; QStringList m_fingers; int m_stages = 5, m_done = 0; bool m_verifying = false;
};
