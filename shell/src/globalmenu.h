#pragma once
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QHash>
#include <QMap>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>

// Menús de las apps que no son de BC, en la barra de arriba. Las apps los publican por D-Bus (com.canonical.dbusmenu) y
// dicen dónde de dos formas:
//   · GTK, Firefox, Chromium y Electron se lo dicen al compositor con su ventana (sway de BC: «bc_menu» en el árbol);
//   · Qt, al registrador de siempre (com.canonical.AppMenu.Registrar), que atiende esta misma clase.
// Una app que no los publica no es asunto de esta clase: la barra le pone los suyos (AppMenus.qml).
struct DBusMenuNode {
    int id = 0;
    QVariantMap props;
    QList<DBusMenuNode> kids;
};

class GlobalMenu : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "com.canonical.AppMenu.Registrar")
    Q_PROPERTY(QVariantList menus READ menus NOTIFY menusChanged)       // [{ title, top, items }], vacío si no hay
    Q_PROPERTY(QString app READ app NOTIFY menusChanged)                // de qué app (app_id) son
    Q_PROPERTY(bool wanted READ wanted WRITE setWanted NOTIFY wantedChanged)   // hay barra donde enseñarlos; si no, cada app se queda con la suya
    Q_PROPERTY(bool looking READ looking NOTIFY lookingChanged)         // ventana nueva: aún no se sabe si publica sus menús
public:
    explicit GlobalMenu(QObject *parent = nullptr);
    QVariantList menus() const { return m_menus; }
    QString app() const { return m_app; }
    bool looking() const { return m_looking; }
    bool wanted() const { return m_wanted; }
    void setWanted(bool on);                                            // atender a las apps Qt (y decir a las GTK que hay barra)
    // La ventana de delante (elemento de Sway.windows): app_id, pid, dónde están sus menús («servicio ruta») y ventana X11
    Q_INVOKABLE void follow(const QVariantMap &window);
    Q_INVOKABLE void activate(int id);                                  // elegir una orden
    Q_INVOKABLE void aboutToShow(int id);                               // se abre un menú: hay apps que lo rellenan entonces
    Q_INVOKABLE void closed();                                          // se han cerrado los menús
    Q_INVOKABLE void act(const QString &name);                          // acción de una app GTK 4 (org.gtk.Actions)

    static QVariantList toMenus(const DBusMenuNode &root);              // pruebas
    static QString label(const QString &raw);                           // «_Abrir...» → «Abrir…»
    static QString shortcut(const QVariant &keys);                      // [["Control","Shift","s"]] → «Ctrl+Mayús+S»
    static DBusMenuNode read(const QDBusArgument &a);
    static QString gtkShortcut(const QString &accel);                   // «<Primary><Shift>s» → «Ctrl+Mayús+S»
    static QVariantList withKeys(const QVariantList &items, const QMap<QString, QString> &keys, const QString &path = {});

public slots:   // com.canonical.AppMenu.Registrar
    void RegisterWindow(uint window, const QDBusObjectPath &menu);
    void UnregisterWindow(uint window);
    QString GetMenuForWindow(uint window, QDBusObjectPath &menu);
signals:
    void menusChanged();
    void lookingChanged();
    void wantedChanged();
    void found(const QString &app, const QVariantList &menus);          // los menús de una app han llegado o cambiado (vacío: ya no hay)
    void skillsFound(const QString &app, const QStringList &names);     // acciones que atiende una app GTK 4
    void WindowRegistered(uint window, const QString &service, const QDBusObjectPath &menu);
    void WindowUnregistered(uint window);

private slots:
    void layoutUpdated() { m_again.start(); }

private:
    struct Entry { QString service, path; uint window = 0; uint pid = 0; };
    void use(const QString &service, const QString &path);
    void fetch();
    void look();
    void scan(uint pid);
    void show(const QVariantList &menus);
    void setLooking(bool on);
    void askSkills(const QString &app);
    static bool gtkName(const QString &app, QString &path);
    static void emptySubs(const QVariantList &items, QList<int> &out);
    QString m_app, m_service, m_path;
    QVariantMap m_window;
    QVariantList m_menus;
    void askKeys(const QString &service);
    void insist();
    QHash<QString, QMap<QString, QString>> m_keys;      // atajos de las apps GTK (los cuenta bc-esquinas): servicio → { «Archivo\tNuevo»: atajo }
    QHash<QString, QVariantList> m_known;       // menús ya leídos de cada ventana: al volver a ella salen al momento
    QList<Entry> m_entries;
    QSet<uint> m_scanned;
    QTimer m_again, m_late, m_insist;
    int m_tries = 0;
    QList<int> m_open;
    QSet<QString> m_asked;
    bool m_looking = false, m_wanted = false;
    int m_ask = 0;
};
