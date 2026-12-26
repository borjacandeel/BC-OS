#pragma once
#include <memory>
#include <QRegion>
#include <QSize>
#include <QColor>
#include <QFileInfo>
#include <QObject>
#include <QRectF>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QPoint>
#include <functional>
#include <QPointer>
#include <QProcess>

// Datos reales para los widgets del escritorio (Golden Gate).

// Baterías: la del equipo y las de periféricos (/sys/class/power_supply) y Bluetooth (org.bluez Battery1).
class Batteries : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)   // [{name, percent, charging, kind}]
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
public:
    explicit Batteries(QObject *parent = nullptr);
    QVariantList devices() const { return m_devices; }
    bool active() const { return m_timer.isActive(); }
    void setActive(bool on);
    Q_INVOKABLE void refresh();
    static QString kindFor(const QString &type, const QString &name);   // laptop, mouse, keyboard, headphones, gamepad, phone, battery
signals:
    void changed();
    void activeChanged();
private:
    QVariantList m_devices;
    QTimer m_timer;
};

// Widgets de otras apps: cada app deja un JSON en ~/.local/share/bc/widgets/<id>.json
// { "title": "…", "icon": "nombre-icono", "rows": [{ "label": "…", "detail": "…", "value": 0.4, "right": "…" }] }
// BC OS publica su propio widget «Uso del equipo» con el mismo formato.
class WidgetHost : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList widgets READ widgets NOTIFY changed)
public:
    explicit WidgetHost(QObject *parent = nullptr, const QString &dir = QString());
    QVariantList widgets() const { return m_widgets; }
    Q_INVOKABLE void refresh();
    static QVariantMap parse(const QByteArray &json, const QString &id);
    QString dir() const { return m_dir; }
signals:
    void changed();
private:
    QString m_dir;
    QVariantList m_widgets;
    QTimer m_timer;
};

// Control Center: redes Wi-Fi (nmcli), dispositivos Bluetooth (bluetoothctl) y reproducción (playerctl).
class QuickTools : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList networks READ networks NOTIFY networksChanged)     // [{ssid, signal, secure, active}]
    Q_PROPERTY(QVariantList audioApps READ audioApps NOTIFY audioChanged)         // [{id, name, icon, volume, muted}]
    Q_PROPERTY(QVariantList audioOutputs READ audioOutputs NOTIFY audioChanged)   // [{id, name, icon, active}]
    Q_PROPERTY(QVariantList btDevices READ btDevices NOTIFY btChanged)         // [{mac, name, connected, paired}]
    Q_PROPERTY(QVariantMap media READ media NOTIFY mediaChanged)               // {title, artist, playing, available}
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QVariantList fileResults READ fileResults NOTIFY filesChanged)
    Q_PROPERTY(QString fileQuery READ fileQuery NOTIFY filesChanged)      // lo último que se ha terminado de buscar
    Q_PROPERTY(QStringList displayModes READ displayModes NOTIFY displayModesChanged)
    Q_PROPERTY(QStringList refreshRates READ refreshRates NOTIFY displayModesChanged)
    // Posición de la ventana de esta app en la pantalla (para el cristal de las barras laterales); se sigue con sway
    Q_PROPERTY(QPoint windowPos READ windowPos NOTIFY windowPosChanged)
    Q_PROPERTY(QRectF windowArea READ windowArea NOTIFY windowPosChanged)      // la zona entre la barra de menús y el Dock (sway)
    Q_PROPERTY(bool trackWindow READ trackWindow WRITE setTrackWindow NOTIFY windowPosChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)   // sondeo de reproducción solo con el panel visible
    // Con Hyprland el compositor desenfoca de verdad lo que hay detrás: el cristal no pinta el fondo precalculado
    Q_PROPERTY(bool realBlur READ realBlur CONSTANT)
    // Render por software (sway sin GPU): las animaciones evitan escalados, que cuestan mucha CPU
    Q_PROPERTY(bool softwareRender READ softwareRender CONSTANT)
