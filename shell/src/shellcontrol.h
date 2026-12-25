#pragma once
#include <QDir>
#include <QObject>
#include <QRectF>
#include <QVariantMap>

// Servicio D-Bus org.bcos.Shell del panel: lo usan los atajos de sway (busctl) y los menús de las apps.
class ShellControl : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bcos.Shell")
public:
    explicit ShellControl(QObject *parent = nullptr) : QObject(parent) {}
    bool start();
    // Envía una acción a una app de BC (org.bcos.App.<nombre>.Invoke).
    Q_INVOKABLE void invokeApp(const QString &app, const QString &action);
public slots:
    void ToggleLauncher() { emit launcherToggled(); }
    void ToggleControlCenter() { emit controlCenterToggled(); }
    void Lock() { emit lockRequested(); }
    void ToggleTiling() { emit tilingToggled(); }
    void Power(const QString &action) { emit powerRequested(action); }
    void ToggleClipboard() { emit clipboardToggled(); }
    void ShowWelcome() { emit welcomeRequested(); }
    void ShowOsd(const QString &kind) { if (kind == "volume" || kind == "brightness") emit osdRequested(kind); }
    void SetStyle(const QString &style) { emit styleChanged(style); }
    void SetOption(const QString &key, const QString &value);   // valida clave y valor antes de emitir
    // Vista rápida: la dibuja el panel, por encima de todas las ventanas. rect = icono dentro de la ventana de la app
    void QuickLook(const QString &app, const QStringList &paths, int index, double x, double y, double w, double h, bool full) { emit quickLookRequested(app, paths, index, x, y, w, h, full); }
    void QuickLookKey(const QString &key) { emit quickLookKey(key); }          // cerrar | siguiente | anterior | completa
    void SendNearby(const QStringList &paths) { emit nearbyRequested(paths); }   // Archivos ▸ Compartir ▸ Enviar a un equipo cercano
    // Golden Gate: spotlight, mission, switcher, switcher-back, launchpad, notifications, minimize, appearance
public:
    static const QStringList &actions() {      // las mismas que acepta bc-ctl (lo comprueba tst_shell)
        static const QStringList ok{"spotlight", "assistant", "mission", "switcher", "switcher-back", "launchpad", "notifications", "minimize", "restore", "zoom", "close", "appearance", "desktop", "forcequit", "emoji", "dictation",
                                    "screenshot", "recording-on", "recording-off", "screensaver", "screensaver-off", "away", "back", "whatsnew"};
        return ok;
    }
public slots:
    void Action(const QString &name) {
        if (actions().contains(name)) emit actionRequested(name);
        // «thumb:<ruta>»: miniatura de una captura recién hecha (solo PNG en la carpeta de imágenes del usuario)
        else if (name.startsWith("thumb:") && name.endsWith(".png") && !name.contains("..") && name.mid(6).startsWith(QDir::homePath() + "/"))
            emit actionRequested(name);
    }
signals:
    void actionRequested(const QString &name);
    void nearbyRequested(const QStringList &paths);
    void quickLookRequested(const QString &app, const QStringList &paths, int index, double x, double y, double w, double h, bool full);
    void quickLookKey(const QString &key);
    void launcherToggled();
    void controlCenterToggled();
    void lockRequested();
    void tilingToggled();
    void powerRequested(const QString &action);
    void styleChanged(const QString &style);
    void welcomeRequested();
    void clipboardToggled();
    void osdRequested(const QString &kind);
    void optionChanged(const QString &key, const QString &value);
};

// Servicio D-Bus de una app de BC (org.bcos.App.<nombre>): recibe acciones del menú global.
class AppActions : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bcos.App")
public:
    explicit AppActions(const QString &name, QObject *parent = nullptr);
    void setName(const QString &n) { m_name = n; }
    bool start();
public slots:
    void Invoke(const QString &action) { emit actionInvoked(action); }
signals:
    void actionInvoked(const QString &action);

private:
    QString m_name;
};

// Cliente de notificaciones para las apps (singleton «Notifications» en modo app): envía por D-Bus al panel.
class NotificationClient : public QObject {
    Q_OBJECT
public:
    explicit NotificationClient(QObject *parent = nullptr) : QObject(parent) {}
    Q_INVOKABLE void push(const QString &app, const QString &title, const QString &body, const QString &icon, int timeoutMs = 5000);
    Q_INVOKABLE void sendNearby(const QStringList &paths);       // el panel hace el envío
    Q_INVOKABLE bool quickLook(const QStringList &paths, int index, const QRectF &rect, bool full = false);   // false: no hay panel
    Q_INVOKABLE void quickLookKey(const QString &key);
};

// Control de la ventana propia de una app (minimizar a scratchpad / pantalla completa) vía swaymsg.
class WindowControl : public QObject {
    Q_OBJECT
public:
    explicit WindowControl(QObject *parent = nullptr) : QObject(parent) {}
    Q_INVOKABLE void minimize();
    Q_INVOKABLE void toggleFullscreen();
    // Zoom de macOS (doble clic en la barra o botón verde): ocupar el área útil y volver al tamaño de antes
    Q_INVOKABLE void setGeometry(int x, int y, int w, int h);
};
