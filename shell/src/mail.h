#pragma once
#include "mailstore.h"
#include <QAbstractListModel>
#include <QFileSystemWatcher>
#include <QProcess>
#include <QTimer>
#include <memory>

class JsonStore;
class QLocalServer;
class QQuickTextDocument;

// La lista de mensajes o conversaciones. Solo se leen de la base las filas que se ven; al cambiar algo, cada fila se mueve a su sitio.
class MailList : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
public:
    enum Role { Key = Qt::UserRole + 1, Id, Row };
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : int(m_l.size()); }
    int count() const { return int(m_l.size()); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override { return {{Key, "key"}, {Id, "mid"}, {Row, "r"}}; }
    void set(const QList<MailThread> &l, bool group, bool reset);
    std::function<void(const QList<MailThread> &, QHash<qint64, QVariantMap> &)> details;        // lo que se enseña de esas filas
    const QList<MailThread> &rows() const { return m_l; }
    Q_INVOKABLE int indexOf(double key) const;
    Q_INVOKABLE QVariantMap at(int i) const;                                  // {key, id, …}
    void touch();                                                              // releer los detalles
signals:
    void countChanged();
private:
    QList<MailThread> m_l; bool m_group = true; mutable QHash<qint64, QVariantMap> m_known;
    qint64 key(const MailThread &t) const { return m_group ? t.thread : t.id; }
};

// Correo (la app). Lee de la base local y pide lo demás a «bc-cuentas correo», que es quien habla con los servidores.
class Mail : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList accounts READ accounts NOTIFY boxesChanged)        // [{id, name, address, type, error, busy, sender, boxes: [{id, name, use, unseen, depth, path}]}]
    Q_PROPERTY(QVariantMap totals READ totals NOTIFY boxesChanged)             // sin leer (o cuántos) de los buzones inteligentes
    Q_PROPERTY(MailList *list READ list CONSTANT)
    Q_PROPERTY(QString box READ box NOTIFY boxChanged)
    Q_PROPERTY(int unread READ unread NOTIFY boxesChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString progress READ progress NOTIFY busyChanged)
    Q_PROPERTY(bool onlyUnread READ onlyUnread WRITE setOnlyUnread NOTIFY boxChanged)
    Q_PROPERTY(bool threaded READ threaded WRITE setThreaded NOTIFY boxChanged)
    Q_PROPERTY(QString query READ query NOTIFY boxChanged)
    Q_PROPERTY(bool searching READ searching NOTIFY busyChanged)               // buscando también en el servidor
    Q_PROPERTY(QString undoable READ undoable NOTIFY undoChanged)              // qué se desharía («Archivar»…); vacío: nada
    Q_PROPERTY(QStringList vips READ vips NOTIFY vipsChanged)
    Q_PROPERTY(QVariantMap outgoing READ outgoing NOTIFY outgoingChanged)      // {id, subject, state: espera|saliendo|error, error, until}
