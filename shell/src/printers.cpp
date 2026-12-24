#include "printers.h"
#include "ipp.h"
#include "proc.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QHash>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPdfWriter>
#include <QLocale>
#include <QRegularExpression>
#include <QTextBlock>
#include <QTextDocument>
#include <QTimer>
#include <QUrl>
#include <algorithm>

static QStringList strings(const QVariant &v) { if (!v.isValid()) return {}; if (v.typeId() == QMetaType::QVariantList) { QStringList o; for (const QVariant &x : v.toList()) o << x.toString(); return o; } return {v.toString()}; }
static QList<int> ints(const QVariant &v) { QList<int> o; if (v.typeId() == QMetaType::QVariantList) for (const QVariant &x : v.toList()) o << x.toInt(); else if (v.isValid()) o << v.toInt(); return o; }

Printers::Printers(QObject *parent) : QObject(parent) {}
bool Printers::available() const { return !Ipp::socketPath().isEmpty(); }

void Printers::setWatching(bool on) {
    if (on == (m_watch != 0)) return;
    if (on) { m_watch = startTimer(3000); refresh(); } else { killTimer(m_watch); m_watch = 0; }
    emit changed();
}

// ------------------------------------------------------------------------------------------ Estado
QString Printers::reasonText(const QStringList &reasons, int state) {
    static const QList<QPair<QString, const char *>> known{
        {"media-jam", QT_TR_NOOP("Papel atascado")}, {"media-empty", QT_TR_NOOP("Sin papel")}, {"media-needed", QT_TR_NOOP("Sin papel")},
        {"cover-open", QT_TR_NOOP("Tapa abierta")}, {"door-open", QT_TR_NOOP("Tapa abierta")},
        {"marker-supply-empty", QT_TR_NOOP("Sin tinta")}, {"toner-empty", QT_TR_NOOP("Sin tinta")},
        {"offline", QT_TR_NOOP("Sin conexión")}, {"timed-out", QT_TR_NOOP("Sin conexión")}, {"shutdown", QT_TR_NOOP("Apagada")},
        {"cups-missing-filter", QT_TR_NOOP("Falta el controlador")}, {"cups-insecure-filter", QT_TR_NOOP("Falta el controlador")},
        {"marker-supply-low", QT_TR_NOOP("Queda poca tinta")}, {"toner-low", QT_TR_NOOP("Queda poca tinta")}, {"media-low", QT_TR_NOOP("Queda poco papel")}};
    for (const auto &k : known) for (const QString &r : reasons) if (r.startsWith(k.first)) return tr(k.second);
    if (state == 5) return tr("En pausa");
    if (state == 4) return tr("Imprimiendo…");
    return tr("Lista");
}
QVariantMap Printers::describe(const QVariantMap &p, const QString &def) {
    const QString name = p.value("printer-name").toString(), info = p.value("printer-info").toString();
    const int state = p.value("printer-state").toInt();
    const QStringList names = strings(p.value("marker-names")), colors = strings(p.value("marker-colors"));
    const QList<int> levels = ints(p.value("marker-levels"));
    QVariantList inks;
    for (int i = 0; i < names.size() && i < levels.size(); ++i) {
        if (levels[i] < 0) continue;           // −1/−2/−3: la impresora no lo sabe
        const QString c = colors.value(i).section('#', 1, 1).left(6);
        inks << QVariantMap{{"name", names[i]}, {"level", qMin(100, levels[i])}, {"color", c.size() == 6 ? "#" + c : QStringLiteral("#8E8E93")}};
    }
    QStringList papers;
    for (const QString &m : strings(p.value("media-supported"))) if (!m.startsWith("custom_") && !m.contains("min") && !m.contains("max")) papers << m;
    const QStringList sides = strings(p.value("sides-supported"));
    return {{"name", name}, {"title", info.isEmpty() ? QString(name).replace('_', ' ') : info}, {"model", p.value("printer-make-and-model").toString()}, {"location", p.value("printer-location").toString()},
            {"state", state == 5 ? "parada" : state == 4 ? "imprimiendo" : "lista"}, {"note", reasonText(strings(p.value("printer-state-reasons")), state)}, {"isDefault", name == def},
            {"jobs", p.value("queued-job-count").toInt()}, {"inks", inks}, {"color", p.value("color-supported").toBool()}, {"duplex", sides.contains("two-sided-long-edge")},
            {"papers", papers}, {"paper", p.value("media-default").toString()}, {"uri", p.value("device-uri").toString()}, {"accepting", p.value("printer-is-accepting-jobs", true).toBool()}};
}
void Printers::refresh() {
    if (m_reading || !available()) return;
    m_reading = true;
    const QString user = qEnvironmentVariable("USER");
    QPointer<Printers> me(this);
    QThreadPool::globalInstance()->start([me, user] {
        Ipp::Request a(Ipp::GetPrinters, user);
        a.keywords("requested-attributes", {"printer-name", "printer-info", "printer-make-and-model", "printer-location", "printer-state", "printer-state-reasons", "printer-is-accepting-jobs",
                                            "queued-job-count", "marker-names", "marker-levels", "marker-colors", "color-supported", "sides-supported", "media-supported", "media-default", "device-uri", "printer-type"});
        const Ipp::Response r = Ipp::send(a);
        Ipp::Request d(Ipp::GetDefault, user); d.keyword("requested-attributes", "printer-name");
        const Ipp::Response dr = r.printers.isEmpty() ? Ipp::Response() : Ipp::send(d);
        Ipp::Request j(Ipp::GetJobs, user); j.uri("printer-uri", "ipp://localhost/");
        j.keywords("requested-attributes", {"job-id", "job-name", "job-printer-uri", "job-originating-user-name", "job-state"}); j.keyword("which-jobs", "not-completed");
        const Ipp::Response jr = r.printers.isEmpty() ? Ipp::Response() : Ipp::send(j);
        const QString def = dr.printers.isEmpty() ? QString() : dr.printers.first().value("printer-name").toString();
        QVariantList list, jobs;
        for (const QVariantMap &p : r.printers) list << describe(p, def);
        for (const QVariantMap &x : jr.jobs) {
            const int st = x.value("job-state").toInt();
            jobs << QVariantMap{{"id", x.value("job-id").toInt()}, {"printer", x.value("job-printer-uri").toString().section('/', -1)}, {"title", x.value("job-name").toString()},
                                {"user", x.value("job-originating-user-name").toString()}, {"state", st == 5 ? tr("Imprimiendo…") : st == 4 || st == 6 ? tr("Detenido") : tr("En espera")}};
        }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [me, list, jobs] {
            if (!me) return;
            me->m_reading = false;
            if (list != me->m_list || jobs != me->m_jobs) { me->m_list = list; me->m_jobs = jobs; emit me->changed(); }
        }, Qt::QueuedConnection);
    });
}