public:
    bool active() const { return m_active; }
    static bool softwareRender() { return qEnvironmentVariable("QT_QUICK_BACKEND") == "software" || qEnvironmentVariable("QT_QUICK_BACKEND") == "softwarecontext"; }   // = Render.software (RenderEngine lo fija)
    // Lo que de una ventana recibe el puntero: el marco y la franja para cambiar de tamaño, no su sombra. Si no, los clics en
    // la ventana de detrás, a menos de 32 px de la de delante, se perdían en la sombra
    static QRegion hitRegion(const QSize &window, int shadow);
    // Lo que cabe entre la barra de menús y el Dock, preguntado al compositor (~1 ms); vacío si no se sabe
    Q_INVOKABLE QSize room() const;
    Q_INVOKABLE void hitArea(QObject *window, int shadow);
    static bool realBlur() { return qEnvironmentVariable("BC_COMPOSITOR") == "hyprland" || !qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE").isEmpty(); }
    void setActive(bool on);
    explicit QuickTools(QObject *parent = nullptr);
    QVariantList networks() const { return m_networks; }
    QVariantList audioOutputs() const { return m_audio; }
    QVariantList audioApps() const { return m_audioApps; }
    Q_INVOKABLE void setAppVolume(const QString &id, double v);
    Q_INVOKABLE void toggleAppMute(const QString &id);
    QVariantList btDevices() const { return m_bt; }
    QVariantMap media() const { return m_media; }
    QVariantList fileResults() const { return m_files; }
    QString fileQuery() const { return m_fileQuery; }
    QStringList displayModes() const { return m_modes; }
    QStringList refreshRates() const { return m_rates; }
    QPoint windowPos() const { return m_winPos; }
    QRectF windowArea() const { return m_winArea; }
    bool trackWindow() const { return m_track; }
    void setTrackWindow(bool on);
    Q_INVOKABLE void refreshWindowPos() { if (m_track) { pollWindow(); m_winTimer.start(); } }
    // Arrastre de la ventana: sigue su posición a ~60 Hz (socket IPC de sway) hasta que se queda quieta
    Q_INVOKABLE void followWindowMove();
    bool busy() const { return m_busy > 0; }
    Q_INVOKABLE void scanWifi();
    Q_INVOKABLE void connectWifi(const QString &ssid, const QString &password = QString());
    // Salidas de audio (altavoces, HDMI, auriculares…): lista y elección, como el botón de Sonido del Centro de control
    Q_INVOKABLE void scanAudio();
    Q_INVOKABLE void setAudioOutput(const QString &id);
    static QVariantList parseSinks(const QByteArray &json, const QString &def);
    Q_INVOKABLE void scanBluetooth();
    Q_INVOKABLE void toggleBluetoothDevice(const QString &mac, bool connect);
    Q_INVOKABLE void refreshMedia();
    Q_INVOKABLE void mediaCommand(const QString &cmd);     // play-pause, next, previous
    // Spotlight: archivos de la carpeta personal cuyo nombre contiene el texto (asíncrono → fileResults)
    Q_INVOKABLE void searchFiles(const QString &text, bool fresh = false);     // fresh: ha cambiado algo, se mira el disco antes de contestar
    Q_INVOKABLE void warmFiles();                              // pone el índice al día (al abrir Spotlight)
    ~QuickTools() override;
    Q_INVOKABLE static QString calculate(const QString &expr);   // «2+2*3» → «8»; vacío si no es una operación
    Q_INVOKABLE void open(const QString &path);              // xdg-open
    // Dirección de la miniatura (fotos) o del dibujo guardado (SVG) de un archivo: la sirve MiniProvider
    Q_INVOKABLE static QString mini(const QString &path, const QString &tint = {});
    Q_INVOKABLE static QString iconPath(const QString &name); // ruta del icono del tema (vacía si no existe)
    // Emblema de un archivo (como Finder): "alias" si es un enlace, "lock" si no se puede modificar, "" si nada
    Q_INVOKABLE static bool folderHasItems(const QString &path);   // algo visible dentro (para el icono de carpeta)
    Q_INVOKABLE static QString fileEmblem(const QString &path);
    // Ajustes del Sistema ▸ Pantallas y Teclado
    Q_INVOKABLE void listDisplayModes();                       // → displayModes
    Q_INVOKABLE void setDisplayMode(const QString &mode);      // «1920x1080» o «auto»
    Q_INVOKABLE QString savedDisplayMode() const;
    // Copiar y pegar archivos como en el Finder (portapapeles de Wayland con wl-copy / wl-paste, text/uri-list)
    Q_INVOKABLE void copyFiles(const QStringList &paths);
    Q_INVOKABLE static void copyText(const QString &text);   // al portapapeles (wl-copy)
    // Ajustes ▸ General ▸ Actualizaciones: versión instalada y paquetes pendientes (checkupdates, sin root)
    Q_INVOKABLE QString systemVersion() const;
    Q_INVOKABLE void checkUpdates();
    Q_INVOKABLE void scanStorage();                            // → storageScanned({documentos, descargas, …}) en bytes
    Q_INVOKABLE void pasteFilesInto(const QString &dir);          // lo que hay copiado: pasteReady(), y de ahí a FileBrowser::bring
    Q_INVOKABLE void measure(const QString &path);                // lo que ocupa una carpeta, sin parar la ventana: measured()
    Q_INVOKABLE QVariantMap fileInfo(const QString &path) const;   // nombre, tipo, tamaño, fechas, ruta              // la recordada por bc-display o «auto»
    Q_INVOKABLE void setRefreshRate(const QString &hz);        // «60», «144»… o «auto» (la más alta)
    Q_INVOKABLE QString savedRefreshRate() const;
    Q_INVOKABLE void setUiScale(const QString &s);             // «1», «1.25», «1.5», «2» o «auto» (según los ppp)
    Q_INVOKABLE QString savedUiScale() const;
    Q_INVOKABLE bool setKeyboardLayout(const QString &code);   // es, us, gb, fr, de, it, pt, latam
    Q_INVOKABLE static QString keyboardLayout();
    // Datos JSON de las apps (Calendario…): ~/.local/share/bc/<nombre>.json (nombre: letras minúsculas y guiones)
    Q_INVOKABLE static QStringList recentPhotos(int max = 60);   // de Imágenes (dos niveles), las más nuevas primero
    Q_INVOKABLE static QString readData(const QString &name);
    // Reloj ▸ Hora mundial: hora en una zona (IANA, «America/New_York») para el instante epochMs:
    // { h, m, s, dayDiff (−1 ayer, 0 hoy, 1 mañana respecto a la hora local), diffMin (minutos respecto a la local) }
    Q_INVOKABLE static QVariantMap zoneTime(const QString &zone, double epochMs);
    Q_INVOKABLE static bool writeData(const QString &name, const QString &json);
    // Archivos ▸ Recientes: ~/.local/share/recently-used.xbel (estándar freedesktop que escriben GTK y Qt)
    Q_INVOKABLE static QVariantList recentFiles(int max = 120);
    // Dónde se ejecuta BC OS: «vm» (máquina virtual: render por software, sin efectos de GPU) o «fisico» (equipo real:
    // GPU, swayfx con desenfoque, sombras y esquinas). Se guarda en ~/.config/bc/equipo y lo lee bc-session.
    // Pantalla de resolución fija: DRM genérico sobre el framebuffer de la UEFI (bc-efidrm, simpledrm…), p. ej. VirtualBox
    // en Mac ARM. La resolución la elige el firmware y no se puede cambiar desde el sistema.
    Q_INVOKABLE static bool fixedDisplay();
    Q_INVOKABLE static QString detectedMachine();   // detección automática (systemd-detect-virt / DMI)
    Q_INVOKABLE static QString machineKind();       // elección guardada o, si no hay, la detectada
    Q_INVOKABLE static bool setMachineKind(const QString &kind);
    Q_INVOKABLE static bool hasGpu();               // hay /dev/dri/renderD*
    // Esquinas redondeadas en todas las ventanas sin 3D (swayfx por software): ~/.config/bc/esquinas («no» las quita)
    Q_INVOKABLE static bool roundedCorners();
    // La Tienda está instalando o quitando algo (barra de progreso en su icono del Dock)
    Q_INVOKABLE static bool storeBusy();
    Q_INVOKABLE static bool rebootPending() { return QFileInfo::exists(QStringLiteral("/run/bc-reiniciar-pendiente")); }
    // ¿La franja superior del fondo es clara? (texto oscuro en la barra de menús, como macOS). "" = fondo por defecto
    Q_INVOKABLE static bool wallpaperTopLight(const QString &path);
    Q_INVOKABLE static bool wallpaperTopMixed(const QString &path);   // claros y oscuros alternos: texto blanco con velo
    // Direcciones de cada conexión activa: [{device, wired, ip, mask, ip6, mac, router, dns}]; se lee del sistema, sin órdenes
    Q_INVOKABLE static QVariantList netInfo();
    static QString parseGateway(const QString &procRoute, const QString &device);   // de /proc/net/route
    static QStringList parseResolv(const QString &resolvConf);
    Q_INVOKABLE static double wallpaperBarVeil(const QString &path);   // velo bajo la barra de menús: de 0 (ya se lee) a 0,6
    Q_INVOKABLE qreal glassFloor(const QString &path, qreal x, qreal y, qreal w, qreal h, qreal sw, qreal sh, bool dark);   // tinte mínimo para leer encima
    Q_INVOKABLE qreal wallpaperLuma(const QString &path);   // luminancia media del fondo (0 negro … 1 blanco)
    // Color medio del fondo (algo saturado): tinte ambiental del cristal, como macOS
    Q_INVOKABLE static QColor wallpaperAverage(const QString &path);
    Q_INVOKABLE static bool setRoundedCorners(bool on);
    // Motor gráfico (~/.config/bc/compositor): "" automático, "hyprland" o "sway"
    // Inactividad (bc-idle): minutos hasta apagar la pantalla / reposo, con batería («_bat») o corriente («_ac»); 0 = nunca
    Q_INVOKABLE static int energyPref(const QString &key, int def);
    Q_INVOKABLE static bool setEnergyPref(const QString &key, int minutes);
    // Dónde se guardan las capturas (bc-screenshot): escritorio, documentos, imagenes o portapapeles
    Q_INVOKABLE static QString capturePref();
    Q_INVOKABLE static bool setCapturePref(const QString &where);
    Q_INVOKABLE static QString compositorPref();
    Q_INVOKABLE static bool setCompositorPref(const QString &c);
    Q_INVOKABLE static QString terminalPref();                 // "" (automática), ghostty, bc, alacritty, foot
    Q_INVOKABLE static bool setTerminalPref(const QString &t);
    Q_INVOKABLE static bool hasProgram(const QString &name);
    // Acceso remoto (SSH): apagado de serie. Encenderlo o apagarlo pide autorización
    Q_PROPERTY(bool remoteLogin READ remoteLogin NOTIFY remoteLoginChanged)
    bool remoteLogin() const { return m_remote; }
    Q_INVOKABLE void refreshRemoteLogin();
    Q_INVOKABLE void setRemoteLogin(bool on);
    Q_SIGNAL void remoteLoginChanged();
    // Bloqueo a prueba de fallos: marca en $XDG_RUNTIME_DIR/bc-bloqueado mientras la pantalla está bloqueada.
    // Si el panel se cae bloqueado, la sesión lanza swaylock y el panel, al volver, se vuelve a bloquear.
    Q_INVOKABLE static void setLockFlag(bool on);
    Q_INVOKABLE static bool lockFlag();
    // Instantáneas del sistema (/var/lib/bc/instantaneas, las crea un gancho de pacman): [{id, fecha, paquetes}]
    Q_INVOKABLE static QVariantList snapshots();
    // Captura con grim de la pantalla (geom vacía) o de una región «x,y wxh» → señal captured(tag, ruta)
    Q_INVOKABLE void capture(const QString &tag, const QString &geom, double scale = 1);
    // Una ventana sola, entera aunque otra la tape o se salga de la pantalla (sway ≥ 1.11 y grim ≥ 1.5; si no, ok = falso)
    Q_INVOKABLE void captureWindow(const QString &tag, const QString &handle);
    // Miniaturas de ventanas minimizadas (Dock): las apps de BC dejan la suya con el nombre de su proceso
    static QString captureDir();
    Q_INVOKABLE QString minShotPath() const;                      // dónde guarda esta app su miniatura
    Q_INVOKABLE QString minShot(int pid) const;                   // la de otra app («» si no la hay)
    Q_INVOKABLE void forgetShot(const QString &path) const;       // borra una captura (solo de la carpeta de capturas)
    // Cuentagotas: colores (#RRGGBB) de los n×n píxeles alrededor de (x, y) en una captura (la imagen se guarda en caché)
    Q_INVOKABLE QStringList pixelGrid(const QString &path, int x, int y, int n);
    Q_INVOKABLE QSize imageSize(const QString &path);
    static QVariantList parseWifi(const QString &nmcliTerse);
    static QVariantList parseBluetooth(const QString &devices, const QString &connected);
signals:
    void networksChanged();
    void btChanged();
    void audioChanged();
    void storageScanned(const QVariantMap &sizes);
    void mediaChanged();
    void busyChanged();
    void activeChanged();
    void wifiResult(bool ok, const QString &ssid);
    void filesChanged();
    void displayModesChanged();
    void updatesChecked(const QStringList &lines, bool ok);
    void windowPosChanged();
    void pasteReady(const QString &dir, const QStringList &from);
    void measured(const QString &path, const QString &text);
    void captured(const QString &tag, const QString &path, bool ok);
private:
    void run(const QString &prog, const QStringList &args, std::function<void(int, const QString &)> done, int timeoutMs = 20000);
    QVariantList m_networks, m_bt, m_audio, m_audioApps, m_files;
    QStringList m_modes;
    QStringList m_rates;
    QPoint m_winPos;
    QRect m_winArea;
    bool m_active = false, m_wifiSeen = false, m_btSeen = false, m_audioSeen = false;
    void look();                      // «buscando…» durante unos segundos
    bool m_track = false;
    class QLocalSocket *m_winEvents = nullptr;
    QTimer m_winTimer;
    QTimer m_fastTimer;
    int m_still = 0;
    class QLocalSocket *m_ipc = nullptr;
    QByteArray m_ipcBuf;
    bool m_ipcBusy = false;
    void handleTree(const QByteArray &json);
    void pollWindow();
    int m_searchSeq = 0; QString m_fileQuery;
    bool m_remote = false;
    struct FileSearch; std::unique_ptr<FileSearch> m_search;
    QVariantMap m_media;
    int m_busy = 0;
    QTimer m_mediaTimer;
};

