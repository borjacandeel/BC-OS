#pragma once
#include <QColor>
#include <QObject>
#include <QStringList>

// El puntero (Ajustes ▸ Accesibilidad ▸ Puntero, como en macOS): tamaño y colores del relleno y del contorno. Con otros
// colores o muy grande se hace un tema propio en ~/.local/share/icons a partir de los dibujos de BC-cursors.
class Pointer : public QObject {
    Q_OBJECT
    Q_PROPERTY(int size READ size WRITE setSize NOTIFY changed)            // 24 (normal) … 96
    Q_PROPERTY(QString fill READ fill WRITE setFill NOTIFY changed)        // "" = negro
    Q_PROPERTY(QString outline READ outline WRITE setOutline NOTIFY changed)   // "" = blanco
    Q_PROPERTY(bool custom READ custom NOTIFY changed)
public:
    explicit Pointer(QObject *parent = nullptr);
    int size() const { return m_size; }
    QString fill() const { return m_fill; }
    QString outline() const { return m_outline; }
    bool custom() const { return m_size != 24 || !m_fill.isEmpty() || !m_outline.isEmpty(); }
    void setSize(int s);
    void setFill(const QString &c);
    void setOutline(const QString &c);
    Q_INVOKABLE void reset();
    Q_INVOKABLE void show(const QString &name);        // puntero de BC en esta app («desaparecer», «camara»…); vacío: el normal
    Q_INVOKABLE QString image(const QString &name) const;   // dibujo con los colores elegidos, para la muestra de Ajustes

    static QString themeName(int size, const QString &fill, const QString &outline);
    static QString recolor(QString svg, const QString &name, const QString &fill, const QString &outline);
    static bool build(const QString &from, const QString &to, int size, const QString &fill, const QString &outline);
    static QString current(int *size);                 // tema y tamaño en uso (~/.config/bc/puntero)
signals:
    void changed();
private:
    void changedNow();
    void apply();
    int m_size = 24; QString m_fill, m_outline; bool m_busy = false, m_again = false; QString m_shown;
};