// ------------------------------------------------------------------------------------------ Buscar y añadir
QVariantList Printers::parseDevices(const QString &out, const QStringList &known) {
    QVariantList l; QVariantMap cur;
    auto rank = [](const QString &u) { return u.startsWith("dnssd") || u.startsWith("ipps") ? 0 : u.startsWith("ipp") ? 1 : u.startsWith("usb") || u.startsWith("hp:") ? 2 : 3; };
    auto add = [&] {
        const QString u = cur.value("uri").toString(), title = cur.value("info").toString();
        const bool real = u.contains("://") && !u.startsWith("cups-") && !known.contains(u);
        if (real) {
            QString name = title.isEmpty() || title == "Unknown" ? cur.value("make-and-model").toString() : title;
            name.remove(QRegularExpression("\\s*\\((driverless|IPP)[^)]*\\)$"));
            if (name.isEmpty() || name == "Unknown") name = QUrl(u).host();
            QString model = cur.value("make-and-model").toString(); if (model == "Unknown") model.clear();
            const QVariantMap d{{"uri", u}, {"title", name}, {"model", model}, {"location", cur.value("location")}, {"deviceId", cur.value("device-id")}, {"usb", u.startsWith("usb") || u.startsWith("hp:/usb") || QUrl(u).host() == "localhost"}, {"rank", rank(u)}};
            int same = -1;
            for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("title") == name) same = i;     // la misma por varios caminos: el mejor
            if (same < 0) l << d; else if (l[same].toMap().value("rank").toInt() > rank(u)) l[same] = d;
        }
        cur.clear();
    };
    for (const QString &line : out.split('\n')) {
        QString s = line.trimmed();
        if (s.startsWith("Device:")) { add(); s = s.mid(7).trimmed(); }
        const qsizetype e = s.indexOf('=');
        if (e > 0) cur[s.left(e).trimmed()] = s.mid(e + 1).trimmed();
    }
    add();
    std::sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value("title").toString().localeAwareCompare(b.toMap().value("title").toString()) < 0; });
    return l;
}
void Printers::scan() {
    if (m_scanning) return;
    m_scanning = true; m_error.clear(); emit foundChanged();
    Proc::run(this, "lpinfo", {"--timeout", "9", "-l", "-v"}, [this](int code, const QString &out, const QString &) {
        QStringList known;
        for (const QVariant &p : m_list) known << p.toMap().value("uri").toString();
        m_scanning = false;
        m_found = code == 0 ? parseDevices(out, known) : QVariantList();
        if (code == -1) m_error = tr("No se pudo buscar impresoras");
        emit foundChanged();
    }, 30000);
}
QString Printers::queueName(const QString &title, const QStringList &taken) {
    QString n = title.normalized(QString::NormalizationForm_KD);
    n.remove(QRegularExpression("[\\x{0300}-\\x{036f}]"));
    n.replace(QRegularExpression("[^A-Za-z0-9_-]+"), "_"); n.remove(QRegularExpression("^_+|_+$")); n = n.left(100);
    if (n.isEmpty()) n = "Impresora";
    QString out = n; for (int i = 2; taken.contains(out, Qt::CaseInsensitive); ++i) out = n + "_" + QString::number(i);
    return out;
}
QString Printers::bestDriver(const QString &out, const QString &model) {
    // «lpinfo -m» da «ppd Nombre del modelo»: el que más palabras comparte con el modelo, y a igualdad el recomendado
    const auto words = [](const QString &s) { return s.toLower().split(QRegularExpression("[^a-z0-9]+"), Qt::SkipEmptyParts); };
    const QStringList want = words(model);
    QString best; double top = 0;
    for (const QString &l : out.split('\n', Qt::SkipEmptyParts)) {
        const QString ppd = l.section(' ', 0, 0), name = l.section(' ', 1);
        if (ppd == "everywhere" || ppd == "raw") continue;
        const QStringList have = words(name);
        double hit = 0; for (const QString &w : want) if (have.contains(w)) hit += w.contains(QRegularExpression("\\d")) ? 3 : 1;
        if (hit > 0 && name.contains("recommended")) hit += 0.5;
        if (hit > top) { top = hit; best = ppd; }
    }
    return top >= 3 ? best : QString();          // al menos el número de modelo tiene que coincidir
}
void Printers::admin(const QStringList &args, std::function<void(bool, const QString &)> done, int timeoutMs) {
    // Un administrador (grupo wheel) puede con CUPS sin contraseña; si no, se pide con la ventana de autorización
    Proc::run(this, "lpadmin", args, [this, args, done, timeoutMs](int code, const QString &, const QString &err) {
        if (code == 0) { done(true, {}); return; }
        if (!err.contains("Forbidden", Qt::CaseInsensitive) && !err.contains("Unauthorized", Qt::CaseInsensitive) && !err.contains("not authorized", Qt::CaseInsensitive)) { done(false, err.trimmed()); return; }
        Proc::run(this, "pkexec", QStringList{QStandardPaths::findExecutable("lpadmin", {"/usr/sbin", "/usr/bin"})} + args, [done](int c, const QString &, const QString &e) { done(c == 0, e.trimmed()); }, timeoutMs);
    }, timeoutMs);
}
void Printers::finishAdd(const QString &error, const QString &name) {
    m_adding.clear(); m_error = error;
    if (error.isEmpty()) {
        QVariantList left; for (const QVariant &d : m_found) if (d.toMap().value("title").toString() != name) left << d;
        m_found = left;
    }
    emit foundChanged(); refresh();
}
void Printers::install(const QString &queue, const QVariantMap &d, const QString &driver, bool retry) {
    const QString uri = d.value("uri").toString(), title = d.value("title").toString();
    QStringList a{"-p", queue, "-E", "-v", uri, "-D", title, "-m", driver};
    if (!d.value("location").toString().isEmpty()) a << "-L" << d.value("location").toString();
    admin(a, [this, queue, d, driver, retry, title](bool ok, const QString &err) {
        if (ok) { const bool first = m_list.isEmpty(); finishAdd({}, title); if (first) setDefault(queue); emit added(queue);
            // Muchas vienen en Carta de fábrica. En una orden aparte: CUPS lo ignora mientras crea la impresora
            if (QLocale::system().measurementSystem() == QLocale::MetricSystem) admin({"-p", queue, "-o", "PageSize=A4"}, [this](bool, const QString &) { refresh(); });
            return; }
        if (driver == "everywhere" && retry) {        // no entiende IPP: controlador clásico
            const QString model = d.value("model").toString();
            Proc::run(this, "lpinfo", {"-m"}, [this, queue, d, model](int, const QString &out, const QString &) {
                const QString ppd = bestDriver(out, model.isEmpty() ? d.value("title").toString() : model);
                if (ppd.isEmpty()) finishAdd(tr("No hay controlador para «%1». Instala «gutenprint» o «hplip» desde la Tienda y vuelve a añadirla.").arg(d.value("title").toString())); else install(queue, d, ppd, false);
            }, 60000);
            return;
        }
        qWarning().noquote() << "[impresoras]" << err;
        finishAdd(tr("No se pudo añadir «%1»").arg(title));
    }, 60000);
}
void Printers::add(const QVariantMap &d) {
    if (!m_adding.isEmpty() || d.value("uri").toString().isEmpty()) return;
    m_adding = d.value("title").toString(); m_error.clear(); emit foundChanged();
    QStringList taken; for (const QVariant &p : m_list) taken << p.toMap().value("name").toString();
    install(queueName(m_adding, taken), d, "everywhere", true);
}
void Printers::addAddress(const QString &host) {
    QString h = host.trimmed();
    if (h.isEmpty()) return;
    if (!h.contains("://")) {
        static const QRegularExpression ok("^[A-Za-z0-9._:\\[\\]-]+$");
        if (!ok.match(h).hasMatch()) { m_error = tr("Dirección no válida"); emit foundChanged(); return; }
        h = "ipp://" + h + "/ipp/print";
    }
    add({{"uri", h}, {"title", QUrl(h).host()}, {"model", ""}});
}
void Printers::remove(const QString &name) { admin({"-x", name}, [this](bool, const QString &) { refresh(); }); }
void Printers::setDefault(const QString &name) { admin({"-d", name}, [this](bool, const QString &) { refresh(); }); }
void Printers::setPaused(const QString &name, bool paused) {
    Proc::run(this, paused ? "cupsdisable" : "cupsenable", {name}, [this](int, const QString &, const QString &) { refresh(); });
}
void Printers::cancelJob(int id) { Proc::run(this, "cancel", {QString::number(id)}, [this](int, const QString &, const QString &) { refresh(); }); }

