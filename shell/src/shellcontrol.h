#pragma once
#include "frontheld.h"
#include <QDir>
#include <QObject>
#include <QRegularExpression>
#include <QRectF>
#include <QVariantMap>

// Servicio D-Bus org.bcos.Shell del panel: lo usan los atajos de sway (busctl) y los menús de las apps.
class ShellControl : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bcos.Shell")
public:
    explicit ShellControl(QObject *parent = nullptr) : QObject(parent) {}
    bool start();
    static void guardPowerKey();
    // Envía una acción a una app de BC (org.bcos.App.<nombre>.Invoke).
    // Con el proceso, a ESA ventana: con dos de Archivos abiertas, la orden iba siempre a la primera.
    Q_INVOKABLE static void holdFront(int pid) { FrontHeld::set(pid); }      // 0: ya no
    Q_INVOKABLE void invokeApp(const QString &app, const QString &action, int pid = 0);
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
        static const QStringList ok{"spotlight", "assistant", "mission", "switcher", "switcher-back", "launchpad", "notifications", "minimize", "restore", "hide", "hide-others", "zoom", "close", "appearance", "desktop", "forcequit", "emoji", "dictation",
                                    "screenshot", "recording-on", "recording-off", "screensaver", "screensaver-off", "away", "back", "whatsnew"};
        return ok;
    }
public slots:
    void Action(const QString &name) {
        if (actions().contains(name)) emit actionRequested(name);
        // «thumb:<ruta>»: miniatura de una captura recién hecha (solo PNG en la carpeta de imágenes del usuario)
        else if (name.startsWith("thumb:") && name.endsWith(".png") && !name.contains("..") && name.mid(6).startsWith(QDir::homePath() + "/"))
            emit actionRequested(name);
        // «green:75,26», «green:menu:75,26», «green:out», «green:off»: el puntero y el botón verde de la ventana de delante
        else if (static const QRegularExpression green("^green:(out|off|(menu:)?\\d{1,4},\\d{1,4})$"); green.match(name).hasMatch()) emit actionRequested(name);
        else if (name == "leave:reboot" || name == "leave:poweroff" || name == "leave:logout") emit actionRequested(name);      // sin preguntar (el instalador, al acabar)
        else if (name.startsWith("focus:bc-")) emit focusRequested(name.section(':', 1, 1), name.section(':', 2, 2).toInt());   // traer una app: focus:<app_id>[:<proceso>]
    }
signals:
    void focusRequested(const QString &appId, int pid);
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

// Servicio D-Bus de una app de BC: recibe acciones del menú global y, si ya está abierta, lo que se le pida abrir.
// org.bcos.App.<nombre> es la primera ventana; org.bcos.App.<nombre>.p<proceso>, esa en concreto.
class AppActions : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bcos.App")
    Q_PROPERTY(QString showing READ showing WRITE setShowing NOTIFY showingChanged)   // carpeta o archivo a la vista
public:
    explicit AppActions(const QString &name, QObject *parent = nullptr);
    ~AppActions() override { leave(); }
    void setName(const QString &n) { m_name = n; }
    bool start();
    Q_INVOKABLE static bool held() { return FrontHeld::mine(); }  // el panel tiene el teclado, pero esta sigue delante
    Q_INVOKABLE void leave();                                  // se está cerrando: pedirla otra vez abre una nueva
    QString showing() const { return m_showing; }
    void setShowing(const QString &s);
public slots:
    void Invoke(const QString &action) { emit actionInvoked(action); }
    void Open(const QString &what) { emit openAsked(what); }
signals:
    void openAsked(const QString &what);
    void showingChanged();
    void actionInvoked(const QString &action);

private:
    QString m_name, m_showing;
    bool m_on = false;
};

// org.freedesktop.FileManager1: «Mostrar en la carpeta» de Firefox, Chromium, los portales y cualquier otro programa
class FolderService : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")
public:
    explicit FolderService(QObject *parent = nullptr) : QObject(parent) {}
    bool start();
public slots:
    void ShowFolders(const QStringList &uris, const QString &startupId);
    void ShowItems(const QStringList &uris, const QString &startupId);           // su carpeta, con ellos elegidos
    void ShowItemProperties(const QStringList &uris, const QString &startupId);
signals:
    void wanted(const QString &what);        // lo que se le pide a Archivos (como en --open)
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
    // El sway de BC lleva la ventana de un tamaño a otro él mismo: la app no añade su propia animación encima
    Q_PROPERTY(bool smooth READ smooth CONSTANT)
    Q_PROPERTY(bool canPlace READ canPlace CONSTANT)      // hay a quién pedirle sitio y tamaño (en X11, la ventana cambia ella)
public:
    static bool canPlace() { return !qEnvironmentVariableIsEmpty("SWAYSOCK") || !qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE"); }
    static bool smooth() { return qEnvironmentVariable("BC_SWAY") == QLatin1String("1") && qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE"); }
    explicit WindowControl(QObject *parent = nullptr) : QObject(parent) {}
    Q_INVOKABLE void minimize();
    Q_INVOKABLE void toggleFullscreen();
    // Zoom de macOS (doble clic en la barra o botón verde): ocupar el área útil y volver al tamaño de antes
    // `glide`: que el sway de BC la lleve hasta ahí; si no, cambia de una vez
    Q_INVOKABLE void setGeometry(int x, int y, int w, int h, bool glide = true);
    // Dónde se amplía: `area` (Quick.windowArea) en sway; en Hyprland se le pregunta; `rest` si nadie lo sabe
    Q_INVOKABLE static QRectF zoomArea(const QRectF &area, const QRectF &rest);
};
