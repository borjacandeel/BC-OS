#pragma once
#include <QObject>
#include <QList>
#include <QStringList>

class QQmlEngine;
class QQmlComponent;
class QLocalServer;
class QLocalSocket;

// Apertura rápida de las apps de BC. El panel mantiene UN proceso «en espera» (bc-shell --espera <socket>) con Qt, los
// objetos y los componentes ya cargados, pero sin ventana. Al abrir una app se le dice cuál y solo le queda crear la
// ventana; el panel prepara otro para la siguiente. Cada app sigue siendo su propio proceso (con su PID, su app_id y su
// servicio D-Bus), así que si una falla no arrastra a las demás.

// Lado del proceso en espera
class Espera : public QObject {
public:
    explicit Espera(QQmlEngine *engine) : m_engine(engine) {}
    ~Espera() override;
    // Prepara los componentes, avisa al panel y espera la orden. false = el panel se ha cerrado o ya no hace falta
    bool wait(const QString &socket, const QString &lang, bool reduced);
    QString app() const { return m_app; }
    QString open() const { return m_open; }
private:
    void warm();
    QQmlEngine *m_engine;
    QList<QQmlComponent *> m_parts;
    QString m_app, m_open;
};

// Lado del panel
class AppPool : public QObject {
    Q_OBJECT
public:
    static AppPool *instance();
    void start();                                                   // solo en el panel de verdad (no en pruebas ni capturas)
    // PID del proceso que abrirá la app, o 0 si no había ninguno preparado (se abre como siempre)
    qint64 open(const QString &app, const QString &arg);
    // «bc-shell --app X [--open Y]» → {X, Y}; vacío si la orden es otra cosa
    static QStringList parse(const QStringList &command);
    static bool enoughMemory(const QByteArray &meminfo);            // con menos de 3 GB no se reserva memoria para esto
private:
    explicit AppPool(QObject *parent = nullptr) : QObject(parent) {}
    void spawn();
    QLocalServer *m_server = nullptr;
    QLocalSocket *m_ready = nullptr;
    qint64 m_pid = 0;
    int m_fails = 0;
};
