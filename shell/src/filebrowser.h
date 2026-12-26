#pragma once
#include <QDateTime>
#include <QAbstractListModel>
#include <QFileInfoList>
#include <QVariantList>
#include <QFileSystemWatcher>
#include <QTimer>

// Modelo del directorio real con historial, breadcrumb y filtro por nombre.
class FileBrowser : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY pathChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(bool canBack READ canBack NOTIFY historyChanged)
    Q_PROPERTY(bool canForward READ canForward NOTIFY historyChanged)
    Q_PROPERTY(bool canUp READ canUp NOTIFY pathChanged)
    Q_PROPERTY(bool available READ available NOTIFY pathChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(QVariantList crumbs READ crumbs NOTIFY pathChanged)
    Q_PROPERTY(bool inTrash READ inTrash NOTIFY pathChanged)
    // Orden y grupos de la vista (como el Finder): nombre | clase | fecha | tamano | etiquetas
    Q_PROPERTY(QString sortKey READ sortKey WRITE setSortKey NOTIFY sortChanged)
    Q_PROPERTY(bool sortDesc READ sortDesc WRITE setSortDesc NOTIFY sortChanged)
    Q_PROPERTY(bool groups READ groups WRITE setGroups NOTIFY sortChanged)
    // Archivos ocultos a la vista (⇧⌘.), recordado como el orden
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY hiddenChanged)
    // Deshacer (⌘Z): lo último que se movió, copió, renombró, creó o tiró, en cualquier ventana de este programa
    Q_PROPERTY(QString undoLabel READ undoLabel NOTIFY undoChanged)
    // Operación larga en segundo plano (copiar, mover a otro disco, comprimir, vaciar la papelera…), la misma para todas las vistas
    Q_PROPERTY(bool working READ working NOTIFY workChanged)
    Q_PROPERTY(double workProgress READ workProgress NOTIFY workChanged)
    Q_PROPERTY(QString workLabel READ workLabel NOTIFY workChanged)
    Q_PROPERTY(QString workDetail READ workDetail NOTIFY workChanged)
    Q_PROPERTY(bool workStoppable READ workStoppable NOTIFY workChanged)
