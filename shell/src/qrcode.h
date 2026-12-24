#pragma once
#include <QList>
#include <QQuickPaintedItem>

// Código QR propio (ISO/IEC 18004, modo de bytes, corrección M): para pasar una red Wi-Fi o un código al teléfono
struct QrMatrix {
    int side = 0; QList<bool> on;                              // side 0: no cabe
    bool at(int x, int y) const { return on.at(y * side + x); }
    static QrMatrix encode(const QByteArray &data);            // hasta 1370 bytes (versión 30)
};

class QrCode : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString text READ text WRITE setText NOTIFY changed)
    Q_PROPERTY(QColor color MEMBER m_color NOTIFY changed)
public:
    explicit QrCode(QQuickItem *parent = nullptr);
    QString text() const { return m_text; }
    void setText(const QString &t);
    void paint(QPainter *p) override;
signals:
    void changed();
private:
    QString m_text; QColor m_color = Qt::black; QrMatrix m_m;
};
