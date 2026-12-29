#pragma once
#include "bclocale.h"
#include <QObject>
#include <QSettings>

// Ajustes persistentes del usuario (QSettings): movimiento reducido, idioma...
class AppSettings : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool reducedMotion READ reducedMotion WRITE setReducedMotion NOTIFY changed)
    // Accesibilidad ▸ Pantalla (macOS): cristal opaco y bordes más marcados
    Q_PROPERTY(bool reduceTransparency READ reduceTransparency WRITE setReduceTransparency NOTIFY changed)
    Q_PROPERTY(bool increaseContrast READ increaseContrast WRITE setIncreaseContrast NOTIFY changed)
    Q_PROPERTY(QString desktopStyle READ desktopStyle WRITE setDesktopStyle NOTIFY changed)
    Q_PROPERTY(bool widgets READ widgets WRITE setWidgets NOTIFY changed)
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY changed)
    Q_PROPERTY(QString wallpaper READ wallpaper WRITE setWallpaper NOTIFY changed)
    Q_PROPERTY(QString accent READ accent WRITE setAccent NOTIFY changed)
    Q_PROPERTY(bool welcomed READ welcomed WRITE setWelcomed NOTIFY changed)
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY changed)
    // Golden Gate: aspecto claro/oscuro, deslizador de Liquid Glass, Dock y widgets (se recargan en caliente
    // en todos los procesos de BC Shell vigilando el archivo de ajustes)
    Q_PROPERTY(QString appearance READ appearance WRITE setAppearance NOTIFY changed)
    // Aspecto efectivo: «Automático» es claro de 8:00 a 20:00 y oscuro el resto (se revisa cada minuto)
    Q_PROPERTY(bool darkNow READ darkNow NOTIFY changed)
    Q_PROPERTY(double glassTint READ glassTint WRITE setGlassTint NOTIFY changed)
    // Como macOS ▸ Aspecto: color de resaltado del texto ("" = automático, el de énfasis) y estilo de widgets/iconos
    Q_PROPERTY(QString highlight READ highlight WRITE setHighlight NOTIFY changed)
    Q_PROPERTY(QString iconStyle READ iconStyle WRITE setIconStyle NOTIFY changed)   // «» o «tintado»
    Q_PROPERTY(QString widgetStyle READ widgetStyle WRITE setWidgetStyle NOTIFY changed)
    Q_PROPERTY(QString dockPosition READ dockPosition WRITE setDockPosition NOTIFY changed)   // bottom | left | right
    Q_PROPERTY(QString minimizeEffect READ minimizeEffect WRITE setMinimizeEffect NOTIFY changed)   // genio | escala
    Q_PROPERTY(bool appsAsList READ appsAsList WRITE setAppsAsList NOTIFY changed)             // Aplicaciones en lista en vez de cuadrícula
    Q_PROPERTY(bool savePanelFull READ savePanelFull WRITE setSavePanelFull NOTIFY changed)    // el panel de Guardar, entero (con sus carpetas) o en pequeño
    Q_PROPERTY(bool appsSuggestions READ appsSuggestions WRITE setAppsSuggestions NOTIFY changed)   // fila de sugerencias
    Q_PROPERTY(QString launchpadFolders READ launchpadFolders WRITE setLaunchpadFolders NOTIFY changed)   // JSON: [{name, apps:[id]}]
    Q_PROPERTY(bool dockAutohide READ dockAutohide WRITE setDockAutohide NOTIFY changed)
    Q_PROPERTY(bool dockMagnify READ dockMagnify WRITE setDockMagnify NOTIFY changed)
    Q_PROPERTY(bool edgeTiling READ edgeTiling WRITE setEdgeTiling NOTIFY changed)   // arrastrar ventanas a los bordes: mosaico
    Q_PROPERTY(QString nightSchedule READ nightSchedule WRITE setNightSchedule NOTIFY changed)   // turno de noche: "" | "sol" | "22:00-07:00"
    Q_PROPERTY(int nightTemp READ nightTemp WRITE setNightTemp NOTIFY changed)                    // kelvin: más bajo, más cálido
    Q_PROPERTY(bool shakeCursor READ shakeCursor WRITE setShakeCursor NOTIFY changed)   // agitar para encontrar el puntero
    Q_PROPERTY(bool animatedWallpaper READ animatedWallpaper WRITE setAnimatedWallpaper NOTIFY changed)   // bloqueo y salvapantallas
    Q_PROPERTY(int dockSize READ dockSize WRITE setDockSize NOTIFY changed)
    Q_PROPERTY(QStringList dockApps READ dockApps WRITE setDockApps NOTIFY changed)
    Q_PROPERTY(QString widgetLayout READ widgetLayout WRITE setWidgetLayout NOTIFY changed)
    Q_PROPERTY(QString ccModules READ ccModules WRITE setCcModules NOTIFY changed)
    Q_PROPERTY(bool sounds READ sounds WRITE setSounds NOTIFY changed)
    Q_PROPERTY(QStringList dockRecent READ dockRecent WRITE setDockRecent NOTIFY changed)
    Q_PROPERTY(bool dockShowRecent READ dockShowRecent WRITE setDockShowRecent NOTIFY changed)
    Q_PROPERTY(bool missionGroup READ missionGroup WRITE setMissionGroup NOTIFY changed)   // Mission Control: agrupar por app
    Q_PROPERTY(bool clock24 READ clock24 WRITE setClock24 NOTIFY changed)
    // Barra de menús: porcentaje de la batería, lupa de Spotlight y fuente de entrada
    Q_PROPERTY(bool barPercent READ barPercent WRITE setBarPercent NOTIFY changed)
    Q_PROPERTY(bool barSpotlight READ barSpotlight WRITE setBarSpotlight NOTIFY changed)
    Q_PROPERTY(bool barLayout READ barLayout WRITE setBarLayout NOTIFY changed)
    // Última versión cuyas novedades ya se han visto
    Q_PROPERTY(QString seenVersion READ seenVersion WRITE setSeenVersion NOTIFY changed)
    // Envío cercano: visible en la red local y nombre con el que se ve este equipo («» = el del sistema)
    Q_PROPERTY(bool nearbyShare READ nearbyShare WRITE setNearbyShare NOTIFY changed)
    Q_PROPERTY(QString nearbyName READ nearbyName WRITE setNearbyName NOTIFY changed)
    // Barras de desplazamiento: "auto" (siempre a la vista con ratón, como macOS) | "desplazar" | "siempre"
    Q_PROPERTY(QString scrollBars READ scrollBars WRITE setScrollBars NOTIFY changed)
    Q_PROPERTY(bool scrollAlways READ scrollAlways NOTIFY changed)
    // Esquinas activas: [arriba-izq, arriba-der, abajo-izq, abajo-der] → "", mission, desktop, launchpad, notes, lock, notifications
    Q_PROPERTY(QStringList hotCorners READ hotCorners WRITE setHotCorners NOTIFY changed)
