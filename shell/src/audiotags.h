#pragma once
#include <QString>

// Título, artista y álbum que lleva dentro el propio archivo de música: ID3v2 (MP3, AAC), Vorbis (FLAC, OGG, Opus) y
// MP4 (M4A). Solo lee lo justo de la cabecera; un archivo raro o cortado devuelve campos vacíos.
struct AudioTags {
    QString title, artist, album;
    static AudioTags read(const QString &path);
};
