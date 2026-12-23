#pragma once
#include <QByteArray>
#include <QString>

// Título, artista y álbum que lleva dentro el propio archivo de música: ID3v2 (MP3, AAC), Vorbis (FLAC, OGG, Opus) y
// MP4 (M4A). Solo lee lo justo de la cabecera; un archivo raro o cortado devuelve campos vacíos.
struct AudioTags {
    QString title, artist, album;
    int track = 0;                                  // número de pista (0: no lo dice)
    static AudioTags read(const QString &path);
    // Lo que pesa se lee aparte y solo cuando se va a enseñar
    static QByteArray cover(const QString &path);   // imagen incrustada (JPEG o PNG), vacía si no hay
    static QString lyrics(const QString &path);     // letra incrustada
};