// ------------------------------------------------------------------------------------------ Hoja «Imprimir»
static const QStringList kText{"txt", "md", "log", "csv", "json", "xml", "ini", "conf", "sh", "py", "c", "cpp", "h", "js", "qml", "css", "html", "yml", "yaml", "toml"};
bool Printers::canPrint(const QString &path) {
    const QString s = QFileInfo(path).suffix().toLower();
    return s == "pdf" || kText.contains(s) || QImageReader::supportedImageFormats().contains(s.toLatin1());
}
void Printers::setDoc(const QVariantMap &patch) { for (auto i = patch.cbegin(); i != patch.cend(); ++i) m_doc[i.key()] = i.value(); emit docChanged(); }

static QPageSize pageSize(const QString &paper) { return QPageSize(paper == "Letter" ? QPageSize::Letter : paper == "A5" ? QPageSize::A5 : paper == "A3" ? QPageSize::A3 : QPageSize::A4); }
static void textPdf(QPdfWriter &w, const QString &title, const QString &text, bool mono) {
    QFont f(QStringLiteral("Inter")); f.setPointSizeF(11);
    if (mono) { f = QFontDatabase::systemFont(QFontDatabase::FixedFont); f.setPointSizeF(9.5); }
    QTextDocument d; d.setDefaultFont(f); d.setDocumentMargin(0);
    d.setPlainText(text);
    if (!mono && !title.isEmpty()) {            // la primera línea de una nota es su título
        QTextCursor c(&d); c.select(QTextCursor::BlockUnderCursor);
        QTextCharFormat h; h.setFontWeight(QFont::Bold); h.setFontPointSize(18); c.mergeCharFormat(h);
        QTextBlockFormat b; b.setBottomMargin(14); c.mergeBlockFormat(b);
    }
    d.print(&w);
}
void Printers::makePdf(std::function<QString(const QString &)> work, const QString &title) {
    closeDoc();
    m_dir = std::make_unique<QTemporaryDir>();
    if (!m_dir->isValid()) { setDoc({{"error", tr("No se pudo preparar el documento")}}); return; }
    const QString out = m_dir->filePath("documento.pdf"); const int turn = m_turn;
    setDoc({{"title", title}, {"busy", true}, {"pages", 0}, {"page", 0}, {"image", ""}, {"error", ""}});
    QPointer<Printers> me(this);
    QThreadPool::globalInstance()->start([me, work, out, turn] {
        const QString pdf = work(out);          // la ruta del PDF, o vacío si falla
        QMetaObject::invokeMethod(QCoreApplication::instance(), [me, pdf, turn] {
            if (!me || turn != me->m_turn) return;
            if (pdf.isEmpty()) { me->setDoc({{"busy", false}, {"error", tr("No se pudo preparar el documento")}}); return; }
            me->m_pdf = pdf;
            Proc::run(me, "pdfinfo", {pdf}, [me, turn](int, const QString &o, const QString &) {
                if (!me || turn != me->m_turn) return;
                static const QRegularExpression re("^Pages:\\s+(\\d+)", QRegularExpression::MultilineOption);
                me->setDoc({{"busy", false}, {"pages", qMax(1, re.match(o).captured(1).toInt())}});
                me->showPage(1);
            });
        }, Qt::QueuedConnection);
    });
}
void Printers::openFiles(const QStringList &paths, const QString &paper) {
    if (paths.isEmpty()) return;
    const QString title = paths.size() == 1 ? QFileInfo(paths.first()).fileName() : tr("%n documentos", "", int(paths.size()));
    makePdf([paths, paper](const QString &out) -> QString {
        // Un PDF solo se imprime tal cual; lo demás se compone aquí, y si hay varios se unen
        const QString dir = QFileInfo(out).path();
        QStringList parts;
        for (int i = 0; i < paths.size(); ++i) {
            const QString s = QFileInfo(paths[i]).suffix().toLower();
            if (s == "pdf") { parts << paths[i]; continue; }
            const QString part = QString("%1/%2.pdf").arg(dir).arg(i);
            QPdfWriter w(part); w.setPageSize(pageSize(paper)); w.setPageMargins(QMarginsF(12, 12, 12, 12), QPageLayout::Millimeter); w.setTitle(QFileInfo(paths[i]).fileName());
            if (kText.contains(s)) {
                QFile f(paths[i]); if (!f.open(QIODevice::ReadOnly)) continue;
                w.setPageMargins(QMarginsF(18, 18, 18, 18), QPageLayout::Millimeter);
                textPdf(w, {}, QString::fromUtf8(f.read(5000000)), true);
            } else {
                QImageReader r(paths[i]); r.setAutoTransform(true);
                const QImage im = r.read(); if (im.isNull()) continue;
                w.setPageOrientation(im.width() > im.height() ? QPageLayout::Landscape : QPageLayout::Portrait);
                w.setResolution(300);
                QPainter p(&w); const QRect a(0, 0, w.width(), w.height());
                const QSize z = im.size().scaled(a.size(), Qt::KeepAspectRatio);
                p.setRenderHint(QPainter::SmoothPixmapTransform);
                p.drawImage(QRect(QPoint((a.width() - z.width()) / 2, (a.height() - z.height()) / 2), z), im);
            }
            parts << part;
        }
        if (parts.size() < 2) return parts.value(0);
        QProcess u; u.start("pdfunite", parts + QStringList{out});
        return u.waitForFinished(60000) && u.exitCode() == 0 ? out : QString();
    }, title);
}
void Printers::openText(const QString &title, const QString &text, const QString &paper) {
    makePdf([title, text, paper](const QString &out) {
        QPdfWriter w(out); w.setPageSize(pageSize(paper)); w.setPageMargins(QMarginsF(20, 20, 20, 20), QPageLayout::Millimeter); w.setTitle(title);
        textPdf(w, title, text, false);
        return QFileInfo(out).size() > 0 ? out : QString();
    }, title);
}
void Printers::showPage(int n) {
    const int pages = m_doc.value("pages").toInt();
    if (m_pdf.isEmpty() || !m_dir || pages < 1) return;
    n = qBound(1, n, pages);
    const QString base = m_dir->filePath(QString("p%1").arg(n)), png = base + ".png"; const int turn = m_turn;
    setDoc({{"page", n}});
    if (QFile::exists(png)) { setDoc({{"image", QUrl::fromLocalFile(png).toString()}}); return; }
    Proc::run(this, "pdftoppm", {"-f", QString::number(n), "-l", QString::number(n), "-singlefile", "-scale-to", "900", "-png", m_pdf, base}, [this, turn, n, png](int, const QString &, const QString &) {
        if (turn == m_turn && m_doc.value("page").toInt() == n && QFile::exists(png)) setDoc({{"image", QUrl::fromLocalFile(png).toString()}});
    });
}
void Printers::print(const QString &printer, const QVariantMap &o) {
    if (m_pdf.isEmpty()) return;
    QStringList a{"-d", printer, "-t", m_doc.value("title").toString(), "-n", QString::number(qBound(1, o.value("copies", 1).toInt(), 999)), "-o", "fit-to-page"};
    static const QRegularExpression range("^\\d+(-\\d*)?(,\\d+(-\\d*)?)*$");
    const QString pages = o.value("pages").toString().remove(' ');
    if (range.match(pages).hasMatch()) a << "-P" << pages;
    if (o.value("mono").toBool()) a << "-o" << "print-color-mode=monochrome";
    a << "-o" << (o.value("duplex").toBool() ? "sides=two-sided-long-edge" : "sides=one-sided");
    if (!o.value("paper").toString().isEmpty()) a << "-o" << "media=" + o.value("paper").toString();
    a << "--" << m_pdf;
    Proc::run(this, "lp", a, [this](int code, const QString &, const QString &err) {      // lp copia el documento: ya se puede borrar
        if (code != 0) qWarning().noquote() << "[imprimir]" << err.trimmed();
        emit printed(code == 0, code == 0 ? QString() : tr("No se pudo imprimir"));
        refresh();
    });
}
void Printers::savePdf(const QString &title) {
    if (m_pdf.isEmpty()) return;
    const QString name = QFileInfo(m_doc.value("title").toString()).completeBaseName(), pdf = m_pdf;
    const QJsonObject req{{"mode", "save"}, {"title", title}, {"name", (name.isEmpty() ? tr("Documento") : name) + ".pdf"}, {"folder", QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)}};
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, pdf](int code, QProcess::ExitStatus) {
        const QString l = QString::fromUtf8(p->readAllStandardOutput()).section('\n', 0, 0).trimmed(); p->deleteLater();
        if (code != 0 || !l.startsWith("file://")) return;
        const QString to = QUrl(l).toLocalFile();
        QFile::remove(to);
        if (QFile::copy(pdf, to)) emit saved(to); else emit printed(false, tr("No se pudo guardar el PDF"));
    });
    p->start(QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}
