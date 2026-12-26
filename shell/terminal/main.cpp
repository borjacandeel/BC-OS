// Terminal de BC OS: como el Terminal de macOS. Ventana sin marco con esquinas redondeadas y fondo translúcido
// dibujados por la propia app (funciona igual con sway por software, sin GPU), barra de 32 con semáforo y el título
// «usuario@equipo:carpeta» a la izquierda (medido en macOS 27: docs/escritorio/REFERENCIA-MACOS27.md), paleta clara u oscura según el aspecto del sistema,
// redimensionable desde los bordes y con atajos de macOS (⌃⇧C/V, ⌃N, ⌃W, ⌃+/⌃−).
// El texto lo dibuja QTermWidget con la CPU (QPainter): rápido aunque no haya aceleración 3D.
#include "../src/frontheld.h"
#include <qtermwidget.h>

#include "../src/usablearea.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QScreen>
#include <functional>
#include <QApplication>
#include <QContextMenuEvent>
#include <QDir>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QFontDatabase>
#include <QIcon>
#include <QMenu>
#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QSettings>
#include <QShortcut>
#include <QStandardPaths>
#include <QSysInfo>
#include <QTime>
#include <QTimer>
#include <QVBoxLayout>
#include <QWindow>

namespace {
// Margen transparente para la sombra propia (sway por software no dibuja sombras). Con Hyprland, 0: el compositor ya
// pone sombra y desenfoque a toda la ventana, y el margen se veía como un halo/doble borde alrededor.
static const int kShadow = qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE") && qEnvironmentVariable("BC_COMPOSITOR") != "hyprland" ? 18 : 0;
constexpr int kRadius = 16;      // radio de ventana de macOS 27 (el mismo que Theme.windowRadius)
constexpr int kTitleH = 32;      // barra de título del Terminal de macOS
constexpr int kGrip = 6;
constexpr qreal kOpacity = 0.97;  // casi opaco: se intuye el escritorio sin restar lectura

bool systemDark() {
    QSettings s("BC-OS", "bc-shell");
    const QString a = s.value("aspecto", "dark").toString();
    if (a == "light") return false;
    if (a == "auto") { const int h = QTime::currentTime().hour(); return h < 8 || h >= 20; }
    return true;
}

// Cinco textos: no merece la pena cargar aquí las traducciones de todo el escritorio
QString txt(const char *es, const char *en) {
    static const bool ingles = qEnvironmentVariable("BC_LANG", QSettings("BC-OS", "bc-shell").value("idioma", "es_ES").toString()).startsWith("en");
    return QString::fromUtf8(ingles ? en : es);
}
}

class TitleBar;

