#pragma once
#include <QDateTime>
#include <QFile>
#include <QHash>
#include <QHostAddress>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QSslConfiguration>
#include <QTcpServer>
#include <QTimer>
#include <QVariantList>
#include <functional>

class QNetworkAccessManager; class QNetworkReply; class QUdpSocket; class QSslSocket;

// Envío cercano (como AirDrop) por la red local. Habla el protocolo abierto LocalSend v2: funciona entre equipos BC OS y
// con la app LocalSend de iPhone, Android, Windows y macOS. Cifrado TLS con certificado propio; la huella del certificado
// anunciada se comprueba al enviar. Nunca se guarda nada sin que el usuario pulse «Aceptar».
class NearbyShare : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)      // [{id, name, type, ip}]
    Q_PROPERTY(QVariantMap offer READ offer NOTIFY offerChanged)             // petición de entrada: {name, type, count, size, files, preview}
    Q_PROPERTY(QVariantMap incoming READ incoming NOTIFY transferChanged)    // {name, count, progress, state: recibiendo|hecho|error}
    Q_PROPERTY(QVariantMap outgoing READ outgoing NOTIFY transferChanged)    // {id, progress, state: esperando|enviando|hecho|rechazado|error, message}
    Q_PROPERTY(QString alias READ alias NOTIFY devicesChanged)
public:
    static constexpr quint16 Port = 53317;
    explicit NearbyShare(QObject *parent = nullptr, const QString &confDir = QString(), const QString &saveDir = QString(), quint16 port = 0);
    ~NearbyShare() override;
    QVariantList devices() const;
    QVariantMap offer() const { return m_offer; }
    QVariantMap incoming() const { return m_in; }
    QVariantMap outgoing() const { return m_out; }
    QString alias() const { return m_alias; }
    QString fingerprint() const { return m_print; }
    quint16 port() const;
    // Visible en la red (recibir). Con el buscador abierto el servicio también escucha, pero rechaza las peticiones.
    Q_INVOKABLE void setReceiving(bool on, const QString &alias);
    Q_INVOKABLE void startSearch();
    Q_INVOKABLE void stopSearch();
    Q_INVOKABLE void send(const QString &deviceId, const QStringList &paths);
    Q_INVOKABLE void cancelSend();
    Q_INVOKABLE void clearSend();
    Q_INVOKABLE void answer(bool accept);
    Q_INVOKABLE void cancelReceive();
    Q_INVOKABLE void dismiss();
    Q_INVOKABLE static QVariantMap describe(const QStringList &paths);       // {count, size, title}
    void addDevice(const QJsonObject &info, const QHostAddress &ip);         // también para pruebas

    static QString safeName(const QString &name);                            // ruta relativa sin «..», absolutas ni ocultos
    static QString freePath(const QString &path);                            // «foto.jpg» → «foto 2.jpg» si ya existe
signals:
    void devicesChanged();
    void offerChanged();
    void transferChanged();
    void received(const QStringList &paths, const QString &from);
private:
    friend class NearbyHttp;
    friend class NearbyServer;
    struct Device { QString id, name, type, protocol; QHostAddress ip; quint16 port; qint64 seen; };
    struct InFile { QString id, token, name; qint64 size = 0, got = 0; bool done = false; };
    struct OutFile { QString id, path, name, type; qint64 size; };
    QJsonObject info(bool announce, bool udp) const;
    bool ensureCert();
    void listenTcp();
    void refresh();                                                          // abre o cierra según haga falta
    void announce(bool ask);
    void onDatagram();
    void setOut(const QString &state, double p = 0, const QString &msg = QString());
    void setIn(const QString &state);
    void uploadNext();
    QNetworkReply *post(const Device &d, const QString &path, const QByteArray &body, QIODevice *file = nullptr, const QString &type = QStringLiteral("application/json"));
    // Peticiones del servidor
    void offerFrom(const QJsonObject &body, const QHostAddress &ip, std::function<void(int, QJsonObject)> reply);
    InFile *fileFor(const QString &session, const QString &file, const QString &token, const QHostAddress &ip);
    void fileDone(InFile *f, const QString &savedAt, bool ok);

    QTcpServer *m_tcp = nullptr; QUdpSocket *m_udp = nullptr; QNetworkAccessManager *m_net = nullptr;
    QSslConfiguration m_ssl; QString m_conf, m_save, m_alias, m_print; quint16 m_port;
    bool m_receiving = false, m_searching = false;
    QHash<QString, Device> m_dev; QTimer m_beat;
    // Entrada
    QVariantMap m_offer, m_in; std::function<void(int, QJsonObject)> m_reply; QTimer m_offerT, m_inT;
    QString m_session; QHostAddress m_peer; QHash<QString, InFile> m_files; qint64 m_inSize = 0, m_shown = 0; QStringList m_saved;
    // Salida
    QVariantMap m_out; Device m_to; QList<OutFile> m_queue; QHash<QString, QString> m_tokens; QString m_outSession; qint64 m_outSize = 0, m_outDone = 0; QPointer<QNetworkReply> m_reply1;
};
