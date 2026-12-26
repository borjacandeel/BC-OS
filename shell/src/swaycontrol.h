#pragma once
#include <QJSValue>
#include <QFileSystemWatcher>
#include <QHash>
#include <QLocalSocket>
#include <QObject>
#include <QRectF>
#include <QProcess>
#include <QRect>
#include <QElapsedTimer>
#include <QTimer>
#include <QVariantList>
#include <functional>

// Control de sway por IPC (swaymsg): lista de ventanas, enfocar/minimizar/cerrar y modo mosaico/flotante.
class SwayControl : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QVariantList windows READ windows NOTIFY windowsChanged)
    Q_PROPERTY(QStringList appIds READ appIds NOTIFY windowsChanged)
    Q_PROPERTY(int focusedId READ focusedId NOTIFY windowsChanged)
    Q_PROPERTY(QString focusedAppId READ focusedAppId NOTIFY windowsChanged)
    Q_PROPERTY(QString focusedTitle READ focusedTitle NOTIFY windowsChanged)
    Q_PROPERTY(bool tiling READ tiling NOTIFY tilingChanged)
    Q_PROPERTY(QVariantList chromeWindows READ chromeWindows NOTIFY chromeChanged)
    Q_PROPERTY(QVariantList workspaces READ workspaces NOTIFY workspacesChanged)   // escritorios (Mission Control)
    Q_PROPERTY(QString layout READ layout NOTIFY layoutChanged)                  // fuente de entrada: «ES»
public:
    explicit SwayControl(QObject *parent = nullptr);
    bool available() const { return m_available; }
    QVariantList windows() const { return m_windows; }
    QStringList appIds() const { return m_appIds; }
    int focusedId() const { return m_focusedId; }
    QString focusedAppId() const { return m_focusedApp; }
    Q_INVOKABLE QVariantMap focusedWindow() const { for (const QVariant &v : m_windows) if (const QVariantMap m = v.toMap(); m.value("id").toInt() == m_focusedId) return m; return {}; }
    Q_INVOKABLE int focusedPid() const { for (const QVariant &v : m_windows) if (const QVariantMap m = v.toMap(); m.value("id").toInt() == m_focusedId) return m.value(m.value("dialog").toBool() ? "ownerPid" : "pid").toInt(); return 0; }
    QString focusedTitle() const { return m_focusedTitle; }
    bool tiling() const { return m_tiling; }
    QVariantList chromeWindows() const { return m_chrome; }
    QVariantList workspaces() const { return m_workspaces; }
    QString layout() const { return m_layout; }
    Q_INVOKABLE void switchWorkspace(const QString &name);
    Q_INVOKABLE void moveToWorkspace(int id, const QString &name);
    static QVariantList parseWorkspaces(const QByteArray &json);
    static QString parseLayout(const QByteArray &json);

    Q_INVOKABLE void command(const QString &cmd);
    Q_INVOKABLE void focusWindow(int id);
    Q_INVOKABLE void closeWindow(int id);
    Q_INVOKABLE void minimizeWindow(int id);
    Q_INVOKABLE void hideWindow(int id);
    Q_INVOKABLE void showWindow(int id);
    // «Ocultar» (⌘H) y minimizar acaban en el mismo sitio del compositor: aquí se distinguen («hidden» en cada ventana).
    // La que ya está a la vista deja de contar como oculta
    static QVariantList markHidden(const QVariantList &windows, QHash<int, bool> &hidden);
    static QVariantList adoptDialogs(const QVariantList &windows, QHash<int, int> &owners, int front);
    // Marco visible de una ventana: las de BC llevan alrededor un margen transparente para su sombra y, sin quitarlo, las
    // capturas (genio, miniaturas del Dock) salían con un borde del fondo de pantalla
    Q_INVOKABLE QRectF frameOf(const QVariantMap &w, qreal screenWidth) const;
    Q_INVOKABLE static QString geom(const QRectF &r);      // «x,y ANCHOxALTO», como lo pide grim
    Q_INVOKABLE void toggleFullscreen(int id);
    Q_INVOKABLE bool hasApp(const QString &appId) const { return m_appIds.contains(appId); }
    // Enfoca (o restaura si está minimizada) la primera ventana de la app; devuelve false si no hay ninguna.
    Q_INVOKABLE bool focusApp(const QString &appId, int pid = 0);     // pid: esa ventana en concreto
    Q_INVOKABLE void toggleTiling();
    Q_INVOKABLE void setTiling(bool on);
    Q_INVOKABLE void refresh();
    // Llama a «cb» con la lista de ventanas recién pedida: sway no avisa cuando se arrastra o redimensiona una con el ratón
    Q_INVOKABLE void fresh(const QJSValue &cb);

    Q_PROPERTY(bool hyprland READ hyprland CONSTANT)
    // El sway de BC (build/bc-sway): dibuja él mismo el semáforo, las esquinas y la sombra de todas las ventanas y anima lo que
    // les pasa (abrir, cerrar, cambiar de tamaño, pantalla completa, escritorios). El panel solo atiende sus botones
    Q_PROPERTY(bool frames READ frames CONSTANT)
    // Mosaico al arrastrar (Hyprland, como macOS): mientras se arrastra una ventana flotante con el puntero en un borde,
    // snapRect es la zona donde quedará (coordenadas globales); al soltar, la ventana se coloca ahí.
    Q_PROPERTY(QRect snapRect READ snapRect NOTIFY snapChanged)
    Q_PROPERTY(bool snapEnabled MEMBER m_snapEnabled)
    Q_PROPERTY(bool shakeEnabled MEMBER m_shakeEnabled)     // agitar el ratón agranda el puntero
    QRect snapRect() const { return m_snapRect; }
    // Zona de mosaico para el puntero (x, y) en un monitor con área útil `area` (pruebas): vacía si no hay
    static QRect snapZone(const QPoint &cursor, const QRect &monitor, const QRect &area, int gap = 8);
    bool hyprland() const { return m_hypr; }
    bool frames() const { return m_frames; }
    // Aviso del sway de BC al pulsar el semáforo: «minimize», «zoom» o «tile» (vacío: no es uno de ellos) y qué ventana
    static QString frameButton(const QByteArray &event, int *id);
    // Una ventana que no cabe en el área útil (sin barra de menús ni Dock) se encoge a ella y se centra, como en macOS. Muchas
    // apps piden 1440 × 920 sin mirar la pantalla y se abrían con su barra de título fuera de ella. Vacío: ya está bien
    Q_INVOKABLE static QRect tileRect(const QString &how, const QRectF &area, qreal gap);      // menú del botón verde
    Q_INVOKABLE static QRect fitRect(const QRectF &window, const QRectF &area, int gap);
    // Hyprland: traduce una orden de sway (las que usa BC Shell) a despachos de hyprctl (pruebas)
    static QStringList translateToHyprland(const QString &swayCmd, const QHash<int, QString> &addr, const QString &activeWs);
    static QVariantList parseHyprClients(const QByteArray &clients, QHash<int, QString> *addr = nullptr);
    // Analiza la salida de `swaymsg -t get_tree` (pruebas).
    static QVariantList parseTree(const QByteArray &json);
    static QString modeFilePath();
