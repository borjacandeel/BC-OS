#pragma once
#include <QColor>
#include <QObject>
#include <QPointer>
#include <QQuickTextDocument>
#include <QTextCharFormat>
#include <QTextCursor>

// El formato del texto que se escribe en un TextEdit (negrita, listas, enlaces…), también para Qt 6.4.
//   RichEdit { id: rich; document: texto.textDocument; cursor: texto.cursorPosition; from: texto.selectionStart; to: texto.selectionEnd }
class RichEdit : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *document READ document WRITE setDocument NOTIFY documentChanged)
    Q_PROPERTY(int cursor MEMBER m_at WRITE setCursor NOTIFY selectionChanged)
    Q_PROPERTY(int from MEMBER m_from WRITE setFrom NOTIFY selectionChanged)
    Q_PROPERTY(int to MEMBER m_to WRITE setTo NOTIFY selectionChanged)
    Q_PROPERTY(bool bold READ bold WRITE setBold NOTIFY formatChanged)
    Q_PROPERTY(bool italic READ italic WRITE setItalic NOTIFY formatChanged)
    Q_PROPERTY(bool underline READ underline WRITE setUnderline NOTIFY formatChanged)
    Q_PROPERTY(bool strike READ strike WRITE setStrike NOTIFY formatChanged)
    Q_PROPERTY(int size READ size WRITE setSize NOTIFY formatChanged)
    Q_PROPERTY(QString family READ family WRITE setFamily NOTIFY formatChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY formatChanged)              // transparente: el normal
    Q_PROPERTY(QString align READ align WRITE setAlign NOTIFY formatChanged)             // izquierda | centro | derecha
    Q_PROPERTY(QString list READ list WRITE setList NOTIFY formatChanged)                // «» | puntos | numeros
    Q_PROPERTY(QString link READ link WRITE setLink NOTIFY formatChanged)
public:
    using QObject::QObject;
    QQuickTextDocument *document() const { return m_doc; }
    void setDocument(QQuickTextDocument *d);
    void setCursor(int c) { if (c == m_at) return; m_at = c; moved(); } void setFrom(int f) { if (f == m_from) return; m_from = f; moved(); } void setTo(int t) { if (t == m_to) return; m_to = t; moved(); }
    bool bold() const { return now().fontWeight() >= QFont::DemiBold; } void setBold(bool b); bool italic() const { return now().fontItalic(); } void setItalic(bool b);
    bool underline() const { return now().fontUnderline(); } void setUnderline(bool b); bool strike() const { return now().fontStrikeOut(); } void setStrike(bool b);
    int size() const; void setSize(int px); QString family() const; void setFamily(const QString &f); QColor color() const; void setColor(const QColor &c);
    QString align() const; void setAlign(const QString &a); QString list() const; void setList(const QString &l); QString link() const { return now().anchorHref(); } void setLink(const QString &u);
    Q_INVOKABLE void indent(int step);
    Q_INVOKABLE void plain();                                      // quitar el formato
    Q_INVOKABLE bool leaveList();                                  // Intro o Retroceso en un punto vacío: fuera de la lista
    Q_INVOKABLE void insertImage(const QString &path, int widest);
    Q_INVOKABLE int insertPlain(const QString &text);              // pegar sin formato; dónde queda el cursor
    Q_INVOKABLE bool pasteImage(const QString &folder, int widest);// una imagen del portapapeles
signals:
    void documentChanged(); void selectionChanged(); void formatChanged();
private:
    QPointer<QQuickTextDocument> m_doc; int m_at = 0, m_from = 0, m_to = 0, m_pendAt = -1; QTextCharFormat m_pend;
    QTextDocument *doc() const { return m_doc ? m_doc->textDocument() : nullptr; }
    QTextCursor sel() const; QTextCharFormat now() const; void put(const QTextCharFormat &f); void moved();
};

// La primera línea de una nota, siempre como título (grande y en negrita) mientras se escribe; el resto, normal.
//   NoteTitle { document: texto.textDocument; size: 22 }
class NoteTitle : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *document READ document WRITE setDocument NOTIFY changed)
    Q_PROPERTY(int size MEMBER m_size WRITE setSize NOTIFY changed)
public:
    using QObject::QObject;
    QQuickTextDocument *document() const { return m_doc; }
    void setDocument(QQuickTextDocument *d); void setSize(int s) { if (s == m_size) return; m_size = s; emit changed(); }
    static bool shape(QTextDocument *d, int size);       // true si ha habido que cambiar algo
signals:
    void changed();
private:
    QPointer<QQuickTextDocument> m_doc; int m_size = 22; bool m_busy = false;
};
