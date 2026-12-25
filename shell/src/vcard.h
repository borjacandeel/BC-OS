#pragma once
#include <QStringList>
#include <QVariantMap>
#include <functional>

struct IcalComp;

// Tarjetas de contacto (vCard 2.1, 3.0 y 4.0) ↔ la ficha que usa Contactos:
//   {uid, name, first, middle, last, prefix, suffix, nick, org, dept, job, company, phones, emails, urls, dates, related, social: [{t, v}],
//    addresses: [{t, street, city, state, zip, country}], bday «2001-12-24» o «--12-24», note, photo (archivo de «fotos»), group, members}
// «t» es una etiqueta conocida (casa, trabajo, movil, iphone, principal, fax-casa, fax-trabajo, buscapersonas, web, aniversario, otro) o el texto que escribió la persona.
namespace VCard {
QList<IcalComp> split(const QByteArray &data);                                             // una o muchas tarjetas en un archivo
QVariantMap read(const IcalComp &c, const std::function<QString(const QByteArray &)> &photo = {}, QString *remote = nullptr);   // photo: guarda la imagen y da su nombre
// Pone los campos cambiados («*», todos) sin tocar lo que no se entiende de la tarjeta original
void apply(IcalComp &c, const QVariantMap &m, const QStringList &fields, const std::function<QByteArray(const QString &)> &photo = {});
QString displayName(const QVariantMap &m);
const QStringList &fields();
}
