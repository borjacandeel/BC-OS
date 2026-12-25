#include "richedit.h"
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QMimeData>
#include <QTextBlock>
#include <QTextDocument>
#include <QTextImageFormat>
#include <QTextList>
#include <QUrl>

void RichEdit::setDocument(QQuickTextDocument *d) {
    if (d == m_doc) return; if (doc()) doc()->disconnect(this); m_doc = d;
    // Formato elegido sin nada seleccionado: se aplica a lo siguiente que se escriba ahí
    if (doc()) connect(doc(), &QTextDocument::contentsChange, this, [this](int at, int, int added) { if (m_pendAt < 0) return; if (added > 0 && at <= m_pendAt && at + added > m_pendAt) { const QTextCharFormat f = m_pend; const int a = m_pendAt; m_pendAt = -1; m_pend = {}; QMetaObject::invokeMethod(this, [this, f, a, end = at + added] { if (!doc()) return; QTextCursor c(doc()); c.setPosition(std::min(a, doc()->characterCount() - 1)); c.setPosition(std::min(end, doc()->characterCount() - 1), QTextCursor::KeepAnchor); c.joinPreviousEditBlock(); c.mergeCharFormat(f); c.endEditBlock(); emit formatChanged(); }, Qt::QueuedConnection); } });
    emit documentChanged(); emit formatChanged();
}
QTextCursor RichEdit::sel() const { QTextCursor c(doc()); if (!doc()) return c; const int n = std::max(0, doc()->characterCount() - 1); if (m_from != m_to) { c.setPosition(std::min(m_from, n)); c.setPosition(std::min(m_to, n), QTextCursor::KeepAnchor); } else c.setPosition(std::min(m_at, n)); return c; }
QTextCharFormat RichEdit::now() const { if (!doc()) return {}; QTextCursor c = sel(); if (c.hasSelection() && c.position() < c.anchor()) c.setPosition(c.anchor()); QTextCharFormat f = c.charFormat(); if (m_pendAt >= 0) f.merge(m_pend); return f; }
void RichEdit::moved() { if (m_pendAt >= 0 && (m_from != m_to || m_at != m_pendAt)) { m_pendAt = -1; m_pend = {}; } emit selectionChanged(); emit formatChanged(); }
void RichEdit::put(const QTextCharFormat &f) { if (!doc()) return; QTextCursor c = sel(); if (c.hasSelection()) c.mergeCharFormat(f); else { if (m_pendAt != m_at) m_pend = {}; m_pendAt = m_at; m_pend.merge(f); if (c.block().text().isEmpty()) { c.mergeBlockCharFormat(f); } } emit formatChanged(); }
void RichEdit::setBold(bool b) { QTextCharFormat f; f.setFontWeight(b ? QFont::Bold : QFont::Normal); put(f); }
void RichEdit::setItalic(bool b) { QTextCharFormat f; f.setFontItalic(b); put(f); }
void RichEdit::setUnderline(bool b) { QTextCharFormat f; f.setFontUnderline(b); put(f); }
void RichEdit::setStrike(bool b) { QTextCharFormat f; f.setFontStrikeOut(b); put(f); }
int RichEdit::size() const { if (!doc()) return 0; const QTextCharFormat f = now(); if (f.hasProperty(QTextFormat::FontPixelSize)) return f.intProperty(QTextFormat::FontPixelSize); if (f.hasProperty(QTextFormat::FontPointSize)) return int(std::lround(f.fontPointSize() * 96 / 72)); return doc()->defaultFont().pixelSize(); }
void RichEdit::setSize(int px) { QTextCharFormat f; f.setProperty(QTextFormat::FontPixelSize, std::clamp(px, 8, 96)); put(f); }
QString RichEdit::family() const { const QStringList l = now().fontFamilies().toStringList(); return !l.isEmpty() ? l[0] : doc() ? doc()->defaultFont().family() : QString(); }
void RichEdit::setFamily(const QString &n) { QTextCharFormat f; f.setFontFamilies({n}); put(f); }
QColor RichEdit::color() const { const QTextCharFormat f = now(); return f.hasProperty(QTextFormat::ForegroundBrush) && !f.isAnchor() ? f.foreground().color() : QColor(Qt::transparent); }
void RichEdit::setColor(const QColor &c) {
    if (c.alpha()) { QTextCharFormat f; f.setForeground(c); put(f); return; } if (!doc()) return; QTextCursor s = sel(); if (!s.hasSelection()) { m_pend.clearForeground(); emit formatChanged(); return; }      // el normal: quitar el color, no poner negro
    const int a = s.selectionStart(), b = s.selectionEnd(); s.beginEditBlock(); for (QTextBlock k = doc()->findBlock(a); k.isValid() && k.position() < b; k = k.next()) { QList<QPair<QPair<int, int>, QTextCharFormat>> l; for (auto i = k.begin(); !i.atEnd(); ++i) { const QTextFragment f = i.fragment(); const int x = std::max(a, f.position()), y = std::min(b, f.position() + f.length()); if (x < y) { QTextCharFormat cf = f.charFormat(); cf.clearForeground(); l << qMakePair(qMakePair(x, y), cf); } } for (const auto &p : std::as_const(l)) { QTextCursor c2(doc()); c2.setPosition(p.first.first); c2.setPosition(p.first.second, QTextCursor::KeepAnchor); c2.setCharFormat(p.second); } } s.endEditBlock(); emit formatChanged();
}
QString RichEdit::align() const { const Qt::Alignment a = sel().blockFormat().alignment(); return a & Qt::AlignHCenter ? "centro" : a & Qt::AlignRight ? "derecha" : "izquierda"; }
void RichEdit::setAlign(const QString &a) { if (!doc()) return; QTextBlockFormat f; f.setAlignment(a == "centro" ? Qt::AlignHCenter : a == "derecha" ? Qt::AlignRight : Qt::AlignLeft); sel().mergeBlockFormat(f); emit formatChanged(); }
QString RichEdit::list() const { if (!doc()) return {}; const QTextList *l = sel().currentList(); return !l ? QString() : l->format().style() <= QTextListFormat::ListDecimal ? "numeros" : "puntos"; }
static void unlist(QTextCursor c, QTextDocument *d) { const int a = c.selectionStart(), b = c.selectionEnd(); c.beginEditBlock(); for (QTextBlock k = d->findBlock(a); k.isValid() && k.position() <= b; k = k.next()) if (QTextList *l = k.textList()) { l->remove(k); QTextCursor x(k); QTextBlockFormat f = k.blockFormat(); f.setIndent(0); f.setObjectIndex(-1); x.setBlockFormat(f); } c.endEditBlock(); }
void RichEdit::setList(const QString &n) { if (!doc() || n == list()) return; QTextCursor c = sel(); if (n.isEmpty()) unlist(c, doc()); else { QTextListFormat f; f.setStyle(n == "numeros" ? QTextListFormat::ListDecimal : QTextListFormat::ListDisc); f.setIndent(1); if (QTextList *l = c.currentList()) { f.setIndent(l->format().indent()); l->setFormat(f); } else c.createList(f); } emit formatChanged(); }
void RichEdit::indent(int step) {
    if (!doc()) return; QTextCursor c = sel(); if (QTextList *l = c.currentList()) { QTextListFormat f = l->format(); const int to = f.indent() + step; if (to < 1) { unlist(c, doc()); emit formatChanged(); return; } f.setIndent(to); if (f.style() > QTextListFormat::ListDecimal) f.setStyle(to % 3 == 1 ? QTextListFormat::ListDisc : to % 3 == 2 ? QTextListFormat::ListCircle : QTextListFormat::ListSquare); c.createList(f); }
    else { QTextBlockFormat f; f.setIndent(std::clamp(c.blockFormat().indent() + step, 0, 8)); c.mergeBlockFormat(f); } emit formatChanged();
}
bool RichEdit::leaveList() { if (!doc()) return false; QTextCursor c = sel(); if (c.hasSelection() || !c.currentList() || !c.atBlockStart()) return false; unlist(c, doc()); emit formatChanged(); return true; }
void RichEdit::setLink(const QString &u) {
    if (!doc()) return; QTextCursor c = sel(); if (!c.hasSelection() && c.charFormat().isAnchor()) { const QString had = c.charFormat().anchorHref(); int a = c.position(), b = a; const auto same = [&](int p) { QTextCursor x(doc()); x.setPosition(p); return x.charFormat().anchorHref() == had; }; while (a > 0 && same(a)) --a; while (b < doc()->characterCount() - 1 && same(b + 1)) ++b; c.setPosition(a); c.setPosition(b, QTextCursor::KeepAnchor); }
    QString url = u.trimmed(); if (!url.isEmpty() && !url.contains(':')) url = (url.contains('@') ? "mailto:" : "https://") + url; QTextCharFormat f; if (url.isEmpty()) { f.setAnchor(false); f.setAnchorHref({}); f.setFontUnderline(false); if (c.hasSelection()) { QTextCharFormat k = c.charFormat(); k.setAnchor(false); k.clearProperty(QTextFormat::AnchorHref); k.clearForeground(); k.setFontUnderline(false); c.setCharFormat(k); } emit formatChanged(); return; }
    f.setAnchor(true); f.setAnchorHref(url); f.setFontUnderline(true); f.setForeground(QColor("#0A84FF")); if (c.hasSelection()) c.mergeCharFormat(f); else { const QTextCharFormat was = c.charFormat(); f.merge(QTextCharFormat()); QTextCharFormat k = was; k.merge(f); c.insertText(u.trimmed(), k); c.setCharFormat(was); } emit formatChanged();
}
void RichEdit::plain() { if (!doc()) return; QTextCursor c = sel(); if (!c.hasSelection()) return; c.beginEditBlock(); unlist(c, doc()); c.setCharFormat({}); QTextBlockFormat f; f.setAlignment(Qt::AlignLeft); f.setIndent(0); c.mergeBlockFormat(f); c.endEditBlock(); emit formatChanged(); }
void RichEdit::insertImage(const QString &p, int widest) { if (!doc()) return; const QString f = p.startsWith("file:") ? QUrl(p).toLocalFile() : p; const QSize s = QImageReader(f).size(); if (!s.isValid()) return; QTextImageFormat i; i.setName(QUrl::fromLocalFile(f).toString()); const int w = std::min(s.width(), std::max(120, widest)); i.setWidth(w); i.setHeight(double(s.height()) * w / s.width()); sel().insertImage(i); }
int RichEdit::insertPlain(const QString &t) { if (!doc()) return 0; QTextCursor c = sel(); const QTextCharFormat f = now(); c.insertText(t, f); return c.position(); }
bool RichEdit::pasteImage(const QString &folder, int widest) { const QMimeData *m = QGuiApplication::clipboard()->mimeData(); if (!m || !m->hasImage() || m->hasText()) return false; const QImage i = qvariant_cast<QImage>(m->imageData()); if (i.isNull()) return false; QDir().mkpath(folder); const QString f = folder + "/imagen-" + QString::number(QDateTime::currentMSecsSinceEpoch()) + ".png"; if (!i.save(f)) return false; insertImage(f, widest); return true; }