// Sonidos del sistema (originales de BC OS, en /usr/share/sounds/bc/<nombre>.wav): se reproducen con pw-play o paplay
// si «Sonidos de la interfaz» está activado en Ajustes.
class SoundPlayer : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void play(const QString &name);
};

// Monitor de Actividad: procesos reales de /proc (CPU % entre muestras, memoria residente, hilos, usuario).
class Processes : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)   // [{pid, name, cpu, cpuTime, mem, memText, threads, user, mine}]
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY changed)
    Q_PROPERTY(bool reverse READ reverse WRITE setReverse NOTIFY changed)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY changed)
    Q_PROPERTY(int threadCount READ threadCount NOTIFY changed)
    Q_PROPERTY(double userCpu READ userCpu NOTIFY changed)
    Q_PROPERTY(double systemCpu READ systemCpu NOTIFY changed)
public:
    explicit Processes(QObject *parent = nullptr);
    // Cada app de BC se llama por su nombre («bc-files» en htop, «Archivos» aquí), no todas «bc-shell»
    static void nameSelf(const QString &name);
    static QString title(const QString &comm);
    QVariantList list() const { return m_list; }
    bool active() const { return m_timer.isActive(); }
    void setActive(bool on);
    QString sortKey() const { return m_sort; }
    void setSortKey(const QString &k) { if (k != m_sort) { m_sort = k; rebuild(); } }
    bool reverse() const { return m_reverse; }
    void setReverse(bool r) { if (r != m_reverse) { m_reverse = r; rebuild(); } }
    QString filter() const { return m_filter; }
    void setFilter(const QString &f) { if (f != m_filter) { m_filter = f; rebuild(); } }
    int threadCount() const { return m_threads; }
    double userCpu() const { return m_userCpu; }
    double systemCpu() const { return m_sysCpu; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE bool quit(int pid, bool force = false);   // «Salir» / «Forzar salida» (solo procesos propios)
signals:
    void changed();
    void activeChanged();
private:
    void rebuild();
    QTimer m_timer;
    QHash<int, qulonglong> m_prevTicks;
    bool m_reverse = false;
    qulonglong m_prevTotal = 0, m_prevUser = 0, m_prevSys = 0;
    QVariantList m_all, m_list;
    QString m_sort = "cpu", m_filter;
    int m_threads = 0;
    double m_userCpu = 0, m_sysCpu = 0;
};