public:
    enum Roles { NameRole = Qt::UserRole + 1, PathRole, KindRole, IsDirRole, SizeRole, ModifiedRole, TagsRole, MimeRole, SectionRole };
    explicit FileBrowser(QObject *parent = nullptr);
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : m_items.size(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    bool working() const;
    double workProgress() const;
    QString workLabel() const;
    QString workDetail() const;
    bool workStoppable() const;
    Q_INVOKABLE void stopWork();
    QString filter() const { return m_filter; }
    void setFilter(const QString &f);
    QString sortKey() const { return m_sort; }
    bool sortDesc() const { return m_desc; }
    bool groups() const { return m_groups; }
    void setSortKey(const QString &k) { if (k != m_sort) applySort(k, m_desc, m_groups); }
    void setSortDesc(bool d) { if (d != m_desc) applySort(m_sort, d, m_groups); }
    void setGroups(bool g) { if (g != m_groups) applySort(m_sort, m_desc, g); }
    Q_INVOKABLE void sortBy(const QString &key);          // clic en una columna: la misma invierte el sentido
    bool showHidden() const { return m_hidden; }
    void setShowHidden(bool h);
    QString undoLabel() const;
    Q_INVOKABLE void group(bool begin);                    // varias operaciones seguidas se deshacen juntas
    Q_INVOKABLE bool undo();
    // Llevar varios a una carpeta (mover o copiar). Lo que no es inmediato sigue en segundo plano; al terminar: landed()
    Q_INVOKABLE bool bring(const QStringList &paths, const QString &dir, bool copy);
    Q_INVOKABLE int trash(const QStringList &paths);       // a la papelera, y se deshacen juntos: cuántos van
    Q_INVOKABLE QString createFolder(const QString &name);  // ruta de la carpeta creada ("" si no se pudo)
    Q_INVOKABLE bool goTo(const QString &text);            // «Ir a la carpeta»: ruta con ~ o relativa; si es un archivo, abre su carpeta
    Q_INVOKABLE QString expand(const QString &text) const;
    Q_INVOKABLE QStringList complete(const QString &text) const;   // carpetas que empiezan por lo escrito
    Q_INVOKABLE bool renamePath(const QString &path, const QString &newName);
    Q_INVOKABLE bool renameMany(const QStringList &paths, const QStringList &names);
    Q_INVOKABLE void restoreSort();                        // recupera el orden guardado y, desde ahí, lo recuerda
    Q_INVOKABLE int rowOf(const QString &path) const;
    Q_INVOKABLE void hoursChanged();       // al cambiar entre 12 y 24 horas en Ajustes, las fechas se vuelven a escribir
    static QString whenText(const QDateTime &t, const QDate &today, bool h24);   // «hoy, 8:30 p. m.», «18 dic 2026, 6:21 p. m.»
    static QString sizeText(qint64 bytes, bool dir);                              // «407 bytes», «4 KB», «928,8 MB», «--»
    static QString classText(const QFileInfo &fi);
    bool canBack() const { return m_hpos > 0; }
    bool canForward() const { return m_hpos + 1 < m_history.size(); }
    bool canUp() const;
    bool available() const { return m_available; }
    QVariantList crumbs() const;

    Q_INVOKABLE void open(const QString &path);          // navega (añade al historial)
    Q_INVOKABLE void activate(int row);                   // doble click: entra si es carpeta; abre el archivo con xdg-open
    Q_INVOKABLE void back();
    Q_INVOKABLE void forward();
    Q_INVOKABLE void up();
    Q_INVOKABLE void place(const QString &name);          // home, desktop, documents, downloads, pictures, music
    Q_INVOKABLE QString placePath(const QString &name) const;
    bool inTrash() const;
    Q_INVOKABLE QString trashPath() const;                // ~/.local/share/Trash/files
    Q_INVOKABLE void openTrash();
    Q_INVOKABLE QString nameAt(int row) const;
    Q_INVOKABLE bool newFolder(const QString &name);
    Q_INVOKABLE bool renameAt(int row, const QString &newName);
    Q_INVOKABLE bool transfer(const QString &src, const QString &dir, bool copy);   // arrastrar a una carpeta (mover o, con ⌥, copiar)
    Q_INVOKABLE bool trashFile(const QString &src, bool wait = false);     // wait: vuelve cuando ya está hecho, aunque sea de otro disco
    Q_INVOKABLE bool trashAt(int row);                    // mueve a la papelera (especificación FreeDesktop)
    // Utilidad de Compresión (bsdtar): .zip junto a los originales; al descomprimir, un solo elemento queda suelto y varios,
    // en una carpeta con el nombre del archivo
    Q_INVOKABLE bool compress(const QStringList &paths);
    Q_INVOKABLE bool extract(const QString &archive);
    static bool isArchive(const QString &name);
    Q_INVOKABLE bool restoreAt(int row);                  // solo dentro de la papelera
    Q_INVOKABLE bool deleteAt(int row);                   // eliminación definitiva, solo en la papelera
    Q_INVOKABLE bool emptyTrash();
    Q_INVOKABLE void reload() { load(m_path); }
    // Golden Gate (Archivos como Finder): etiquetas de color (atributo extendido user.xdg.tags, estándar de freedesktop),
    // filtro por etiqueta y vista rápida de texto.
    Q_INVOKABLE bool tagFile(const QString &path, const QString &color);
    Q_INVOKABLE bool setTag(int row, const QString &color);      // color vacío = quitar etiquetas
    Q_INVOKABLE void setTagFilter(const QString &color);
    Q_INVOKABLE QString textPreview(const QString &path, int maxBytes = 20000) const;
    Q_INVOKABLE QVariantMap infoAt(int row) const;
    Q_INVOKABLE QVariantList rowsOf(const QString &kind) const;     // filas de ese tipo («imagen»…)
    Q_INVOKABLE QString freeSpace() const;          // espacio libre del volumen de la carpeta («12,3 GB»)
    Q_INVOKABLE QVariantMap infoForPath(const QString &path) const;   // lo mismo para un elemento de una carpeta desplegada
    // Datos de una foto para la vista previa (como «Más información» del Finder): tamaño en píxeles y, si es una
    // foto de cámara (EXIF), cámara, objetivo, exposición y fecha. Vacío si no es una imagen.
    Q_INVOKABLE static QVariantMap imageInfo(const QString &path);
    Q_INVOKABLE static bool exists(const QString &path) { return QFileInfo::exists(path); }
    static QVariantMap parseExif(const QByteArray &jpeg);   // pruebas
    static QStringList tagsOf(const QString &path);
    static QString kindFor(const QFileInfo &fi);
signals:
    void operationFailed(const QString &message);
    void pathChanged();
    void filterChanged();
    void historyChanged();
    void countChanged();
    void workChanged();
    void sortChanged();
    void hiddenChanged();
    void undoChanged();
    void landed(const QString &dir, const QStringList &made);      // lo que se ha movido o copiado ya está en su sitio

private:
    void load(const QString &path);
    void refilter();
    QFileInfoList rebuild();        // m_all filtrado y ordenado
    void apply(bool whole);         // lo pone en m_items, fila a fila si es la misma carpeta
    void applySort(const QString &key, bool desc, bool groups);
    QString sectionOf(const QFileInfo &fi) const;
    QString m_sort = QStringLiteral("nombre");
    bool m_hidden = false, m_desc = false, m_groups = false, m_keepSort = false;
    QString m_path, m_filter, m_tagFilter;
    QString m_appliedTag;   // filtro de etiqueta con el que se cargó la lista (para no recargar si no cambia nada)
    bool m_available = false;
    QFileInfoList m_all, m_items;
    QStringList m_history;
    int m_hpos = -1;
    // Cambios en la carpeta abierta por inotify (antes el escritorio y la papelera del Dock se sondeaban cada 4-5 s)
    QFileSystemWatcher m_watch;
    QTimer m_settle;
};
