#pragma once
#include <QObject>
#include <QVariantList>

// Índice de aplicaciones .desktop (XDG) para el lanzador con búsqueda.
class AppIndex : public QObject {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY changed)
public:
    struct Entry { QString id, name, exec, icon, comment, category, wmClass; bool terminal = false; bool flatpak = false; };
    explicit AppIndex(const QStringList &dirs = QStringList(), const QString &lang = QString(), QObject *parent = nullptr);
    int count() const { return m_entries.size(); }
    static bool isHiddenId(const QString &id);
    // Ruta de archivo del icono de una app (nombre del tema o ruta absoluta); vacía si no se encuentra. `roots` = carpetas de iconos.
    static QString resolveIcon(const QString &name, const QStringList &roots = {});
    static void clearIconCache();
    Q_INVOKABLE QVariantList search(const QString &query) const;
    Q_INVOKABLE bool launch(const QString &id);
    Q_INVOKABLE void reload();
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
signals:
    void changed();

private:
    static QVariantMap toMap(const Entry &e);
    static QString usagePath();
    static QString resolveIconUncached(const QString &name, const QStringList &roots);
    QStringList m_dirs;
    QString m_lang;
    QList<Entry> m_entries;
};
