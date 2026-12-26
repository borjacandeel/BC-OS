#pragma once
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QIODevice>
#include <QObject>
#include <QVariantMap>

struct PolkitSubject { QString kind; QVariantMap details; };
Q_DECLARE_METATYPE(PolkitSubject)
Q_DECLARE_METATYPE(QList<PolkitSubject>)

// Agente de autorización de BC OS: cuando una app pide permisos de administrador, polkit llama aquí y el panel enseña
// la ventana de «huella o contraseña». La comprobación la hace siempre el ayudante de polkit (root, PAM «polkit-1»):
// este proceso solo pasa mensajes y nunca decide si la contraseña es buena.
class PolkitAgent : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.PolicyKit1.AuthenticationAgent")
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)        // lo que se quiere hacer
    Q_PROPERTY(QString app READ app NOTIFY changed)                // programa que lo pide
    Q_PROPERTY(QString user READ user NOTIFY changed)
    Q_PROPERTY(QString state READ state NOTIFY changed)            // huella | clave | comprobando | bien
    Q_PROPERTY(QString hint READ hint NOTIFY changed)              // aviso del lector o del sistema
public:
    explicit PolkitAgent(QObject *parent = nullptr);
    ~PolkitAgent() override;
    void start();                                                  // se registra (y se vuelve a registrar si polkit reinicia)
    bool active() const { return m_active; }
    QString message() const { return m_message; }
    QString app() const { return m_app; }
    QString user() const { return m_user; }
    QString state() const { return m_state; }
    QString hint() const { return m_hint; }
    Q_INVOKABLE void answer(const QString &password);
    Q_INVOKABLE void usePassword();                                // deja la huella y pide la contraseña
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void demo(const QString &state);                   // capturas

    static bool isFingerPrompt(const QString &text);               // texto de pam_fprintd (en inglés o español)
    static QString wording(const QString &action, const QString &message, const QMap<QString, QString> &details);
    static QString asker(const QByteArray &comm, const QByteArray &cmdline);     // qué programa lo pide
    static QString unescape(const QByteArray &line);               // deshace g_strescape
public slots:
    void BeginAuthentication(const QString &action, const QString &message, const QString &icon, const QMap<QString, QString> &details,
                             const QString &cookie, const QList<PolkitSubject> &identities);
    void CancelAuthentication(const QString &cookie);
signals:
    void changed();
    void rejected();                                               // contraseña o huella incorrecta: la ventana se agita
    void granted();
private:
    void registerAgent();
    void runHelper();
    void stopHelper();
    void onLine(const QByteArray &line);
    void finish(bool ok, const QString &error = QString());
    void setState(const QString &s, const QString &hint = QString()) { m_state = s; m_hint = hint; emit changed(); }
    struct Request { QDBusMessage msg; QString message, app, cookie, user; };
    void next();
    QList<Request> m_queue;
    QDBusMessage m_msg;
    QObject *m_io = nullptr;                                       // QLocalSocket o QProcess
    QByteArray m_buf;
    QString m_message, m_app, m_user, m_state, m_hint, m_cookie, m_pending;
    bool m_active = false, m_prompt = false, m_registered = false;
    int m_tries = 0;
};
