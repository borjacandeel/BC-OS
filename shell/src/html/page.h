#pragma once
#include <QBrush>
#include <QByteArray>
#include <QColor>
#include <QFont>
#include <QHash>
#include <QImage>
#include <QList>
#include <QRectF>
#include <QString>
#include <QStringList>
#include <functional>
#include <memory>

// Un mensaje HTML ya compuesto: la lista de cosas que hay que pintar. La hace «bc-html.so» (con litehtml), que solo se carga al
// abrir un mensaje con formato; pintarla, seleccionar texto o buscar ya no depende de ninguna biblioteca.
struct HtmlOp {
    enum Kind : uchar { Text, Fill, Image, Gradient, Border, Clip, Unclip, Disc, Circle, Square } kind = Text;
    QRectF r; QRgb color = 0; int a = -1;                                       // Text: fuente · Image/Gradient/Border/Fill/Clip: extra
    QString text; float base = 0;                                               // línea base, desde r.top()
};
struct HtmlExtra { QRectF clip, origin; float radius[8] = {}; bool round = false; int repeat = 0; QString url; QBrush brush; struct { float w = 0; int style = 0; QRgb color = 0; } side[4]; };      // lados: izquierda, arriba, derecha, abajo
struct HtmlLink { QRectF r; int url; };
struct HtmlPage {
    QList<HtmlOp> ops; QList<HtmlExtra> extra; QList<QFont> fonts; QList<HtmlLink> links; QStringList urls; double width = 0, height = 0;
    bool styled = false;                                                        // trae su propio fondo: en modo oscuro va sobre una hoja blanca
    bool quoted = false;                                                        // termina citando el mensaje anterior
    bool remote = false;                                                        // pide imágenes o estilos de fuera
};
struct HtmlAsk {
    std::function<QSizeF(const QString &url)> size;                             // tamaño natural; vacío si aún no está
    std::function<QString(const QString &url)> css;
    std::function<void(const QString &url)> want;
    QString family; double px = 14; bool hideQuote = false; bool remote = false; QString extra;
};
class HtmlEngine {
public:
    virtual ~HtmlEngine() = default;
    virtual void load(const QString &html, const HtmlAsk &ask) = 0;
    virtual std::shared_ptr<HtmlPage> run(double width) = 0;
};
constexpr int kHtmlAbi = 1;