class TerminalWindow : public QWidget {
public:
    explicit TerminalWindow(const QString &workdir, QStringList programa = {}) : startDir(workdir) {
        setAttribute(Qt::WA_TranslucentBackground);
        setWindowFlag(Qt::FramelessWindowHint);
        setWindowTitle(QStringLiteral("Terminal"));
        setMouseTracking(true);
        setMinimumSize(360 + 2 * kShadow, 200 + 2 * kShadow);

        term = new QTermWidget(0, this);
        // Paletas propias (BC-Oscuro y BC-Claro: perfil «Básico» del Terminal de macOS)
        for (const QString &d : {QStringLiteral("/usr/share/bc/terminal"), QCoreApplication::applicationDirPath() + "/../share/bc/terminal",
                                 QCoreApplication::applicationDirPath() + "/terminal"})
            if (QFileInfo::exists(d)) QTermWidget::addCustomColorSchemeDir(d);
        // CaskaydiaCove Nerd Font (Cascadia Code con iconos Nerd: git, carpetas…); si falta, DejaVu Sans Mono
        QFont f(QFontDatabase::families().contains(QStringLiteral("CaskaydiaCove Nerd Font")) ? QStringLiteral("CaskaydiaCove Nerd Font")
                                                                                               : QStringLiteral("DejaVu Sans Mono"));
        f.setPointSizeF(11);
        f.setStyleHint(QFont::Monospace);
        term->setTerminalFont(f);
        // QTermWidget pinta su fondo «reemplazando» lo de debajo: se le da la misma translucidez que a la ventana y
        // termina 12 px antes del borde inferior para no tapar las esquinas redondeadas
        term->setTerminalOpacity(kOpacity);
        term->setScrollBarPosition(QTermWidget::NoScrollBar);   // como macOS: sin barra fija
        term->setHistorySize(10000);
        term->setKeyboardCursorShape(QTermWidget::KeyboardCursorShape::BlockCursor);
        term->setBlinkingCursor(true);
        term->setMargin(6);
        term->setTerminalSizeHint(false);
        term->setFlowControlEnabled(false);
        if (!workdir.isEmpty()) term->setWorkingDirectory(workdir);
        QStringList env = QProcess::systemEnvironment();
        env << QStringLiteral("TERM=xterm-256color") << QStringLiteral("COLORTERM=truecolor") << QStringLiteral("TERM_PROGRAM=BC-Terminal");
        term->setEnvironment(env);
        applyAppearance();

        auto *lay = new QVBoxLayout(this);
        lay->setContentsMargins(kShadow + 1, kShadow + kTitleH, kShadow + 1, kShadow + kRadius);
        lay->addWidget(term);

        connect(term, &QTermWidget::finished, this, &QWidget::close);
        green.setSingleShot(true); connect(&green, &QTimer::timeout, this, [this] { greenShown = true; greenAsk({}); });
        connect(term, &QTermWidget::titleChanged, this, [this] { update(); });
        // Cambio de aspecto en caliente (Ajustes ▸ Aspecto escribe el archivo de configuración de BC)
        const QString conf = QSettings("BC-OS", "bc-shell").fileName();
        watcher.addPath(QFileInfo(conf).absolutePath());
        if (QFileInfo::exists(conf)) watcher.addPath(conf);
        connect(&watcher, &QFileSystemWatcher::fileChanged, this, [this, conf] { if (!watcher.files().contains(conf)) watcher.addPath(conf); applyAppearance(); });
        connect(&watcher, &QFileSystemWatcher::directoryChanged, this, [this] { applyAppearance(); });
        auto *minute = new QTimer(this); minute->setInterval(60000);
        connect(minute, &QTimer::timeout, this, [this] { applyAppearance(); });   // «Automático» a las 8:00 y 20:00
        minute->start();

        // Atajos de macOS adaptados (⌘ → Ctrl+Mayús para no chocar con la shell)
        auto sc = [this](const QKeySequence &k, auto fn) { auto *s = new QShortcut(k, this); s->setContext(Qt::WindowShortcut); connect(s, &QShortcut::activated, this, fn); };
        sc(QKeySequence(QStringLiteral("Ctrl+Shift+C")), [this] { term->copyClipboard(); });
        sc(QKeySequence(QStringLiteral("Ctrl+Shift+V")), [this] { term->pasteClipboard(); });
        sc(QKeySequence(QStringLiteral("Ctrl+Shift+N")), [] { QProcess::startDetached(QCoreApplication::applicationFilePath(), {}); });
        sc(QKeySequence(QStringLiteral("Ctrl+Shift+W")), [this] { close(); });
        sc(QKeySequence(QStringLiteral("Ctrl+Shift+K")), [this] { term->clear(); });
        sc(QKeySequence(QStringLiteral("Ctrl++")), [this] { term->zoomIn(); });
        sc(QKeySequence(QStringLiteral("Ctrl+=")), [this] { term->zoomIn(); });
        sc(QKeySequence(QStringLiteral("Ctrl+-")), [this] { term->zoomOut(); });

        // 80×24 como el Terminal de macOS
        const QFontMetrics fm(f);
        resize(fm.horizontalAdvance(QLatin1Char('M')) * 80 + 2 * kShadow + 2 + 12 + 14,
               fm.lineSpacing() * 24 + 2 * kShadow + kTitleH + kRadius + 12);
        // «-e programa …» (opencode, htop, los atajos de teclado): el programa ES la ventana; al acabar, se cierra. Si no está
        // instalado se dice y queda la shell (la ventana desaparecía sin más)
        if (!programa.isEmpty()) {
            const QString p = QStandardPaths::findExecutable(programa.first());
            if (p.isEmpty()) programa = {QStringLiteral("/bin/sh"), QStringLiteral("-c"), QStringLiteral("printf '%s\\n' \"$1\"; exec \"${SHELL:-/bin/sh}\""), QStringLiteral("sh"), txt("No se encuentra «%1».", "“%1” can’t be found.").arg(programa.first())};
            else programa.first() = p;
            term->setShellProgram(programa.takeFirst());
            term->setArgs(programa);
        }
        term->startShellProgram();
        // Los bordes de la ventana también por dentro: el contenido llega hasta el marco y tapaba la mitad de la franja
        term->installEventFilter(this);
        for (QWidget *w : term->findChildren<QWidget *>()) { w->installEventFilter(this); w->setMouseTracking(true); }
        term->setFocus();
    }