void Printers::closeDoc() { ++m_turn; m_pdf.clear(); m_dir.reset(); if (!m_doc.isEmpty()) { m_doc.clear(); emit docChanged(); } }
void Printers::testPage(const QString &name) {
    QTemporaryDir *d = new QTemporaryDir; const QString f = d->filePath("prueba.pdf");
    {
        QPdfWriter w(f); w.setPageSize(QPageSize(QPageSize::A4)); w.setPageMargins(QMarginsF(15, 15, 15, 15), QPageLayout::Millimeter); w.setResolution(300);
        QPainter p(&w); const int W = w.width(); QFont t("Inter"); t.setBold(true); t.setPointSizeF(26); p.setFont(t);
        p.drawText(QRect(0, 0, W, 200), Qt::AlignLeft, tr("Página de prueba")); t.setBold(false); t.setPointSizeF(11); p.setFont(t);
        p.drawText(QRect(0, 210, W, 200), Qt::AlignLeft, "BC OS · " + name);
        const QList<QColor> c{"#00AEEF", "#EC008C", "#FFF200", "#000000", "#FF3B30", "#34C759", "#007AFF"};
        for (int i = 0; i < c.size(); ++i) for (int k = 0; k < 10; ++k) { QColor x = c[i]; x.setAlphaF(1.0 - k * 0.1); p.fillRect(QRect(k * W / 10, 420 + i * 160, W / 10 + 1, 140), x); }
        p.setPen(QPen(Qt::black, 2)); p.drawRect(QRect(0, 0, W - 1, w.height() - 1).adjusted(0, 1600, 0, 0));
        for (int i = 1; i < 40; ++i) { p.setPen(QPen(Qt::black, 1 + i / 8)); p.drawLine(i * W / 40, 1640, i * W / 40, 2200); }
    }
    Proc::run(this, "lp", {"-d", name, "-t", tr("Página de prueba"), "--", f}, [this, d](int, const QString &, const QString &) { delete d; refresh(); });
}
