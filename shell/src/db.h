#pragma once
#include <QHash>
#include <QString>
#include <QVariant>
#include <functional>

// SQLite, cargada solo cuando hace falta (los programas que no la usan no pagan nada por ella). Una conexión por hilo.
class Db {
public:
    class Row {
    public:
        qint64 n(int i) const; QString s(int i) const; QByteArray b(int i) const; bool null(int i) const;
    private:
        friend class Db; void *st = nullptr;
    };
    explicit Db(const QString &file, bool readOnly = false);
    ~Db();
    bool ok() const { return m_db; }
    bool run(const char *sql, const QVariantList &args = {});                                  // sin resultado
    bool each(const QByteArray &sql, const QVariantList &args, const std::function<void(const Row &)> &on);
    qint64 number(const char *sql, const QVariantList &args = {}, qint64 none = 0);
    QString text(const char *sql, const QVariantList &args = {});
    bool script(const char *sql);
    qint64 last() const; int changes() const; QString error() const;
    // Todo o nada; si el bloque devuelve false, se deshace
    bool whole(const std::function<bool()> &f);
private:
    void *m_db = nullptr; int m_deep = 0; QHash<QByteArray, void *> m_ready;
    void *prepare(const QByteArray &sql, const QVariantList &args);
};