// ---- Título de una nota ----------------------------------------------------------------------------------------------------------------------
void NoteTitle::setDocument(QQuickTextDocument *d) {
    if (d == m_doc) return; if (m_doc && m_doc->textDocument()) m_doc->textDocument()->disconnect(this); m_doc = d;
    if (d) connect(d->textDocument(), &QTextDocument::contentsChanged, this, [this] { if (m_busy || !m_doc) return; m_busy = true; shape(m_doc->textDocument(), m_size); m_busy = false; });
    emit changed();
}
bool NoteTitle::shape(QTextDocument *d, int size) {
    if (!d) return false;
    const auto big = [size](const QTextCharFormat &f) { return f.fontWeight() == QFont::Bold && f.intProperty(QTextFormat::FontPixelSize) == size; };
    QTextCharFormat title; title.setFontWeight(QFont::Bold); title.setProperty(QTextFormat::FontPixelSize, size);
    QTextCursor c(d); bool any = false; const auto start = [&] { if (!any) c.joinPreviousEditBlock(); any = true; };
    const auto put = [&](const QTextBlock &b, const QTextCharFormat &f, qreal under) {
        start(); c.setPosition(b.position()); c.setPosition(b.position() + b.length() - 1, QTextCursor::KeepAnchor); if (c.hasSelection()) c.setCharFormat(f); c.setPosition(b.position()); c.setBlockCharFormat(f);
        QTextBlockFormat m; m.setTopMargin(0); m.setBottomMargin(under); c.mergeBlockFormat(m);
    };
    const QTextBlock first = d->begin(); bool ok = first.length() > 1 || big(first.charFormat()); for (auto i = first.begin(); ok && !i.atEnd(); ++i) ok = big(i.fragment().charFormat());
    if (!ok) put(first, title, 6);
    // Al partir el título con Intro, la línea nueva lo hereda: vuelve a ser texto normal
    for (QTextBlock b = first.next(); b.isValid(); b = b.next()) { bool heir = b.length() < 2 && big(b.charFormat()); for (auto i = b.begin(); !heir && !i.atEnd(); ++i) heir = big(i.fragment().charFormat()); if (!heir) break; put(b, {}, 3); }
    if (any) c.endEditBlock(); return any;
}
