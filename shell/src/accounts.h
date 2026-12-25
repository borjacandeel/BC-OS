#pragma once
#include "agenda.h"
#include <QProcess>

// Cuentas de internet (Ajustes, Calendario y Recordatorios). El trabajo con la red y con el llavero lo hace «bc-cuentas».
class Accounts : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)        // [{id, type, name, user, person, calendars, reminders, error, last}]
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)            // entrando o cambiando una cuenta
    Q_PROPERTY(bool syncing READ syncing NOTIFY busyChanged)
    Q_PROPERTY(QVariantMap found READ found NOTIFY foundChanged)     // servidores de correo que se han probado, para corregirlos a mano
    Q_PROPERTY(bool google READ google CONSTANT)                  // BC OS tiene su propio registro en Google: se entra en el navegador
public:
    explicit Accounts(QObject *parent = nullptr);
    ~Accounts() override;
    QVariantList list();
    bool busy() const { return m_job; }
    bool syncing() const { return m_sync; }
    static bool google();
    QVariantMap found() const { return m_found; }
    Q_INVOKABLE QVariantMap get(const QString &id);
    Q_INVOKABLE void add(const QVariantMap &account, const QString &password);     // → done(ok, id, error)
    Q_INVOKABLE void browse(const QString &type, const QString &server = QString()); // iniciar sesión en el navegador
    Q_INVOKABLE void password(const QString &id, const QString &password);
    Q_INVOKABLE void set(const QString &id, const QVariantMap &c);                 // name, calendars, reminders
    Q_INVOKABLE void mailOn(const QString &id, const QString &address = QString());  // comprobar que el correo de la cuenta funciona y activarlo → done
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void sync();
    Q_INVOKABLE void refresh();                                                    // al abrir una app: si hace más de dos minutos
    Q_INVOKABLE void watchErrors();                                                // el panel: avisa una vez si una cuenta pide entrar otra vez
    Q_INVOKABLE static QString typeName(const QString &type);
    Q_INVOKABLE static QString errorText(const QString &code);
signals:
    void changed();
    void foundChanged();
    void busyChanged();
    void opened(const QString &url);
    void done(bool ok, const QString &id, const QString &error);
    void signInNeeded(const QString &id, const QString &name);
private:
    JsonStore *m_acc = nullptr, *m_state = nullptr;
    QProcess *m_job = nullptr, *m_sync = nullptr;
    bool m_told = false, m_warn = false; QVariantMap m_found;
    QStringList m_warned;
    void ready();
    void run(const QStringList &args, const QByteArray &input);
    void check();
};
