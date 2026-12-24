#pragma once
#include <QByteArray>
#include <QString>

// Códigos de verificación (TOTP, RFC 6238): los seis números que cambian cada treinta segundos
struct Otp {
    QByteArray secret;                 // ya descodificado
    QString issuer, account, algorithm = QStringLiteral("SHA1");
    int digits = 6, period = 30;
    bool ok() const { return !secret.isEmpty(); }
    QString code(qint64 epochSeconds) const;
    QString url() const;               // otpauth://totp/…
    // Una dirección otpauth:// o la clave a mano (con espacios, guiones, minúsculas…). Sin secreto si no vale
    static Otp parse(const QString &text);
    static QByteArray base32(const QString &text, bool *ok = nullptr);
    static QString toBase32(const QByteArray &data);
};