    QTermWidget *term = nullptr;

protected:
    bool eventFilter(QObject *o, QEvent *e) override {
        if (e->type() == QEvent::MouseMove || e->type() == QEvent::MouseButtonPress) {
            auto *w = static_cast<QWidget *>(o);
            auto *m = static_cast<QMouseEvent *>(e);
            const Qt::Edges ed = m->type() == QEvent::MouseMove && m->buttons() ? Qt::Edges() : edgesAt(w->mapTo(this, m->position().toPoint()));
            if (ed && m->type() == QEvent::MouseButtonPress && m->button() == Qt::LeftButton && windowHandle()) { windowHandle()->startSystemResize(ed); return true; }
            if (ed && m->type() == QEvent::MouseMove) {
                if (!edgeOver) { edgeOver = w; edgeOld = w->cursor(); }
                w->setCursor(cursorFor(ed));
                return true;
            }
            if (edgeOver && m->type() == QEvent::MouseMove) { edgeOver->setCursor(edgeOld); edgeOver = nullptr; }
        } else if (e->type() == QEvent::Leave && edgeOver == o) { edgeOver->setCursor(edgeOld); edgeOver = nullptr; }
        return QWidget::eventFilter(o, e);
    }
    void paintEvent(QPaintEvent *) override {
        QPainter p(this);
        p.setRenderHint(QPainter::Antialiasing);
        const QRectF r = QRectF(rect()).adjusted(kShadow, kShadow, -kShadow, -kShadow);
        // Sombra suave en capas (sin desenfoque: barata por software)
        if (!isMaximized() && !isFullScreen()) {
            for (int i = kShadow; i > 0; i -= 2) {
                const qreal a = (awake ? 0.10 : 0.06) * (1.0 - qreal(i) / kShadow);
                p.setPen(Qt::NoPen); p.setBrush(QColor(0, 0, 0, int(255 * a * 0.6)));
                p.drawRoundedRect(r.adjusted(-i, -i + 4, i, i + 4), kRadius + i, kRadius + i);
            }
        }
        QPainterPath win; win.addRoundedRect(r, kRadius, kRadius);
        // Fondo translúcido como el perfil «Básico» con transparencia del Terminal de macOS
        p.fillPath(win, dark ? QColor(16, 20, 26, int(255 * kOpacity)) : QColor(255, 255, 255, int(255 * kOpacity)));
        // Barra de título: un poco más clara/oscura que el contenido y separada por una línea fina
        QPainterPath tb; tb.addRoundedRect(QRectF(r.x(), r.y(), r.width(), kTitleH + kRadius), kRadius, kRadius);
        QPainterPath tbClip; tbClip.addRect(QRectF(r.x(), r.y(), r.width(), kTitleH));
        p.fillPath(tb.intersected(tbClip), dark ? QColor(30, 31, 33) : QColor(240, 240, 241));
        p.setPen(QPen(dark ? QColor(255, 255, 255, 20) : QColor(0, 0, 0, 34), 1));
        p.drawLine(QPointF(r.x(), r.y() + kTitleH - 0.5), QPointF(r.right(), r.y() + kTitleH - 0.5));
        // Borde fino de la ventana
        p.setPen(QPen(dark ? QColor(255, 255, 255, 38) : QColor(0, 0, 0, 46), 1));
        p.setBrush(Qt::NoBrush);
        p.drawRoundedRect(r.adjusted(0.5, 0.5, -0.5, -0.5), kRadius, kRadius);
        // Semáforo (14 cada 23, como las demás ventanas) con los símbolos al pasar el puntero
        const QColor cols[3] = {QColor("#FF5F57"), QColor("#FEBC2E"), QColor("#28C840")};
        const bool on = awake || hoverLights;
        for (int i = 0; i < 3; ++i) {
            const QRectF c = light(i);
            p.setPen(QPen(on ? cols[i].darker(115) : (dark ? QColor(80, 80, 82) : QColor(200, 200, 200)), 0.5));
            p.setBrush(on ? cols[i] : (dark ? QColor(74, 74, 76) : QColor(208, 208, 208)));
            p.drawEllipse(c);
            if (hoverLights) {
                p.setPen(QPen(QColor(0, 0, 0, 150), 1.2, Qt::SolidLine, Qt::RoundCap));
                const QPointF m = c.center(); const qreal d = 3.0;
                if (i == 0) { p.drawLine(m + QPointF(-d, -d), m + QPointF(d, d)); p.drawLine(m + QPointF(-d, d), m + QPointF(d, -d)); }
                else if (i == 1) p.drawLine(m + QPointF(-d - 0.6, 0), m + QPointF(d + 0.6, 0));
                else { p.setBrush(QColor(0, 0, 0, 150)); p.setPen(Qt::NoPen);
                       p.drawPolygon(QPolygonF({m + QPointF(-d, -d), m + QPointF(d * 0.7, -d), m + QPointF(-d, d * 0.7)}));
                       p.drawPolygon(QPolygonF({m + QPointF(d, d), m + QPointF(-d * 0.7, d), m + QPointF(d, -d * 0.7)})); }
            }
        }
        // Título a la izquierda, junto al semáforo: «usuario@equipo:carpeta» en negrita atenuada; a la derecha, el tamaño
        const QString shellTitle = term ? term->title() : QString();
        QString t = !shellTitle.isEmpty() && shellTitle != QLatin1String("QTermWidget") ? shellTitle : defaultTitle();
        QFont tf(QStringLiteral("Inter")); tf.setPixelSize(13); tf.setWeight(QFont::Bold);
        QFont sf(tf); sf.setPixelSize(11); sf.setWeight(QFont::DemiBold);
        const QString dims = term ? QStringLiteral("%1×%2").arg(term->screenColumnsCount()).arg(term->screenLinesCount()) : QString();
        const int dimsW = QFontMetrics(sf).horizontalAdvance(dims);
        const qreal tx = light(2).right() + 16;
        const QColor ink = awake ? (dark ? QColor(150, 151, 154) : QColor(96, 96, 100)) : (dark ? QColor(98, 99, 102) : QColor(168, 168, 172));
        p.setFont(tf); p.setPen(ink);
        p.drawText(QRectF(tx, r.y(), qMax(0.0, r.right() - tx - dimsW - 32), kTitleH), Qt::AlignVCenter | Qt::AlignLeft,
                   QFontMetrics(tf).elidedText(t, Qt::ElideMiddle, qMax(0, int(r.right() - tx - dimsW - 32))));
        QColor faint = ink; faint.setAlphaF(0.7);
        p.setFont(sf); p.setPen(faint);
        p.drawText(QRectF(r.right() - dimsW - 14, r.y(), dimsW + 2, kTitleH), Qt::AlignVCenter | Qt::AlignLeft, dims);
    }

