#pragma once
#include <QDBusContext>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Cola de notificaciones visible para QML (singleton "Notifications"): una tarjeta activa e historial.
class NotificationQueue : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool visible READ visible NOTIFY changed)
    Q_PROPERTY(QString app READ app NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(QString body READ body NOTIFY changed)
    Q_PROPERTY(QString icon READ icon NOTIFY changed)
    Q_PROPERTY(QVariantList buttons READ buttons NOTIFY changed)      // los que pone la app: { key, label }
    Q_PROPERTY(QVariantList history READ history NOTIFY changed)
    Q_PROPERTY(bool dnd READ dnd WRITE setDnd NOTIFY changed)
public:
    explicit NotificationQueue(QObject *parent = nullptr);
    bool visible() const { return m_visible; }
    QString app() const { return m_shown.value("app").toString(); }
    QString title() const { return m_shown.value("title").toString(); }
    QString body() const { return m_shown.value("body").toString(); }
    QString icon() const { return m_shown.value("icon").toString(); }
    QVariantList buttons() const { return m_shown.value("buttons").toList(); }
    QVariantList history() const { return m_history; }
    bool dnd() const { return m_dnd; }
    void setDnd(bool on) { if (m_dnd != on) { m_dnd = on; emit changed(); } }
    // timeoutMs <= 0: 5 s por defecto. Con No molestar solo se guarda en el historial.
    Q_INVOKABLE uint push(const QString &app, const QString &title, const QString &body, const QString &icon, int timeoutMs = 5000,
                          const QStringList &action = {});
    // El aviso entero: app, title, body, icon, action, buttons, y de quién viene (desktop, service). Con el «id» de otro que
    // siga ahí, lo pone al día en su sitio en vez de sumar uno más
    uint post(QVariantMap n, int timeoutMs);
    Q_INVOKABLE void dismiss();
    Q_INVOKABLE void hold(bool on);          // con el puntero encima, el globo no se va
    Q_INVOKABLE static int pidOf(const QString &service);     // el proceso que lo mandó, si sigue ahí
    void withdraw(uint id, uint reason);     // la app lo retira, o ya se atendió: fuera el globo y del Centro
    // Cada aviso guarda su propia orden («action» de push, p. ej. actualizar el sistema) y la conserva en el Centro de
    // notificaciones aunque después lleguen otros. Pulsarlo la ejecuta, avisa a la app que lo mandó o la abre, y lo quita,
    // como en macOS. false: es del sistema y no lleva a ningún sitio (el globo abre el Centro).
    Q_INVOKABLE bool activate(const QString &key = {});             // el globo visible; key: uno de sus botones
    Q_INVOKABLE bool activateAt(int i, const QString &key = {});    // uno del Centro de notificaciones
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE void removeAt(int i);
signals:
    void ran(const QStringList &command);
    void opened(const QVariantMap &n);              // sin orden propia: hay que traer o abrir su app
    void acted(uint id, const QString &key);        // para la app que lo mandó
    void closed(uint id, uint reason);              // 2: el usuario; 3: la app
    void arrived(const QString &app);        // cada aviso, también con No molestar (Tiempo de uso los cuenta)
    void changed();
    void dismissedByUser();

private:
    bool attend(const QVariantMap &n, const QString &key);
    int indexOf(uint id) const;
    QTimer m_timer;
    bool m_visible = false, m_dnd = false;
    uint m_next = 1;
    QVariantMap m_shown;
    QVariantList m_history;
};

// Servicio D-Bus org.freedesktop.Notifications.
class NotificationServer : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
public:
    explicit NotificationServer(NotificationQueue *queue, QObject *parent = nullptr);
    bool start();
public slots:
    uint Notify(const QString &app_name, uint replaces_id, const QString &app_icon, const QString &summary,
                const QString &body, const QStringList &actions, const QVariantMap &hints, int expire_timeout);
    void CloseNotification(uint id);
    QStringList GetCapabilities();
    QString GetServerInformation(QString &vendor, QString &version, QString &spec_version);
signals:
    void NotificationClosed(uint id, uint reason);
    void ActionInvoked(uint id, const QString &action_key);

private:
    NotificationQueue *m_queue;
};