public:
    explicit Mail(QObject *parent = nullptr);
    ~Mail() override;
    QVariantList accounts() const { return m_accounts; } QVariantMap totals() const { return m_totals; } MailList *list() { return &m_list; } QString box() const { return m_box; } int unread() const { return m_unread; }
    bool busy() const { return !m_busy.isEmpty(); } QString progress() const { return m_progress; } bool searching() const { return m_searching > 0; } bool onlyUnread() const { return m_only; } void setOnlyUnread(bool o); bool threaded() const { return m_group; } void setThreaded(bool t); QString query() const { return m_query; } QString undoable() const { return m_undo.isEmpty() ? QString() : m_undo.last().label; } QStringList vips() const { return m_vips; } QVariantMap outgoing() const { return m_outgoing; }
    Q_INVOKABLE bool claim(const QString &arg);                                // una sola app de correo: si ya hay otra abierta, se le pasa el encargo y esta se va
    Q_INVOKABLE static QString scratch() { return folder(); }                  // lo pegado o arrastrado mientras se escribe
    Q_INVOKABLE static QVariantMap mailto(const QString &url);                 // mailto:… → {to, cc, bcc, subject, html}
    Q_INVOKABLE void start();                                                  // la app se abre
    Q_INVOKABLE void open(const QString &box);                                 // entrada | vip | marcados | hoy | sinleer | borradores | enviados | noDeseado | papelera | archivo | salida | b:<id> | c:<n> (color)
    Q_INVOKABLE void search(const QString &text, bool everywhere = false);
    Q_INVOKABLE void more();                                                   // se ha llegado al final: traer los antiguos
    Q_INVOKABLE void check();
    Q_INVOKABLE QString title(const QString &box) const;
    Q_INVOKABLE QVariantList conversation(double thread, double id);           // ids, de la más antigua a la más nueva
    Q_INVOKABLE QVariantMap message(double id);
    Q_INVOKABLE void want(double id);
    // Lo que se hace con los mensajes; ids de mensajes o, con conversaciones, los de la lista
    Q_INVOKABLE QVariantList members(const QVariantList &keys);                // de las filas elegidas a sus mensajes en este buzón
    Q_INVOKABLE void setSeen(const QVariantList &ids, bool seen); Q_INVOKABLE void flag(const QVariantList &ids, int color);      // −1: quitar; 0–6: rojo, naranja, amarillo, verde, azul, morado, gris
    Q_INVOKABLE void archive(const QVariantList &ids); Q_INVOKABLE void trash(const QVariantList &ids); Q_INVOKABLE void junk(const QVariantList &ids, bool yes); Q_INVOKABLE void move(const QVariantList &ids, double box); Q_INVOKABLE void erase(const QVariantList &ids);
    Q_INVOKABLE void seenAll(const QString &box); Q_INVOKABLE static void copy(const QString &text);
    Q_INVOKABLE void undo(); Q_INVOKABLE QVariantList targets(const QVariantList &ids);      // buzones a los que se puede mover
    Q_INVOKABLE void emptyBox(const QString &use);
    Q_INVOKABLE void createBox(const QString &account, const QString &name); Q_INVOKABLE void renameBox(double id, const QString &name); Q_INVOKABLE void removeBox(double id);
    Q_INVOKABLE void setVip(const QString &mail, bool on); Q_INVOKABLE bool isVip(const QString &mail) const { return m_vips.contains(mail.toLower()); }
    Q_INVOKABLE QString file(double id, const QString &section, const QString &name, bool forced = false);      // ruta si ya está; si no, la pide (→ fileReady)
    Q_INVOKABLE bool saveFile(const QString &path, const QString &folder); Q_INVOKABLE static QString kindOf(const QString &type, const QString &name);
    Q_INVOKABLE void source(double id);                                        // el mensaje tal cual (→ fileReady con section vacía)
    Q_INVOKABLE void unsubscribe(double id);                                   // → subscribed(false…) o abre un mensaje de baja
    // Escribir
    Q_INVOKABLE QVariantMap reply(double id, const QString &how);              // responder | todos | reenviar | redirigir | editar
    Q_INVOKABLE QVariantList suggest(const QString &text, const QVariantList &skip);
    Q_INVOKABLE static QVariantList parse(const QString &text);                // «Ana <a@b.es>, c@d.es» → [{n, m}]
    Q_INVOKABLE static bool valid(const QString &mail);
    Q_INVOKABLE QString rich(QQuickTextDocument *doc) const;                   // lo escrito, en HTML limpio
    Q_INVOKABLE void saveDraft(const QVariantMap &m); Q_INVOKABLE void dropDraft(double id);
    Q_INVOKABLE void send(const QVariantMap &m); Q_INVOKABLE QVariantMap undoSend(); Q_INVOKABLE void retry(double id);
    Q_INVOKABLE void choose(const QString &token, bool images);                // panel Abrir → chosen(token, rutas)
    Q_INVOKABLE static QStringList clipboardFiles(); Q_INVOKABLE static QString clipboardText();
    Q_INVOKABLE QVariantMap fileInfo(const QString &path) const;
    Q_INVOKABLE void saveAccount(const QString &id, const QVariantMap &c);     // sender, signature
    Q_INVOKABLE void seenNew();                                                // la entrada está a la vista
    static QByteArray cidData(qint64 message, const QByteArray &cid);
signals:
    void chosen(const QString &token, const QStringList &paths);
    void asked(const QString &arg);                                            // otra ventana ha pedido algo (abrir un mensaje, escribir a alguien)
    void boxesChanged(); void boxChanged(); void busyChanged(); void undoChanged(); void vipsChanged(); void outgoingChanged();
    void bodyReady(double id, bool ok, const QString &error); void conversationChanged(); void fileProgress(double id, const QString &section, double done); void fileReady(double id, const QString &section, const QString &path, bool ok);
    void sent(bool ok, const QString &error, const QString &said); void draftSaved(double id, const QString &token); void unsubscribed(bool ok); void refused(const QString &said); void searched();
private:
    struct Was { qint64 id, box; int flags, color; }; struct Undo { QString label; QList<Was> l; };
    std::unique_ptr<MailStore> m_s; JsonStore *m_acc; MailList m_list; QProcess *m_p = nullptr; QLocalServer *m_door = nullptr; QTimer m_late, m_tick; QVariantList m_accounts; QVariantMap m_totals, m_outgoing; QString m_box = "entrada", m_query, m_progress; int m_unread = 0, m_searching = 0, m_q = 0; bool m_only = false, m_group = true, m_started = false, m_everywhere = false; QSet<QString> m_busy; QHash<QString, QString> m_errors; QStringList m_vips, m_mine; QList<Undo> m_undo; QHash<qint64, bool> m_asked;
    void tell(const QVariantMap &c); void heard(const QByteArray &line); void boxes(); void rows(bool reset); QList<qint64> boxIds(const QString &key) const; void look(const QList<MailThread> &l, QHash<qint64, QVariantMap> &out); static QList<qint64> nums(const QVariantList &l); void remember(const QString &label, const QList<qint64> &ids); void changed(const QList<qint64> &ids, bool structure); void moveTo(const QString &label, const QList<qint64> &ids, const std::function<qint64(const MailItem &)> &where); QVariantMap account(const QString &id) const; void outbox(); QByteArray build(const QVariantMap &m, MailOut *out, bool draft); static QString folder();
};
