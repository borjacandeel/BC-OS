#pragma once
#include <QObject>
#include <QString>

class AppConfig : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString language READ language CONSTANT)
    Q_PROPERTY(bool reducedMotion READ reducedMotion CONSTANT)
    Q_PROPERTY(QString fixedTime READ fixedTime CONSTANT)
    Q_PROPERTY(bool splash READ splash CONSTANT)
    Q_PROPERTY(QString demo READ demo CONSTANT)
    Q_PROPERTY(QString openArg READ openArg CONSTANT)
    Q_PROPERTY(QString accent READ accent NOTIFY accentChanged)
    // Se está usando el teclado para moverse (Tab): los controles enseñan su marco. Un clic lo apaga
    Q_PROPERTY(bool keyboardNav READ keyboardNav NOTIFY keyboardNavChanged)
    // Sesión «BC clásico» (escritorio anterior a Golden Gate), elegible en el login: BC_CLASSIC=1
    Q_PROPERTY(bool classic READ classic CONSTANT)
public:
    bool keyboardNav() const { return m_keyboardNav; }
    bool eventFilter(QObject *o, QEvent *e) override;
    bool classic() const { return qEnvironmentVariableIntValue("BC_CLASSIC") == 1; }
    AppConfig(QString language, bool reducedMotion, QString fixedTime, QObject *parent = nullptr, bool splash = false);
    QString language() const { return m_language; }
    bool reducedMotion() const { return m_reducedMotion; }
    QString fixedTime() const { return m_fixedTime; }
    bool splash() const { return m_splash; }
    // Solo para capturas de prueba: BC_DEMO=lock|menu|power.
    QString accent() const { return m_accent; }
    Q_INVOKABLE void setAccent(const QString &c);
    QString openArg() const { return m_openArg; }
    void setOpenArg(const QString &a) { m_openArg = a; }
    QString demo() const { return qEnvironmentVariable("BC_DEMO"); }
    // Panel Abrir/Guardar (--app chooser): escribe lo elegido en la salida estándar para el portal y termina
    // (0 = aceptado, 1 = cancelado)
    Q_INVOKABLE void finish(const QStringList &lines, bool accepted);

signals:
    void keyboardNavChanged();
    void accentChanged();

private:
    bool m_keyboardNav = false;
    QString m_language;
    bool m_reducedMotion;
    QString m_fixedTime;
    bool m_splash;
    QString m_openArg;
    QString m_accent = "#2F7BF5";
};
