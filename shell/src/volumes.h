#pragma once
#include "sysbus.h"
#include <QSet>
#include <QVariantList>

// Unidades externas, como en el Finder de macOS: memorias y discos USB, tarjetas, CD/DVD y carpetas compartidas de la
// máquina virtual o de la red. Con UDisks2 (bus del sistema), por avisos. Solo el panel las monta al conectarlas; las
// demás ventanas enseñan la lista. Los discos internos (el de Windows, por ejemplo) no se tocan ni se enseñan.
class Volumes : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY changed)   // [{id, name, path, mounted, kind: usb|tarjeta|cd|red, size, canEject, locked}]
public:
    explicit Volumes(QObject *parent = nullptr);
    QVariantList list();
    static QStringList mountPoints(const QVariant &aay);
    static QVariantList read(const DbusObjects &o, const QByteArray &mountinfo);
    void setAutomount(bool on);                              // solo el panel
    Q_INVOKABLE void open(const QString &id);                // la monta si hace falta; al acabar, opened(ruta)
    Q_INVOKABLE void eject(const QString &id);
    Q_INVOKABLE void unlock(const QString &id, const QString &pass, bool remember, bool show = true, bool ask = true);   // un disco cifrado (LUKS)
    Q_INVOKABLE QString idOf(const QString &path);           // unidad a la que pertenece una ruta («» si a ninguna)
signals:
    void changed();
    void opened(const QString &id, const QString &path);
    void notice(const QString &title, const QString &body);
    void passwordNeeded(const QString &id, const QString &name, bool wrong);   // cifrado y sin contraseña en el llavero, o no era esa
    void denied(const QString &id);                                            // falta permiso (o se ha cancelado): la contraseña del disco no tiene la culpa
    void unlocked(const QString &id);
    void gone(const QString &id);                                              // se ha pedido abrirlo y ya no está
private:
    void begin();
    void refresh();
    void mount(const QString &id, bool crypt, std::function<void(bool)> done, int tries = 0);
    void tellLocked(const QString &id, const QString &name);
    QVariantMap find(const QString &id) const;
    void unmountNext(const QString &drive, QStringList blocks, QStringList crypts, const QString &name);
    ObjectMirror *m_mirror = nullptr;
    QVariantList m_list;
    QString m_want;
    QSet<QString> m_seen, m_leaving;
    bool m_auto = false;
    int m_mounts = -1;
};
