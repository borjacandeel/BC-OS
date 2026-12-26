#pragma once
#include <QAbstractListModel>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QHash>
#include <QSet>
#include <QTimer>
#include <QVariantList>

// Biblioteca de Fotos: índice de ~/Imágenes y ~/Vídeos (fecha, tamaño, duración) guardado en la caché, así que al abrir
// la app las fotos salen al momento y en segundo plano solo se leen las nuevas. Favoritos y álbumes, en
// ~/.local/share/bc/fotos/biblioteca.json: los archivos no se mueven de su sitio.
struct Photo {
    QString path; qint64 mtime = 0, size = 0, taken = 0; int w = 0, h = 0, secs = 0; bool video = false;
    bool operator==(const Photo &o) const { return path == o.path && mtime == o.mtime && size == o.size; }
};

class Photos : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY listChanged)
    Q_PROPERTY(int total READ total NOTIFY listChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(QString section READ section WRITE setSection NOTIFY listChanged)
    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY listChanged)
    Q_PROPERTY(QVariantList albums READ albums NOTIFY listChanged)          // [{id, name, count, cover, video}]
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)     // cámaras y tarjetas con DCIM: [{id, name, path}]
    Q_PROPERTY(QString summary READ summary NOTIFY listChanged)             // «1.204 fotos, 36 vídeos»
    Q_PROPERTY(int importing READ importing NOTIFY importingChanged)        // archivos por copiar
public:
    enum Role { PathRole = Qt::UserRole + 1, VideoRole, FavRole, TimeRole, RatioRole, StampRole };
    explicit Photos(QObject *parent = nullptr);
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : m_view.size(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    int count() const { return m_view.size(); }
    int total() const { return m_all.size(); }
    bool loading() const { return m_loading; }
    QString section() const { return m_section; }
    void setSection(const QString &s);
    QString query() const { return m_query; }
    void setQuery(const QString &q);
    QVariantList albums() const;
    QVariantList devices() const { return m_devices; }
    QString summary() const;
    int importing() const { return m_importing; }

    Q_INVOKABLE void scan();
    Q_INVOKABLE void forget(const QStringList &paths);   // ya no están (a la papelera): fuera al momento, sin esperar a volver a leer las carpetas
    Q_INVOKABLE void findDevices();
    Q_INVOKABLE QVariantMap at(int row) const;                 // {path, name, video, fav, when, dimensions, …}
    Q_INVOKABLE int rowOf(const QString &path) const;
    Q_INVOKABLE QString range(int first, int last) const;       // «18 – 24 dic 2026» de lo que está a la vista
    Q_INVOKABLE QVariantList groups(const QString &by) const;   // by: mes | año → [{title, sub, row, count, cover, video}]
    Q_INVOKABLE bool isFavorite(const QString &path) const { return m_favs.contains(path); }
    Q_INVOKABLE void setFavorite(const QStringList &paths, bool on);
    Q_INVOKABLE QString newAlbum(const QString &name, const QStringList &paths);
    Q_INVOKABLE void addTo(const QString &album, const QStringList &paths);
    Q_INVOKABLE void removeFrom(const QString &album, const QStringList &paths);
    Q_INVOKABLE void renameAlbum(const QString &album, const QString &name);
    Q_INVOKABLE void deleteAlbum(const QString &album);
    Q_INVOKABLE void importFiles(const QStringList &paths);     // copia a ~/Imágenes/AAAA-MM lo que no esté ya
    Q_INVOKABLE void choose(const QString &title);              // «Importar…»: el selector de archivos de BC OS
    Q_INVOKABLE void replaced(const QString &from, const QString &to);   // una edición cambió el nombre del archivo
    // Partes puras (pruebas)
    static bool isVideo(const QString &path);
    static bool isPhoto(const QString &path);
    static Photo read(const QString &path);
    static QStringList walk(const QStringList &roots, int max = 100000);
signals:
    void listChanged();
    void loadingChanged();
    void devicesChanged();
    void importingChanged();
    void imported(int copied, int skipped);
private:
    void setAll(QList<Photo> l);
    void rebuild(QList<Photo> *all = nullptr);
    void save() const;
    void loadLibrary();
    QString root(const char *kind) const;
    QList<Photo> m_all, m_device;
    QList<int> m_view;                                          // índices de m_all (o de m_device)
    QSet<QString> m_favs;
    struct Album { QString id, name; QStringList paths; };
    QList<Album> m_albums;
    QVariantList m_devices;
    QString m_section = QStringLiteral("todas"), m_query, m_shown;
    QFileSystemWatcher m_watch;
    QTimer m_again;
    bool m_loading = false, m_rescan = false, m_stale = false, m_unsaved = false;
    int m_importing = 0;
    const QList<Photo> &source() const { return m_section.startsWith("disp:") ? m_device : m_all; }
};
