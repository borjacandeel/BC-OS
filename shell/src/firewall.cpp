#include "firewall.h"
#include "proc.h"
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>

static QString helper() { return qEnvironmentVariable("BC_CORTAFUEGOS", "/usr/lib/bc/bc-cortafuegos"); }
static QString confPath() { return qEnvironmentVariable("BC_CORTAFUEGOS_CONF", "/etc/bc/cortafuegos.conf"); }

Firewall::Firewall(QObject *parent) : QObject(parent) { refresh(); }
bool Firewall::available() const { return QFileInfo::exists(helper()); }
void Firewall::parse(const QString &conf) {
    m_on = true; m_block = m_stealth = false; m_services = QStringList{"ssh", "envio", "red"}; m_ports.clear();
    for (const QString &l : conf.split('\n')) {
        const QString k = l.section('=', 0, 0).trimmed(), v = l.section('=', 1).trimmed();
        if (k == "activo") m_on = v != "0"; else if (k == "bloquear") m_block = v == "1"; else if (k == "oculto") m_stealth = v == "1";
        else if (k == "servicios") m_services = v.split(' ', Qt::SkipEmptyParts); else if (k == "puertos") m_ports = v.split(' ', Qt::SkipEmptyParts);
    }
}
void Firewall::refresh() {
    QFile f(confPath());
    parse(f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString());
    // El de BC OS lleva su marca o es el que trae la imagen; si no, lo ha escrito el usuario
    QFile n(qEnvironmentVariable("BC_NFTABLES", "/etc/nftables.conf"));
    if (n.open(QIODevice::ReadOnly)) { const QByteArray t = n.readAll(); m_custom = !t.contains("BC OS: cortafuegos") && !t.contains("tcp dport 22 ct state new limit rate 10/minute accept"); }
    emit changed();
}
void Firewall::apply() {
    m_busy = true; emit changed();
    QStringList a{helper(), "aplicar", m_on ? "1" : "0", m_block ? "1" : "0", m_stealth ? "1" : "0", m_services.join(' '), m_ports.join(' ')};
    const QString run = qEnvironmentVariable("BC_CORTAFUEGOS_COMO", "pkexec");
    // Si no se autoriza, vuelve a lo que hay de verdad
    Proc::run(this, run, a, [this](int, const QString &, const QString &) { m_busy = false; refresh(); }, 180000);
}
void Firewall::set(const QString &k, const QVariant &v) {
    if (m_busy) return;
    if (k == "on") m_on = v.toBool(); else if (k == "blockAll") m_block = v.toBool(); else if (k == "stealth") m_stealth = v.toBool(); else return;
    apply();
}
void Firewall::setService(const QString &id, bool on) {
    if (m_busy || m_services.contains(id) == on) return;
    if (on) m_services << id; else m_services.removeAll(id);
    apply();
}
bool Firewall::addPort(const QString &p, const QString &proto) {
    static const QRegularExpression re("^(\\d{1,5})(-(\\d{1,5}))?$");
    const auto m = re.match(p.trimmed());
    if (m_busy || !m.hasMatch() || (proto != "tcp" && proto != "udp")) return false;
    const int a = m.captured(1).toInt(), b = m.captured(3).isEmpty() ? a : m.captured(3).toInt();
    if (a < 1 || b > 65535 || a > b) return false;
    const QString e = p.trimmed() + "/" + proto;
    if (!m_ports.contains(e)) { m_ports << e; apply(); }
    return true;
}
void Firewall::removePort(const QString &e) { if (!m_busy && m_ports.removeAll(e)) apply(); }