public:
    QString appearance() const { return m_appearance; }
    bool darkNow() const;
    void setAppearance(const QString &a);
    double glassTint() const { return m_glass; }
    QString highlight() const { return m_highlight; }
    void setHighlight(const QString &c);
    QString iconStyle() const { return m_iconStyle; }
    void setIconStyle(const QString &st);
    QString widgetStyle() const { return m_widgetStyle; }
    void setWidgetStyle(const QString &s);
    QString dockPosition() const { return m_dockPosition; }
    void setDockPosition(const QString &p);
    QString minimizeEffect() const { return m_minimizeEffect; }
    QString seenVersion() const { return m_seenVersion; }
    void setSeenVersion(const QString &v) { if (v == m_seenVersion) return; m_seenVersion = v; store("novedadesVistas", v); }
    bool nearbyShare() const { return m_nearbyShare; }
    void setNearbyShare(bool on) { if (on == m_nearbyShare) return; m_nearbyShare = on; store("envioCercano", on); }
    QString nearbyName() const { return m_nearbyName; }
    void setNearbyName(const QString &n) { const QString v = n.simplified().left(60); if (v == m_nearbyName) return; m_nearbyName = v; store("envioNombre", v); }
    bool barPercent() const { return m_barPercent; }
    void setBarPercent(bool on) { if (on == m_barPercent) return; m_barPercent = on; store("barraPorcentaje", on); }
    bool barSpotlight() const { return m_barSpotlight; }
    void setBarSpotlight(bool on) { if (on == m_barSpotlight) return; m_barSpotlight = on; store("barraSpotlight", on); }
    bool barLayout() const { return m_barLayout; }
    void setBarLayout(bool on) { if (on == m_barLayout) return; m_barLayout = on; store("barraTeclado", on); }
    QString scrollBars() const { return m_scrollBars; }
    void setScrollBars(const QString &m) { if (m == m_scrollBars || (m != "auto" && m != "desplazar" && m != "siempre")) return; m_scrollBars = m; store("barrasDesplazamiento", m); }
    bool scrollAlways() const { return m_scrollBars == "siempre" || (m_scrollBars == "auto" && mousePresent()); }
    static bool mousePresent();                       // hay un ratón (no solo un trackpad)
    static bool mouseIn(const QString &devices);      // ídem, a partir del texto de /proc/bus/input/devices
    bool savePanelFull() const { return m_savePanelFull; }
    void setSavePanelFull(bool on) { if (on == m_savePanelFull) return; m_savePanelFull = on; store("guardarEntero", on); }
    bool appsAsList() const { return m_appsAsList; }
    void setAppsAsList(bool on) { if (on == m_appsAsList) return; m_appsAsList = on; store("aplicacionesLista", on); }
    bool appsSuggestions() const { return m_appsSuggestions; }
    void setAppsSuggestions(bool on) { if (on == m_appsSuggestions) return; m_appsSuggestions = on; store("aplicacionesSugerencias", on); }
    QString launchpadFolders() const { return m_launchpadFolders; }
    void setLaunchpadFolders(const QString &j);
    void setMinimizeEffect(const QString &e);
    void setGlassTint(double v);
    bool dockAutohide() const { return m_dockAutohide; }
    void setDockAutohide(bool on);
    bool dockMagnify() const { return m_dockMagnify; }
    bool edgeTiling() const { return m_edgeTiling; }
    bool animatedWallpaper() const { return m_animatedWallpaper; }
    QString nightSchedule() const { return m_nightSchedule; }
    void setNightSchedule(const QString &s);
    int nightTemp() const { return m_nightTemp; }
    void setNightTemp(int k);
    bool shakeCursor() const { return m_shakeCursor; }
    void setShakeCursor(bool on);
    void setAnimatedWallpaper(bool on);
    // Mismo fondo en el login, en la entrada y en el escritorio: rehace las copias que usan el compositor y el login
    Q_INVOKABLE void syncWallpaper();
    void setEdgeTiling(bool on);
    void setDockMagnify(bool on);
    int dockSize() const { return m_dockSize; }
    void setDockSize(int px);
    QStringList dockApps() const { return m_dockApps; }
    void setDockApps(const QStringList &l);
    QString widgetLayout() const { return m_widgetLayout; }
    QString ccModules() const { return m_ccModules; }
    void setCcModules(const QString &j);
    void setWidgetLayout(const QString &json);
    bool sounds() const { return m_sounds; }
    QStringList dockRecent() const { return m_dockRecent; }
    void setDockRecent(const QStringList &l);
    bool dockShowRecent() const { return m_dockShowRecent; }
    bool missionGroup() const { return m_missionGroup; }
    bool clock24() const { return m_clock24; }
    QStringList hotCorners() const { return m_hot; }
    void setHotCorners(const QStringList &l) { if (l == m_hot || l.size() != 4) return; m_hot = l; store("esquinas", l); }
    void setClock24(bool on) { if (on == m_clock24) return; m_clock24 = bcHours24 = on; store("reloj24", on); syncHours(); }
    void setDockShowRecent(bool on);
    void setMissionGroup(bool on);
    void setSounds(bool on);
    explicit AppSettings(QObject *parent = nullptr);
    bool reducedMotion() const { return m_reduced; }
    bool reduceTransparency() const { return m_solid; }
    bool increaseContrast() const { return m_contrast; }
    QString desktopStyle() const { return m_style; }
    void setDesktopStyle(const QString &s);
    bool widgets() const { return m_widgets; }
    void setWidgets(bool on);
    QString mode() const { return m_mode; }
    void setMode(const QString &m);
    QString wallpaper() const { return m_wallpaper; }
    void setWallpaper(const QString &p);
    QString accent() const { return m_accent; }
    void setAccent(const QString &c);
    bool welcomed() const { return m_welcomed; }
    void setWelcomed(bool on);
    QString language() const { return m_language; }
    void setReducedMotion(bool on);
    // Pista de la contraseña (botón «?» del login, como macOS): /var/lib/bc-greeter/pista-<usuario>, legible por el login
    Q_INVOKABLE static QString passwordHint(const QString &user);
    Q_INVOKABLE static bool setPasswordHint(const QString &hint);
    // Reloj de 12 o 24 horas de cada usuario, para que el inicio de sesión enseñe la hora como él la tiene: hora-<usuario>
    Q_INVOKABLE static bool hours24(const QString &user);
    Q_INVOKABLE void syncHours() const;
    // Foto del usuario: PNG cuadrado ya recortado en círculo, donde también lo lee el inicio de sesión
    Q_INVOKABLE static QString userPhoto(const QString &user);
    Q_INVOKABLE bool setUserPhoto(const QString &path);   // vacío: vuelve a la inicial
    Q_INVOKABLE void chooseUserPhoto(const QString &title);
    void setReduceTransparency(bool on);
    void setIncreaseContrast(bool on);
    void setLanguage(const QString &l);
    void reload();
