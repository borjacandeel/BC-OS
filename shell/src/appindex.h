#pragma once
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantList>

// Índice de aplicaciones .desktop (XDG) para el lanzador con búsqueda.
class AppIndex : public QObject {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY changed)
public:
    struct Entry { QString id, name, exec, icon, comment, category, wmClass, kind, tryExec; QStringList actions; bool terminal = false; bool flatpak = false; };
    explicit AppIndex(const QStringList &dirs = QStringList(), const QString &lang = QString(), QObject *parent = nullptr);
    int count() const { return m_entries.size(); }
    static bool isHiddenId(const QString &id);
    // Ruta de archivo del icono de una app (nombre del tema o ruta absoluta); vacía si no se encuentra. `roots` = carpetas de iconos.
    static QString resolveIcon(const QString &name, const QStringList &roots = {});
    static void clearIconCache();
    Q_INVOKABLE QVariantList search(const QString &query) const;
    Q_INVOKABLE bool launch(const QString &id);
    Q_INVOKABLE bool launchAction(const QString &id, const QString &action);
    Q_INVOKABLE void reload();
    // «Acerca de…»: versión, autoría y licencia de una app, preguntadas a pacman o Flatpak sin esperar (aboutReady)
    Q_INVOKABLE void askAbout(const QString &appId);
    static QVariantMap parseAbout(const QString &out);      // «Version : 1.2-3» (pacman -Qi) o «Version: 1.2» (flatpak info)
    // Datos (id, name, icon) de la app de una ventana a partir de su app_id/clase; vacío si no se encuentra.
    Q_INVOKABLE QVariantMap infoFor(const QString &appId) const;
    // Lectura de un .desktop; devuelve false si debe ocultarse (NoDisplay, Hidden, no es Application...).
    static bool parseDesktop(const QString &text, const QString &lang, Entry &out);
    // Quita códigos de campo (%f %u ...) y separa en programa + argumentos.
    static QStringList commandFor(const QString &exec, bool terminal);
    // Apps sugeridas (primera fila de Aplicaciones): las más usadas y recientes; se completa con las de siempre. El uso
    // se guarda solo en este equipo (~/.local/share/bc/uso-apps.json).
    Q_INVOKABLE QVariantList suggestions(int n = 7) const;
    Q_INVOKABLE void noteUse(const QString &id);
    // Categoría de la vista Aplicaciones a partir de Categories= (las de la App Store: utilidades, productividad,
    // desarrollo, social, entretenimiento, informacion, creatividad, juegos)
    static QString categoryFor(const QString &categories);
    static QString kindFor(const QString &cats);
signals:
    void aboutReady(const QString &appId, const QVariantMap &info);
    void changed();

private:
    static QVariantMap toMap(const Entry &e);
    static QVariantList actionsOf(const Entry &e);
    static QString usagePath();
    static QString resolveIconUncached(const QString &name, const QStringList &roots);
    QStringList m_dirs, m_tried;     // m_tried: programas de los «TryExec» (ruta si está; nombre si falta)
    QString m_lang;
    QList<Entry> m_entries;
    void watch();                 // vigila las carpetas: una app recién instalada o quitada se ve sin volver a entrar
    QFileSystemWatcher m_watch;
    QTimer m_soon;
};
