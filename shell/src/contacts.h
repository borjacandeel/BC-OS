#pragma once
#include <QHash>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>
#include <functional>

class JsonStore;

// Contactos: la gente de este equipo y la de las cuentas de internet (los sube y los baja «bc-cuentas sincroniza»).
//   contactos.json          [{id, book, uid, name, first, last, …}]  (campos, en vcard.h; «group» son las listas)
//   libretas.json           [{id, account, name, url, ro}]
//   contactos-ajustes.json  [{id: "ajustes", me, order: apellido|nombre, book}]
class Contacts : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)                 // lo justo para la lista: {id, name, first, last, letter, sub, photo, mail, phone, book, company, find, uid}
    Q_PROPERTY(QVariantList groups READ groups NOTIFY changed)               // {id, name, book, ro, uids}
    Q_PROPERTY(QVariantList books READ books NOTIFY changed)                 // {id, name, account, ro}; "" es la de este equipo
    Q_PROPERTY(QString me READ me NOTIFY changed)
    Q_PROPERTY(QString order READ order WRITE setOrder NOTIFY changed)
    Q_PROPERTY(QString book READ book WRITE setBook NOTIFY changed)          // dónde se guardan los nuevos
    Q_PROPERTY(int rev READ rev NOTIFY changed)
    Q_PROPERTY(bool undoable READ undoable NOTIFY undoChanged)
public:
    explicit Contacts(QObject *parent = nullptr, const QString &dir = QString());
    QVariantList items() const { return m_rows; }
    QVariantList groups() const { return m_groups; }
    QVariantList books() const { return m_shown; }
    QString me() const; QString order() const; QString book() const;
    void setOrder(const QString &v); void setBook(const QString &v);
    int rev() const { return m_rev; }
    bool undoable() const { return !m_last.isEmpty(); }
    Q_INVOKABLE QVariantMap get(const QString &id) const;                    // la ficha entera, con «photo» como ruta y «ro»
    Q_INVOKABLE QString save(const QVariantMap &m);                          // sin id: nueva. Devuelve el id
    Q_INVOKABLE void remove(const QStringList &ids);
    Q_INVOKABLE void undo();
    Q_INVOKABLE void setMe(const QString &id);
    Q_INVOKABLE QString newGroup(const QString &name, const QString &book);
    Q_INVOKABLE void renameGroup(const QString &id, const QString &name);
    Q_INVOKABLE void addTo(const QString &group, const QStringList &ids);
    Q_INVOKABLE void takeFrom(const QString &group, const QStringList &ids);
    Q_INVOKABLE QString photoFrom(const QString &path) const;                // la recorta en cuadrado y da su ruta
    Q_INVOKABLE QVariantMap bring(const QString &path);                      // importar un .vcf: {added, updated}
    Q_INVOKABLE bool take(const QStringList &ids, const QString &path) const;   // exportar
    Q_INVOKABLE QString card(const QString &id) const;                       // tarjeta corta para un código QR
    Q_INVOKABLE QVariantList repeated() const;                               // [[ids…]…]
    Q_INVOKABLE QString unite(const QStringList &ids);                       // junta las repetidas en la primera
    Q_INVOKABLE QVariantMap who(const QString &mailOrPhone) const;           // {id, name, photo}
    Q_INVOKABLE QVariantList birthdays(const QString &from, int days) const; // [{id, name, date, age}]
    Q_INVOKABLE static QString fold(const QString &t);
    Q_INVOKABLE void choose(const QString &token);                           // elegir una foto o un .vcf → chosen
    Q_INVOKABLE static void copy(const QString &text);
    static QString phoneKey(const QString &t);
signals:
    void changed();
    void undoChanged();
    void chosen(const QString &token, const QString &path);
private:
    QString m_dir; JsonStore *m_it, *m_bk, *m_set; QVariantList m_rows, m_groups, m_shown, m_last; int m_rev = 0; QHash<QString, QString> m_index;   // correo o teléfono → id
    void rebuild(); QVariantMap raw(const QString &id) const; bool remote(const QString &book) const; bool readOnly(const QString &book) const; QVariant set(const QString &k) const; void put(const QString &k, const QVariant &v);
    QString photoPath(const QString &name) const; void write(const std::function<bool(QVariantList &)> &f); void mark(QVariantMap &m, const QStringList &f) const;
};
