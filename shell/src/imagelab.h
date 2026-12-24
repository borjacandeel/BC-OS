#pragma once
#include <QImage>
#include <QObject>
#include <QDate>
#include <QPair>
#include <QRectF>
#include <QVariantList>

// Herramientas de imagen de Vista previa. Todo se calcula en el equipo, sin conexión:
//  · Texto en vivo: palabras con su sitio en la foto (Tesseract).
//  · Elevar al sujeto: separa a la persona, animal u objeto del fondo (red U²-Netp, ver tinynet.h, + filtro guiado).
//  · Recuerdos: agrupa las fotos por su fecha.
//  · Borrador: rellena lo pintado con trozos parecidos de alrededor (PatchMatch por niveles).
class ImageLab : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool canRead READ canRead CONSTANT)          // hay Tesseract
public:
    explicit ImageLab(QObject *parent = nullptr) : QObject(parent) {}
    bool busy() const { return m_jobs > 0; }
    bool canRead() const;
    Q_INVOKABLE void readText(const QString &path);
    Q_INVOKABLE void liftSubject(const QString &path);
    // Todas las posiciones van de 0 a 1 sobre la imagen (ya girada según EXIF). strokes: [{r: radio/ancho, pts: [x, y, x, y…]}]
    Q_INVOKABLE void erase(const QString &path, const QVariantList &strokes);
    Q_INVOKABLE bool saveCopy(const QString &from, const QString &original, const QString &suffix);   // junto al original
    Q_INVOKABLE void copyImage(const QString &path);
    Q_INVOKABLE void discard();                              // borra los resultados temporales

    Q_INVOKABLE void findMemories(const QString &dir);        // Recuerdos: fotos agrupadas por fecha

    // Núcleo puro (pruebas)
    // Gris 0…255 del tamaño de src; nula si no hay un sujeto claro
    static QImage subjectMask(const QImage &src, const QString &model = QString());
    static QImage inpaint(const QImage &src, const QImage &mask);   // mask: blanco = rellenar
    static QVariantList parseTsv(const QString &tsv);        // [{t, x, y, w, h, line}]
    static QDateTime takenAt(const QString &path);
    static QByteArray exifOf(const QString &path);           // datos EXIF: el principio del JPEG o el bloque de dentro de un HEIC/AVIF
    static QVariantList groupMemories(QList<QPair<QDateTime, QString>> photos, const QDate &today);   // [{title, subtitle, paths, count}]
signals:
    void busyChanged();
    void textReady(const QString &path, const QVariantList &words);
    void subjectReady(const QString &path, const QString &cutout, const QString &glow, const QRectF &box);
    void erased(const QString &path, const QString &result);
    void memoriesReady(const QVariantList &list);
    void failed(const QString &path, const QString &message);
private:
    void begin() { if (m_jobs++ == 0) emit busyChanged(); }
    void end() { if (--m_jobs == 0) emit busyChanged(); }
    static QImage load(const QString &path);
    static QString tempPath(const QString &tag);
    int m_jobs = 0;
};
