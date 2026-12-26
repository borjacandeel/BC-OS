#pragma once
#include <QJSValue>
#include <QVariant>

// Lo que llega de QML puede llevar objetos de JavaScript por dentro (QJSValue). Solo se pueden leer en el hilo de la ventana y mientras
// viva quien los hizo: antes de guardarlo o de pasarlo a otro hilo, se convierte en datos corrientes.
inline QVariant plain(const QVariant &v) {
    if (v.metaType() == QMetaType::fromType<QJSValue>()) return plain(v.value<QJSValue>().toVariant());
    if (v.metaType() == QMetaType::fromType<QVariantMap>()) { QVariantMap m = v.toMap(); for (auto i = m.begin(); i != m.end(); ++i) *i = plain(*i); return m; }
    if (v.metaType() == QMetaType::fromType<QVariantList>()) { QVariantList l = v.toList(); for (QVariant &x : l) x = plain(x); return l; }
    return v;
}