    // Botón verde: al dejar el puntero encima, el panel de BC saca el menú para organizar la ventana (como en macOS)
    QTimer green; bool greenOn = false, greenShown = false;
    void greenAsk(QStringList how) {
        const QPointF c = light(2).center() - frameRect().topLeft();
        QProcess::startDetached(QStringLiteral("bc-ctl"), QStringList{"green"} + how + QStringList{QStringLiteral("%1,%2").arg(qRound(c.x())).arg(qRound(c.y()))});
    }
    void greenLeft(const char *how) { green.stop(); if (greenShown) QProcess::startDetached(QStringLiteral("bc-ctl"), {"green", QString::fromLatin1(how)}); greenShown = false; }
    void overGreen(bool on) { if (on == greenOn) return; greenOn = on; if (!on) greenLeft("out"); else if (isActiveWindow()) green.start(700); }
    void mousePressEvent(QMouseEvent *e) override {
        if (light(2).adjusted(-3, -3, 3, 3).contains(e->position())) { greenLeft("off"); if (e->button() == Qt::RightButton) { greenAsk({"menu"}); return; } }
        if (e->button() != Qt::LeftButton) return;
        for (int i = 0; i < 3; ++i) if (light(i).adjusted(-3, -3, 3, 3).contains(e->position())) { lightClicked(i); return; }
        if (const Qt::Edges ed = edgesAt(e->position()); ed && windowHandle()) { windowHandle()->startSystemResize(ed); return; }
        if (titleRect().contains(e->position()) && windowHandle()) windowHandle()->startSystemMove();
    }
    void mouseDoubleClickEvent(QMouseEvent *e) override { if (titleRect().contains(e->position())) toggleZoom(); }
public:
    QPointF greenAt() const { return light(2).center(); }
protected:
    void pointerAt(const QPointF &p) {
        setCursor(cursorFor(edgesAt(p)));
        const bool h = QRectF(light(0).topLeft() - QPointF(4, 4), light(2).bottomRight() + QPointF(4, 4)).contains(p);
        if (h != hoverLights) { hoverLights = h; update(titleRect().toRect()); }
        overGreen(light(2).contains(p));
    }
    void mouseMoveEvent(QMouseEvent *e) override { pointerAt(e->position()); }
    void enterEvent(QEnterEvent *e) override { pointerAt(e->position()); }      // puede llegar de golpe hasta el semáforo, sin ningún movimiento dentro
    void leaveEvent(QEvent *) override { overGreen(false); if (hoverLights) { hoverLights = false; update(); } }
    // La sombra no recibe el puntero: lo que hay detrás se puede pulsar (como «QuickTools::hitRegion» en las demás apps)
    void hits() {
        if (!windowHandle()) return;
        QRegion m;
        if (kShadow && !isMaximized() && !isFullScreen()) {
            const QRect f = frameRect().toRect(); const int out = 12, box = 14 + out;
            m = f.adjusted(-kGrip, -kGrip, kGrip, kGrip);
            for (const int x : {f.left() - out, f.right() + 1 + out - box}) for (const int y : {f.top() - out, f.bottom() + 1 + out - box}) m += QRect(x, y, box, box);
        }
        windowHandle()->setMask(m);
    }
    void resizeEvent(QResizeEvent *e) override { QWidget::resizeEvent(e); hits(); }
    void showEvent(QShowEvent *e) override { QWidget::showEvent(e); hits(); }
    void changeEvent(QEvent *e) override { if (e->type() == QEvent::ActivationChange || e->type() == QEvent::WindowStateChange) wake(); QWidget::changeEvent(e); }
    // Con un menú de la barra abierto el teclado lo tiene el panel, pero la ventana sigue delante y no se pone en gris
    void wake() { awake = isActiveWindow() || FrontHeld::mine(); if (awake && !isActiveWindow()) QTimer::singleShot(120, this, [this] { wake(); }); update(); }
    bool awake = true;
    void contextMenuEvent(QContextMenuEvent *e) override {
        if (titleRect().contains(e->pos())) return;
        QMenu m(this);
        m.addAction(txt("Copiar", "Copy"), term, &QTermWidget::copyClipboard);
        m.addAction(txt("Pegar", "Paste"), term, &QTermWidget::pasteClipboard);
        m.addSeparator();
        m.addAction(txt("Limpiar", "Clear"), term, &QTermWidget::clear);
        m.addAction(txt("Nueva ventana", "New Window"), [] { QProcess::startDetached(QCoreApplication::applicationFilePath(), {}); });
        m.exec(e->globalPos());
    }

private:
    QString startDir;
    QString defaultTitle() const {
        const QString home = QDir::homePath(), dir = startDir.isEmpty() ? home : startDir;
        return QStringLiteral("%1@%2:%3").arg(qEnvironmentVariable("USER", "bc"), QSysInfo::machineHostName(), dir.startsWith(home) ? "~" + dir.mid(home.size()) : dir);
    }
    QRectF frameRect() const { return QRectF(rect()).adjusted(kShadow, kShadow, -kShadow, -kShadow); }
    QRectF titleRect() const { const QRectF r = frameRect(); return QRectF(r.x(), r.y(), r.width(), kTitleH); }
    QRectF light(int i) const { const QRectF r = frameRect(); return QRectF(r.x() + 10 + i * 23, r.y() + (kTitleH - 14) / 2.0, 14, 14); }
    QWidget *edgeOver = nullptr;     // parte del contenido que enseña ahora el puntero de redimensionar
    QCursor edgeOld;
    static Qt::CursorShape cursorFor(Qt::Edges ed) {
        return (ed == (Qt::LeftEdge | Qt::TopEdge) || ed == (Qt::RightEdge | Qt::BottomEdge)) ? Qt::SizeFDiagCursor
             : (ed == (Qt::RightEdge | Qt::TopEdge) || ed == (Qt::LeftEdge | Qt::BottomEdge)) ? Qt::SizeBDiagCursor
             : (ed & (Qt::LeftEdge | Qt::RightEdge)) ? Qt::SizeHorCursor : (ed & (Qt::TopEdge | Qt::BottomEdge)) ? Qt::SizeVerCursor : Qt::ArrowCursor;
    }
    Qt::Edges edgesAt(const QPointF &p) const {
        const QRectF r = frameRect(); Qt::Edges e;
        if (isMaximized() || isFullScreen()) return e;
        // Esquinas: hasta 14 px hacia dentro y 12 hacia fuera, como en las demás ventanas de BC
        const bool l = qAbs(p.x() - r.left()) <= 14, d = qAbs(p.x() - r.right()) <= 14, t = p.y() - r.top() >= -12 && p.y() - r.top() <= 8, b = qAbs(p.y() - r.bottom()) <= 14;
        if ((l || d) && (t || b)) return (l ? Qt::LeftEdge : Qt::RightEdge) | (t ? Qt::TopEdge : Qt::BottomEdge);
        if (p.x() >= r.left() - kGrip && p.x() <= r.left() + kGrip) e |= Qt::LeftEdge;
        if (p.x() >= r.right() - kGrip && p.x() <= r.right() + kGrip) e |= Qt::RightEdge;
        if (p.y() >= r.top() - kGrip && p.y() <= r.top() + 3) e |= Qt::TopEdge;
        if (p.y() >= r.bottom() - kGrip && p.y() <= r.bottom() + kGrip) e |= Qt::BottomEdge;
        return e;
    }
    void lightClicked(int i) {
        if (i == 0) close();
        else if (i == 1) { if (!QProcess::startDetached(QStringLiteral("bc-ctl"), {QStringLiteral("minimize")})) showMinimized(); }
        else toggleZoom();
    }
    // Zoom de macOS (botón verde o doble clic en la barra): sway ignora «maximizar» en ventanas flotantes, así que se pide
    // al compositor que la ventana ocupe el sitio entre la barra de menús y el Dock y, otra vez, que vuelva al suyo
    QRect zoomBack;
    void toggleZoom() {
        if (!qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) { QProcess::startDetached("hyprctl", {"dispatch", "fullscreen", "1"}); return; }
        if (qEnvironmentVariableIsEmpty("SWAYSOCK")) { if (isMaximized()) showNormal(); else showMaximized(); return; }
        QRect now, area;
        QProcess q; q.start("swaymsg", {"-t", "get_tree", "-r"}); q.waitForFinished(1500);
        findWindow(QJsonDocument::fromJson(q.readAllStandardOutput()).object(), QCoreApplication::applicationPid(), &now, &area);
        if (!now.isValid()) now = geometry();
        if (!area.isValid()) {
            area = screen() ? screen()->geometry() : QRect(0, 0, 1280, 800);
            area.setTop(area.top() + qRound(30 * qBound(0.7, area.height() / 1080.0, 2.0)));
        }
        const QRect full = area.adjusted(-kShadow, -kShadow, kShadow, kShadow);
        const QPoint d = now.topLeft() - full.topLeft();
        const bool on = qAbs(d.x()) <= 2 && qAbs(d.y()) <= 2 && qAbs(now.width() - full.width()) <= 2 && qAbs(now.height() - full.height()) <= 2;
        const QRect to = on && zoomBack.isValid() ? zoomBack : full;
        zoomBack = on ? QRect() : now;      // si se ha movido o estirado desde entonces, vuelve a ampliarse
        QProcess::startDetached("swaymsg", {QString("[pid=%1] %2resize set %3 %4, move absolute position %5 %6").arg(QCoreApplication::applicationPid())
            .arg(qEnvironmentVariable("BC_SWAY") == "1" ? "bc_morph, " : "").arg(to.width()).arg(to.height()).arg(to.x()).arg(to.y())});
    }
    void applyAppearance() {
        const bool d = systemDark();
        if (d == dark && schemeSet) return;
        dark = d; schemeSet = true;
        if (term) term->setColorScheme(dark ? QStringLiteral("BC-Oscuro") : QStringLiteral("BC-Claro"));
        update();
    }