// Notas: cada nota es un archivo de texto en ~/.local/share/bc/notas (la primera línea es el título).
// Eliminar las mueve a «Eliminadas recientemente» (subcarpeta .eliminadas).
class NotesStore : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList notes READ notes NOTIFY changed)       // [{id, title, snippet, date, modified}]
    Q_PROPERTY(QVariantList deleted READ deleted NOTIFY changed)
public:
    explicit NotesStore(QObject *parent = nullptr, const QString &dir = QString());
    QVariantList notes() const { return m_notes; }
    QVariantList deleted() const { return m_deleted; }
    Q_INVOKABLE QString create();                          // devuelve el id de la nota nueva
    Q_INVOKABLE QString text(const QString &id) const;
    Q_INVOKABLE void save(const QString &id, const QString &text);
    Q_INVOKABLE void remove(const QString &id);            // a Eliminadas recientemente (o definitivo si ya estaba)
    Q_INVOKABLE void restore(const QString &id);
    Q_INVOKABLE void reload();
signals:
    void changed();
private:
    QString path(const QString &id) const;
    QVariantList scan(const QString &dir) const;
    QString m_dir;
    QVariantList m_notes, m_deleted;
};

// Música: biblioteca de ~/Música y reproducción con mpv (controlado por su socket IPC JSON).
class MusicPlayer : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList songs READ songs NOTIFY libraryChanged)   // [{path, title, artist, album, track}]
    Q_PROPERTY(int current READ current NOTIFY stateChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY stateChanged)
    Q_PROPERTY(double position READ position NOTIFY progressChanged)
    Q_PROPERTY(double duration READ duration NOTIFY progressChanged)
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    explicit MusicPlayer(QObject *parent = nullptr);
    ~MusicPlayer() override;
    QVariantList songs() const { return m_songs; }
    int current() const { return m_current; }
    bool playing() const { return m_playing; }
    double position() const { return m_pos; }
    double duration() const { return m_dur; }
    bool available() const;
    Q_INVOKABLE void scan();
    Q_INVOKABLE void play(int index);
    Q_INVOKABLE void playList(const QVariantList &indices, int start);   // un disco o un artista: sigue por esa lista
    // Letra: [{t, text}], con t en segundos (-1 si no va sincronizada). Del archivo .lrc que acompaña a la canción o de sus etiquetas
    Q_INVOKABLE QVariantList lyrics(const QString &path) const;
    static QVariantList parseLyrics(const QString &text);
    Q_PROPERTY(QVariantList queue READ queue NOTIFY stateChanged)        // las que siguen (índices en songs)
    QVariantList queue() const;
    Q_INVOKABLE void toggle();
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    Q_INVOKABLE void seek(double seconds);
    static QVariantMap describe(const QString &path);
signals:
    void libraryChanged();
    void stateChanged();
    void progressChanged();
private:
    void send(const QByteArray &json);
    void poll();
    void start(int index);
    int step(int d) const;
    QStringList m_queue;                // rutas; vacía: toda la biblioteca
    QVariantList m_songs;
    int m_current = -1;
    bool m_playing = false, m_scanning = false;
    double m_pos = 0, m_dur = 0;
    class QProcess *m_mpv = nullptr;
    class QLocalSocket *m_sock = nullptr;
    QTimer m_timer;
    QString m_sockPath;
};
