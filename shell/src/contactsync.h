#pragma once
#include "agenda.h"
#include "davclient.h"

struct IcalComp;

// Contactos de las cuentas de internet (CardDAV). Lo llama CalSync cuando ya ha entrado en la cuenta.
//   contactos.json   [{id, book, uid, name, first, last, …}]  (los campos, en vcard.h; «dirty» y «dead», como en el calendario)
//   libretas.json    [{id, account, name, url, ro, tag, seen}]  (la libreta de este equipo no tiene «account» y no está en la lista)
class ContactSync {
public:
    ContactSync(const QString &dir, DavClient &dav);
    QString run(const QVariantMap &account, JsonStore *accounts);       // error, o vacío
    void forget(const QString &account);
    static QString keepPhoto(const QString &dir, const QByteArray &data);   // la guarda a 512 px como mucho y da su nombre
private:
    QString m_dir; DavClient &m_dav; JsonStore m_items, m_books; QString m_err; QUrl m_home;
    QString why(const DavClient::Reply &r) const;
    QString find(const QVariantMap &acc);
    bool books(const QString &home, QVariantList &out);
    void merge(const QString &account, const QVariantList &remote);
    void drop(const std::function<bool(const QVariantMap &)> &which);
    bool sync(const QVariantMap &book);
    void push(const QVariantMap &book);
    bool pull(const QVariantMap &book);
    QVariantMap take(const IcalComp &c);
    QString rawFile(const QString &book, const QString &href) const;
};
