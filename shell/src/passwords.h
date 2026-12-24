#pragma once
#include <QHash>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QThreadPool>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

class QNetworkAccessManager;

// Contraseñas y códigos de verificación (app Contraseñas). Todo vive cifrado en el llavero de la sesión: una ficha por cuenta,
// con lo suyo dentro (web, usuario, contraseña, notas, código). Aquí solo está en memoria mientras la app está abierta con la
// contraseña del usuario. BC_CLAVES_DEMO=<json> usa ese archivo en vez del llavero, que entonces no se toca (capturas y pruebas).
class Passwords : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)          // cerrada | abriendo | abierta
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)          // clave | sin-llavero | llavero-cerrado
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)          // sin las contraseñas
    Q_PROPERTY(int rev READ rev NOTIFY changed)
    Q_PROPERTY(QVariantList wifi READ wifi NOTIFY wifiChanged)
    Q_PROPERTY(bool checking READ checking NOTIFY changed)            // mirando si se han filtrado
    Q_PROPERTY(int minutes MEMBER m_minutes NOTIFY changed)           // sin tocar nada, se cierra (0: nunca)
public:
    explicit Passwords(QObject *parent = nullptr);
    ~Passwords() override;
    QString state() const { return m_state; }
    QString error() const { return m_error; }
    QVariantList items() const { return m_rows; }
    int rev() const { return m_rev; }
    QVariantList wifi() const { return m_wifi; }
    bool checking() const { return m_asking > 0; }

    Q_INVOKABLE void unlock(const QString &password);
    Q_INVOKABLE void opened();                                        // ya se ha comprobado de otra manera (huella)
    Q_INVOKABLE void lock();
    Q_INVOKABLE QVariantMap get(const QString &id) const;             // con la contraseña; vacío si está cerrada
    Q_INVOKABLE QString save(const QVariantMap &item);                // sin «id», una nueva; devuelve su id
    Q_INVOKABLE void trash(const QStringList &ids, bool on = true);
    Q_INVOKABLE void erase(const QStringList &ids);
    Q_INVOKABLE QVariantMap code(const QString &id, qint64 now = 0) const;     // { code, left, period }
    Q_INVOKABLE static QVariantMap readCode(const QString &text);              // { ok, url, issuer, account, code }
    Q_INVOKABLE static QString generate(const QString &kind = QStringLiteral("segura"));   // segura | simple | facil
    Q_INVOKABLE static QString weakness(const QString &password);     // vacío: buena · corta | comun | patron | sencilla
    Q_INVOKABLE QStringList twins(const QString &id) const;           // las otras que llevan la misma contraseña
    Q_INVOKABLE static QString host(const QString &site);
    Q_INVOKABLE static QString wifiQr(const QString &ssid, const QString &password, const QString &security, bool hidden = false);
    Q_INVOKABLE void copy(const QString &text, bool secret);          // las secretas no van al historial y se borran solas
    Q_INVOKABLE void checkLeaks();                                    // haveibeenpwned.com: solo salen 5 letras de una huella
    Q_INVOKABLE void loadWifi();
    Q_INVOKABLE void revealWifi(const QString &path);                 // → wifiSecret
    Q_INVOKABLE void scanImage(const QString &path);                  // → scanned
    Q_INVOKABLE void scanScreen();
    Q_INVOKABLE void chooseImage(const QString &title);
    Q_INVOKABLE void chooseImport(const QString &title);              // → imported
    Q_INVOKABLE void importFrom(const QString &path);
    Q_INVOKABLE void importFirefox(const QString &master = QString());
    Q_INVOKABLE static bool hasFirefox();
    Q_INVOKABLE void chooseExport(const QString &title, const QString &name);

    static QList<QStringList> parseCsv(const QString &text);
    static QList<QVariantMap> readCsv(const QString &text);           // Safari, Chrome, Firefox, Bitwarden, 1Password, KeePassXC…
    static QString writeCsv(const QList<QVariantMap> &items);
    static QImage siteIcon(const QString &host);
    int add(const QList<QVariantMap> &items);                         // las que ya están no se repiten; devuelve cuántas nuevas
signals:
    void stateChanged();
    void changed();
    void wifiChanged();
    void failed(const QString &reason);                               // no se ha podido guardar
    void wifiSecret(const QString &path, const QString &password, bool ok);
    void scanned(const QString &url, const QString &error);           // vacio | sin-programa | otro
    void imported(int added, int total, const QString &error);        // vacío | maestra | ilegible | sin-nss | sin-nada
    void exported(bool ok);
protected:
    bool eventFilter(QObject *o, QEvent *e) override;
private:
    void setState(const QString &s, const QString &error = QString());
    void load();
    void rebuild();
    void store(const QVariantMap &item, bool gone = false);
    void loadIcons();
    void askLeak(const QString &prefix);
    void shoot(bool hidden);
    void read(const QString &path, std::function<void(const QString &, const QString &)> then);
    void run(std::function<void()> work);                             // en orden, fuera del hilo de la interfaz
    QString m_state = QStringLiteral("cerrada"), m_error, m_demo;
    QHash<QString, QVariantMap> m_all;
    QHash<QString, int> m_leaks;                                      // huella → veces que ha salido
    QVariantList m_rows, m_wifi;
    QTimer m_idle; qint64 m_touch = 0; int m_minutes = 5, m_rev = 0, m_asking = 0, m_turn = 0;
    QStringList m_prefixes; QNetworkAccessManager *m_net = nullptr;
    QThreadPool m_pool;
};

// image://sitio/<dominio>: el icono de la web que ya tiene Firefox
class SiteIconProvider : public QQuickImageProvider {
public:
    SiteIconProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
};