signals:
    void framePressed(int id, const QString &button);     // semáforo de una ventana que no es de BC (sway de BC)
    void restoreAsked(int id);   // restaurar una ventana minimizada con el efecto genio
    void windowsChanged();
    void opening(int id, const QString &appId);      // ventana nueva, nada más existir (antes de volver a leer el árbol)
    void tilingChanged();
    void chromeChanged();
    void workspacesChanged();
    void layoutChanged();
    void snapChanged();
    void controlTapped();        // la tecla Control, pulsada y soltada sola
    // Una app pide atención (ventana «urgente»: mensaje nuevo, descarga terminada…): el Dock rebota su icono
    void attention(const QString &appId);

private:
    void runFresh();
    QList<QJSValue> m_fresh;
    void readMode();
    void refreshHypr();
    void snapPress();
    void snapRelease();
    void snapTick();
    bool m_snapEnabled = true;
    bool m_shakeEnabled = true;
    void shakeCursor();
    QTimer m_cursorAnim;
    QElapsedTimer m_lastShake;
    int m_cursorSize = 0; int m_cursorBase = 24; QString m_cursorTheme;
    QTimer m_snapTimer;
    QElapsedTimer m_snapClock;
    bool m_snapBtn = false, m_snapBusy = false, m_snapDragging = false;
    QString m_snapAddr;
    QPoint m_snapAt0;
    QSize m_snapSize;
    QRect m_snapRect;
    QByteArray m_snapMonitors;
    QHash<QString, QSize> m_untiled;   // ventanas colocadas en mosaico → su tamaño anterior (se recupera al sacarlas)
    void hyprConnect();
    bool m_hypr = false, m_frames = false;
    QHash<int, QString> m_addr;      // id entero → dirección de Hyprland (0x…)
    QString m_activeWs = "1";
    QLocalSocket m_hyprEvents;
    QLocalSocket m_ipc;              // sway: órdenes por el socket IPC (sin lanzar swaymsg en cada una)
    bool sendIpc(const QString &cmd);
    QString m_exe;
    bool m_available = false;
    QVariantList m_windows, m_chrome;
    void setWindows(const QVariantList &w);
    QHash<int, int> m_owners;       // diálogo → ventana de la app que lo ha pedido
    int m_lastFront = -1;           // la última ventana activa que no era un diálogo
    QHash<int, bool> m_hidden;      // ocultas con ⌘H (true: ya guardada por el compositor)
    QStringList m_appIds;
    int m_focusedId = -1;
    QString m_focusedApp = qEnvironmentVariable("BC_DEMO_FOCO"), m_focusedTitle;   // BC_DEMO_FOCO: la app de delante, para las capturas
    bool m_tiling = false;
    QProcess m_events;
    QTimer m_debounce, m_poll, m_slow;
    bool m_dirty = false;
    QString m_hyprReqPath;
    void hyprQuery(const QByteArray &req, std::function<void(bool, const QByteArray &)> done, bool allowEmpty = false);
    void hyprCascade(const QString &addr);
    void hyprEval(const QString &lua);
    void doneRefresh();
    void applyTree(const QByteArray &tree);
    void followChrome();
    QElapsedTimer m_moved;           // última vez que cambió de sitio una ventana ajena
    QFileSystemWatcher m_watch;
    bool m_busy = false;
    QVariantList m_workspaces;
    QString m_layout;
    int m_inputTick = 0;
    void query(const QString &type, std::function<void(const QByteArray &)> done);
};
