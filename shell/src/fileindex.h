#pragma once
#include <QByteArray>
#include <QHash>
#include <QList>
#include <QString>
#include <atomic>

// Índice en memoria de los nombres de la carpeta personal, para Spotlight y «Buscar en este equipo». Guarda cada carpeta con
// su fecha: al ponerse al día solo relee las que cambiaron (un stat por carpeta), no el disco entero. No es seguro entre
// hilos: quien lo usa lo hace siempre desde el mismo (en BC OS, uno propio de prioridad baja).
class FileIndex {
public:
    struct Hit { QString path; bool dir = false; };
    explicit FileIndex(const QString &root, int maxDepth = 8, int maxFiles = 400000) : m_root(root.toUtf8()), m_maxDepth(maxDepth), m_maxFiles(maxFiles) {}
    bool refresh();                                          // true si algo cambió
    QList<Hit> search(const QString &text, int max = 12) const;
    void cancel() { m_stop = true; }
    int files() const { return m_files; }
    int folders() const { return m_dirs.size(); }
    static QByteArray fold(const QString &s);                // minúsculas y sin acentos
private:
    struct Dir { qint64 sec = 0, nsec = 0; int depth = 0; QByteArray names, folded; };   // «d»/«f» + nombre, separados por nulos
    static bool list(const QByteArray &path, Dir &d);
    QByteArray m_root;
    int m_maxDepth, m_maxFiles, m_files = 0;
    std::atomic<bool> m_stop{false};
    QHash<QByteArray, Dir> m_dirs;
};