signals:
    void changed();
    void photoChanged();

private:
    qint64 m_stamp = -1;
    bool m_reloadPending = false;
    void dynamicWallpaper();
    bool m_reduced = false, m_solid = false, m_contrast = false;
    QString m_language = "es_ES";
    QString m_style = "mac";
    bool m_widgets = true, m_welcomed = false;
    QString m_wallpaper, m_accent = "#2F7BF5", m_highlight, m_iconStyle, m_widgetStyle, m_dockPosition = "bottom", m_minimizeEffect = "genio", m_launchpadFolders = "[]";
    QString m_mode;
    QString m_appearance = "dark", m_widgetLayout, m_ccModules;
    double m_glass = 0.35;
    bool m_nearbyShare = false; QString m_nearbyName, m_seenVersion;
    QString m_nightSchedule;
    int m_nightTemp = 4000;
    bool m_dockAutohide = false, m_dockMagnify = true, m_sounds = true, m_edgeTiling = true, m_animatedWallpaper = true, m_shakeCursor = true;
    int m_dockSize = 49;
    bool m_barPercent = true, m_barSpotlight = true, m_barLayout = true;
    QString m_scrollBars = "auto";
    bool m_appsAsList = false, m_savePanelFull = false, m_appsSuggestions = true;
    QStringList m_dockApps, m_dockRecent, m_hot{"", "", "", "notes"};
    bool m_dockShowRecent = true, m_clock24 = false, m_missionGroup = false;
    class QFileSystemWatcher *m_watch = nullptr;
    void watch();
    template <typename T> void store(const char *key, const T &v);
};