    bool dark = true, schemeSet = false, hoverLights = false;
    QFileSystemWatcher watcher;
};

int main(int argc, char **argv) {
    // El tema de Qt de la sesión (qt6ct) es para las apps ajenas: aquí se ignora, pero lo que se abra dentro lo hereda
    const QByteArray platformTheme = qgetenv("QT_QPA_PLATFORMTHEME");
    qunsetenv("QT_QPA_PLATFORMTHEME");
    QApplication app(argc, argv);
    if (!platformTheme.isEmpty()) qputenv("QT_QPA_PLATFORMTHEME", platformTheme);
    app.setApplicationName(QStringLiteral("bc-terminal"));
    app.setDesktopFileName(QStringLiteral("bc-terminal"));   // app_id en sway: «bc-…» = sin marco del compositor
    if (QIcon::themeName().isEmpty()) QIcon::setThemeName(QStringLiteral("MacOS-Like-Dark"));
    QString dir; QStringList programa;
    const QStringList a = app.arguments();
    for (int i = 1; i < a.size(); ++i) {
        if (a[i] == QLatin1String("--working-directory") && i + 1 < a.size()) dir = a[++i];
        // Aviso «Actualizaciones disponibles»: la actualización es el programa de la ventana y al acabar queda la shell de siempre
        else if (a[i] == QLatin1String("--actualizar")) programa = {QStringLiteral("/bin/sh"), QStringLiteral("/usr/lib/bc/bc-actualizar-ventana")};
        else if (a[i] == QLatin1String("-e")) { programa = a.mid(i + 1); break; }      // lo que sigue es del programa, tal cual
        else if (QFileInfo(a[i]).isDir()) dir = a[i];
    }
    if (dir.isEmpty()) dir = QDir::homePath();
    TerminalWindow w(dir, programa);
    w.show();
    // Pruebas: BC_TERMINAL_SHOT=<png> guarda una captura a los 2,5 s y sale
    if (const QString shot = qEnvironmentVariable("BC_TERMINAL_SHOT"); !shot.isEmpty())
        QTimer::singleShot(2500, &app, [&w, shot] {
            const QPointF p = w.greenAt();       // BC_TERMINAL_OVER: con el puntero recién llegado al botón verde
            if (QEnterEvent e(p, p, w.mapToGlobal(p)); qEnvironmentVariableIsSet("BC_TERMINAL_OVER")) QCoreApplication::sendEvent(&w, &e);
            w.grab().save(shot); QCoreApplication::exit(0);
        });
    return app.exec();
}
