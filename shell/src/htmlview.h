#pragma once
#include "html/page.h"
#include <QElapsedTimer>
#include <QMutex>
#include <QPointer>
#include <QQuickItem>
#include <QSet>
#include <QTimer>
#include <functional>
#include <memory>

class QNetworkAccessManager;
class QPainter;
struct HtmlState;

// Un mensaje HTML dentro de una ventana. Componer y pintar se hace en otro hilo, por franjas y solo lo que se ve: desplazarse
// por un boletín enorme cuesta lo mismo que por una nota.
class HtmlView : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QString html READ html WRITE setHtml NOTIFY htmlChanged)
    Q_PROPERTY(qint64 message MEMBER m_message NOTIFY htmlChanged)              // de dónde salen las imágenes «cid:»
    Q_PROPERTY(QString family MEMBER m_family WRITE setFamily NOTIFY lookChanged)
    Q_PROPERTY(qreal px MEMBER m_px NOTIFY lookChanged)
    Q_PROPERTY(qreal zoom READ zoom WRITE setZoom NOTIFY lookChanged)
    Q_PROPERTY(bool dark READ dark WRITE setDark NOTIFY lookChanged)
    Q_PROPERTY(bool remote READ remote WRITE setRemote NOTIFY lookChanged)      // imágenes de fuera
    Q_PROPERTY(bool quotes READ quotes WRITE setQuotes NOTIFY lookChanged)      // enseñar también el mensaje citado del final
    Q_PROPERTY(QColor accent MEMBER m_accent NOTIFY lookChanged)
    Q_PROPERTY(qreal viewTop READ viewTop WRITE setViewTop NOTIFY viewChanged)
    Q_PROPERTY(qreal viewHeight READ viewHeight WRITE setViewHeight NOTIFY viewChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(bool styled READ styled NOTIFY pageChanged)
    Q_PROPERTY(bool quoted READ quoted NOTIFY pageChanged)
    Q_PROPERTY(bool blocked READ blocked NOTIFY pageChanged)
    Q_PROPERTY(QString hoverUrl READ hoverUrl NOTIFY hoverUrlChanged)
    Q_PROPERTY(bool selected READ selected NOTIFY selectionChanged)
public:
    explicit HtmlView(QQuickItem *parent = nullptr);
    ~HtmlView() override;
    QString html() const { return m_html; } void setHtml(const QString &h);
    void setFamily(const QString &f) { if (f != m_family) { m_family = f; reload(); emit lookChanged(); } }
    qreal zoom() const { return m_zoom; } void setZoom(qreal z);
    bool dark() const { return m_dark; } void setDark(bool d);
    bool remote() const { return m_remote; } void setRemote(bool r) { if (r != m_remote) { m_remote = r; reload(); emit lookChanged(); } }
    bool quotes() const { return m_quotes; } void setQuotes(bool q) { if (q != m_quotes) { m_quotes = q; reload(); emit lookChanged(); } }
    qreal viewTop() const { return m_top; } void setViewTop(qreal t); qreal viewHeight() const { return m_tall; } void setViewHeight(qreal h);
    bool ready() const { return m_ready; } bool styled() const { return m_page && m_page->styled; } bool quoted() const { return m_page && m_page->quoted; } bool blocked() const { return m_page && m_page->remote && !m_remote; }
    QString hoverUrl() const { return m_hover; } bool selected() const { return m_a >= 0 && (m_a != m_b || m_ac != m_bc); }
    Q_INVOKABLE void selectAll(); Q_INVOKABLE void clearSelection(); Q_INVOKABLE QString selectedText() const; Q_INVOKABLE bool copy();
    Q_INVOKABLE int find(const QString &text);                                  // cuántas veces sale (las marca)
    Q_INVOKABLE qreal showMatch(int i);                                         // a qué altura está
    Q_INVOKABLE QString linkAt(qreal x, qreal y) const; Q_INVOKABLE QString text() const;
    static std::function<QByteArray(qint64, const QByteArray &)> cid;           // imagen incrustada de un mensaje (desde cualquier hilo)
    static void paint(QPainter &p, const HtmlPage &page, const QRectF &clip, const QHash<QString, QImage> &images, bool dark);
    static HtmlEngine *engine();                                                // nullptr si no está el módulo
    static std::shared_ptr<HtmlPage> plain(const QString &html, double width, const QString &family, double px);      // sin él: el texto con formato de Qt
signals:
    void htmlChanged(); void lookChanged(); void viewChanged(); void readyChanged(); void pageChanged(); void hoverUrlChanged(); void selectionChanged();
    void activated(const QString &url); void menu(qreal x, qreal y, const QString &url);
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override; void itemChange(ItemChange c, const ItemChangeData &d) override;
    void mousePressEvent(QMouseEvent *e) override; void mouseMoveEvent(QMouseEvent *e) override; void mouseReleaseEvent(QMouseEvent *e) override; void mouseDoubleClickEvent(QMouseEvent *e) override; void hoverMoveEvent(QHoverEvent *e) override; void hoverLeaveEvent(QHoverEvent *e) override; void updatePolish() override;
private:
    struct Tile { QImage img; int gen = -1, asked = -1; bool fresh = false; qreal fade = 1; };
    QString m_html, m_family, m_hover; qint64 m_message = 0; qreal m_px = 14, m_zoom = 1, m_top = 0, m_tall = 900, m_scale = 1, m_asked = -1; bool m_dark = false, m_remote = false, m_quotes = false, m_ready = false, m_reload = false, m_relayout = false, m_drag = false, m_word = false; QColor m_accent;
    std::shared_ptr<HtmlState> m_s; std::shared_ptr<HtmlPage> m_page; QHash<int, Tile> m_tiles; int m_gen = 0, m_job = 0; QTimer m_late, m_anim; QElapsedTimer m_clock, m_click; QPointF m_press; int m_a = -1, m_b = -1, m_ac = 0, m_bc = 0; QList<QRectF> m_marks, m_found; QList<double> m_at; int m_current = -1; QSet<QString> m_loading;
    void reload(); void arrange(); void got(std::shared_ptr<HtmlPage> p, qreal scale, int gen); void tiles(); void painted(int i, const QImage &img, int gen); void want(const QStringList &urls); void images(); bool hit(QPointF p, int *op, int *ch, bool exact) const; void mark(); QRectF chars(int op, int from, int to) const; qreal dpr() const; static QNetworkAccessManager *net(); friend struct HtmlState;
};
