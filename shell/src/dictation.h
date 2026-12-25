#pragma once
#include "speechtext.h"
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariant>

class QNetworkAccessManager;
class QNetworkReply;
class QFile;

// Dictado sin internet. En el panel: escucha (bc-dictado), da forma al texto (SpeechText) y lo escribe donde esté el cursor.
// En Ajustes: lo activa, elige idioma y descarga su modelo una vez (unos 40 MB, comprobado con su huella).
// Ajustes compartidos en ~/.config/bc/dictado.json; los modelos, en ~/.local/share/bc/dictado/<idioma>.
class Dictation : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool supported READ supported CONSTANT)                 // está libvosk
    Q_PROPERTY(bool on READ on WRITE setOn NOTIFY changed)
    Q_PROPERTY(QString lang READ lang WRITE setLang NOTIFY changed)
    Q_PROPERTY(bool punctuation READ punctuation WRITE setPunctuation NOTIFY changed)
    Q_PROPERTY(bool doubleControl READ doubleControl WRITE setDoubleControl NOTIFY changed)
    Q_PROPERTY(QString mic READ mic WRITE setMic NOTIFY changed)       // vacío: el de serie
    Q_PROPERTY(QVariantList langs READ langs NOTIFY changed)           // [{id, name, installed, mb}]
    Q_PROPERTY(bool ready READ ready NOTIFY changed)                   // activado y con su idioma descargado
    Q_PROPERTY(QString loading READ loading NOTIFY progressChanged)    // idioma que se está descargando
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)   // 0…1 · −1: preparando
    Q_PROPERTY(QString problem READ problem NOTIFY progressChanged)    // de la descarga: «red», «sitio», «archivo»
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)           // "" | abriendo | oyendo | acabando
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)           // "" | mic | mudo | modelo | motor
    Q_PROPERTY(double level READ level NOTIFY levelChanged)
    Q_PROPERTY(QString text READ text NOTIFY textChanged)              // lo que se está diciendo, aún sin escribir
public:
    explicit Dictation(QObject *parent = nullptr);
    ~Dictation() override;
    bool supported() const;
    bool on() const { return m_on; }
    void setOn(bool v);
    QString lang() const { return m_lang; }
    void setLang(const QString &v);
    bool punctuation() const { return m_punct; }
    void setPunctuation(bool v);
    bool doubleControl() const { return m_double; }
    void setDoubleControl(bool v);
    QString mic() const { return m_mic; }
    void setMic(const QString &v);
    QVariantList langs() const;
    bool ready() const { return m_on && installed(m_lang); }
    QString loading() const { return m_loading; }
    double progress() const { return m_progress; }
    QString problem() const { return m_problem; }
    QString state() const { return m_state; }
    QString error() const { return m_error; }
    double level() const { return m_level; }
    QString text() const { return m_text; }

    Q_INVOKABLE void watch();                                          // en el panel: enterarse de lo que cambie Ajustes
    Q_INVOKABLE void toggle();                                         // empezar o acabar
    Q_INVOKABLE void begin();
    Q_INVOKABLE void finish();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void controlTap();                                     // Control pulsado solo: dos seguidos, dictar
    Q_INVOKABLE void install(const QString &lang);
    Q_INVOKABLE void stopInstall();
    Q_INVOKABLE void remove(const QString &lang);
    Q_INVOKABLE QStringList commands() const { return SpeechText::commands(m_lang); }
    Q_INVOKABLE QVariantList microphones();                            // [{id, name}]
    Q_INVOKABLE void demo(const QString &what);                        // capturas
    static QString modelDir(const QString &lang);
    static bool installed(const QString &lang);
    static QStringList typeCommand(const QString &text);               // orden que lo escribe en la ventana activa
signals:
    void changed();
    void progressChanged();
    void stateChanged();
    void levelChanged();
    void textChanged();
    void wrote(const QString &text);
private:
    void load();
    void save();
    void line(const QByteArray &l);
    void write(const QString &s);
    void nextWrite();
    void drop(); void ended(const QString &error);
    void setState(const QString &s, const QString &error = {});
    void unpack();
    void failInstall(const QString &why);
    bool m_on = false, m_punct = true, m_double = true;
    QString m_lang = "es", m_mic, m_loading, m_problem, m_state, m_error, m_text; double m_progress = 0, m_level = 0;
    QFileSystemWatcher *m_watch = nullptr;
    QProcess *m_ear = nullptr; QByteArray m_buf; SpeechText m_speech; QStringList m_queue; QPointer<QProcess> m_typing; QTimer m_quiet, m_mute; qint64 m_tap = 0; bool m_heard = false;
    QNetworkAccessManager *m_net = nullptr; QPointer<QNetworkReply> m_reply; QFile *m_file = nullptr;
};
