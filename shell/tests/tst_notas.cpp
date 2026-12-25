#include "../src/richedit.h"
#include <QTextBlock>
#include <QTextDocument>
#include <QtTest>

// La primera línea de una nota es un título desde la primera letra; lo demás, texto normal
class TstNotas : public QObject {
    Q_OBJECT
    static int px(const QTextBlock &b) { return b.begin().atEnd() ? b.charFormat().intProperty(QTextFormat::FontPixelSize) : b.begin().fragment().charFormat().intProperty(QTextFormat::FontPixelSize); }
    static void live(QTextDocument &d) { auto *busy = new bool(false); connect(&d, &QTextDocument::contentsChanged, &d, [&d, busy] { if (*busy) return; *busy = true; NoteTitle::shape(&d, 22); *busy = false; }); }
private slots:
    void alEscribir() {
        QTextDocument d; live(d); d.setHtml("<p></p>"); QTextCursor c(&d); c.insertText("H"); QCOMPARE(px(d.begin()), 22);
        c.insertText("ola"); QCOMPARE(d.begin().begin().fragment().text(), QString("Hola")); c.insertBlock(); QCOMPARE(px(d.begin().next()), 0); QCOMPARE(d.begin().next().blockFormat().bottomMargin(), 3.);
        c.insertText("Leche"); QCOMPARE(px(d.begin().next()), 0); QCOMPARE(px(d.begin()), 22); QCOMPARE(d.toPlainText(), QString("Hola\nLeche"));
    }
    void juntarYPartir() {
        QTextDocument d; live(d); d.setHtml("<p style='font-size:22px;font-weight:700'>Compra</p><p>pan y leche</p><p>fin</p>"); QTextCursor c(d.begin().next()); c.deletePreviousChar();
        QCOMPARE(d.blockCount(), 2); QCOMPARE(px(d.begin()), 22); int n = 0; for (auto i = d.begin().begin(); !i.atEnd(); ++i) ++n; QCOMPARE(n, 1);
        c.setPosition(6); c.insertBlock(); QCOMPARE(px(d.begin().next()), 0); QCOMPARE(px(d.begin()), 22); QCOMPARE(d.toPlainText(), QString("Compra\npan y leche\nfin"));
    }
    void deshacer() {
        QTextDocument d; live(d); d.setPlainText("Uno"); QTextCursor c(&d); c.movePosition(QTextCursor::End); c.insertBlock(); c.insertText("dos"); while (d.isUndoAvailable()) d.undo(); QCOMPARE(px(d.begin()), 22); QVERIFY(!d.toPlainText().contains("dos"));
    }
};
QTEST_MAIN(TstNotas)
#include "tst_notas.moc"
