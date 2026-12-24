#pragma once
#include "agenda.h"
#include "davclient.h"

class IcalComp;

// Sincroniza las cuentas de internet con el calendario y los recordatorios de este equipo. Corre en «bc-cuentas», un
// programa sin ventanas que solo vive lo que dura la sincronización.
//   cuentas.json          [{id, type, name, user, server, home, calendars, reminders}]  (la contraseña, en el llavero)
//   cuentas-estado.json   [{id, last, error}]
class CalSync {
public:
    explicit CalSync(const QString &dir = QString());
    bool all(const QString &only = QString());                    // false: alguna cuenta ha fallado
    // Comprueba los datos y busca dónde están los calendarios. Devuelve {ok, home, name, error}
    QVariantMap discover(const QVariantMap &account, const QString &secret);
    QVariantMap addAccount(const QVariantMap &account, const QString &secret);
    QString changeSecret(const QString &id, const QString &secret);   // vacío: bien
    bool removeAccount(const QString &id);
    QVariantMap nextcloudLogin(const QString &server, const std::function<void(const QString &)> &open);
    QVariantMap googleLogin(const std::function<void(const QString &)> &open);
    static QVariantMap googleClient();                            // {id, secret} si BC OS tiene el suyo registrado
    // Las pruebas usan un archivo en vez del llavero (BC_CLAVES)
    static QString secret(const QString &id, QString *error = nullptr);
    static bool saveSecret(const QString &id, const QString &label, const QString &v, QString *error = nullptr);
    static bool dropSecret(const QString &id);
private:
    struct Kind { QString comp, ref; JsonStore *items, *cols; QStringList fields; };
    QString m_dir;
    Agenda m_ag;
    Reminders m_re;
    JsonStore m_acc, m_state;
    DavClient m_dav;
    QString m_err;
    Kind kind(bool todo);
    QString login(const QVariantMap &acc);
    bool collections(const QVariantMap &acc, QVariantList &cal, QVariantList &todo);
    void merge(const Kind &k, const QString &account, const QVariantList &remote);
    void pushCollections(const Kind &k, const QVariantMap &acc);
    bool items(const Kind &k, const QVariantMap &col);
    void push(const Kind &k, const QVariantMap &col);
    bool pull(const Kind &k, const QVariantMap &col);
    bool subscription(const QVariantMap &acc);
    IcalComp raw(const QVariantMap &col, const QString &href, const QString &etag, QString *fresh);
    QString rawFile(const QString &col, const QString &href) const;
    void state(const QString &id, const QString &error);
};
