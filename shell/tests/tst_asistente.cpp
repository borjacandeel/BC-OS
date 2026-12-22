#include <QFile>
#include <QJSEngine>
#include <QTest>
// El Asistente entiende lo que se le pide (qml/asistente.js), sin interfaz. «Ahora» es el lunes 21 de diciembre de 2026 a las 9:41.
class TstAsistente : public QObject {
    Q_OBJECT
    QJSEngine e;
    QString ask(const QString &t, const QString &out) {
        e.globalObject().setProperty("t", t);
        const QJSValue v = e.evaluate("(function(){ var r = entender(t, new Date(2026,11,21,9,41)); function p(x){return ('0'+x).slice(-2)}; function f(d){return d? p(d.getDate())+'/'+p(d.getMonth()+1)+' '+p(d.getHours())+':'+p(d.getMinutes()):'-'}; return " + out + " })()");
        return v.isError() ? "ERROR " + v.toString() : v.toString();
    }
private slots:
    void initTestCase() {
        QFile f(QStringLiteral(BC_SRC) + "/qml/asistente.js"); QVERIFY(f.open(QIODevice::ReadOnly));
        const QJSValue v = e.evaluate(QString::fromUtf8(f.readAll()).remove(".pragma library")); QVERIFY2(!v.isError(), qPrintable(v.toString()));
    }
    void frases_data() {
        QTest::addColumn<QString>("t"); QTest::addColumn<QString>("out"); QTest::addColumn<QString>("r");
        auto o = [](const char *t, const char *out, const char *r) { QTest::newRow(t) << QString::fromUtf8(t) << QString::fromUtf8(out) << QString::fromUtf8(r); };
        const char *q = "r.orden", *R = "r.titulo+'|'+f(r.fecha)+'|'+!!r.hora", *T = "r.orden+'|'+r.texto", *S = "r.orden+'|'+r.que+'|'+r.valor";
        o("Hola", q, "saludo"); o("¿Qué puedes hacer?", q, "ayuda"); o("¿Qué hora es?", q, "hora"); o("¿Qué día es hoy?", q, "fecha"); o("gracias", q, "gracias"); o("¡Feliz Navidad!", q, "fiesta"); o("hoy es mi cumpleaños", "r.orden+r.cumple", "fiestatrue");
        o("Pon un temporizador de 5 minutos", "r.orden+r.segundos", "temporizador300"); o("temporizador de una hora y media", "r.segundos", "5400"); o("temporizador de media hora", "r.segundos", "1800"); o("temporizador de 1 h 20 min", "r.segundos", "4800");
        o("cuenta atrás de 90 segundos", "r.segundos", "90"); o("cancela el temporizador", q, "temporizador-cancelar"); o("¿Cuánto queda del temporizador?", q, "temporizador-ver");
        o("Recuérdame comprar pan", R, "Comprar pan|-|false"); o("Recuérdame mañana a las 9 llamar a Óscar", R, "Llamar a Óscar|22/12 09:00|true"); o("recuérdame llamar a mamá a las 5", R, "Llamar a mamá|21/12 17:00|true");
        o("Recuérdame en 10 minutos sacar la pizza", R, "Sacar la pizza|21/12 09:51|true"); o("recuérdame el viernes a las 8 y media de la tarde que cene con Ana", R, "Cene con Ana|25/12 20:30|true"); o("recuérdame a las 9 estirar", R, "Estirar|21/12 21:00|true");
        o("recuérdame esta noche sacar la basura", R, "Sacar la basura|21/12 21:00|true"); o("recuérdame pasado mañana pagar", R, "Pagar|23/12 09:00|false"); o("recuérdame a la una menos cuarto comer", R, "Comer|21/12 12:45|true");
        o("Añade leche a la lista", R, "Leche|-|false"); o("añade comprar huevos a mis recordatorios", R, "Comprar huevos|-|false"); o("¿Qué recordatorios tengo?", q, "recordatorios");
        o("Crea un evento el 14 de febrero a las 21:30 Cena romántica", R, "Cena romántica|14/02 21:30|true"); o("Pon una reunión mañana a las 10 con Marta", R, "Reunión con Marta|22/12 10:00|true"); o("agéndame dentista el 7/1 a las 12", R, "Dentista|07/01 12:00|true"); o("crea un evento el jueves Examen", R, "Examen|24/12 09:00|false");
        o("¿Qué tengo mañana?", "r.orden+f(r.desde)+r.dias", "agenda22/12 09:001"); o("¿Qué tengo esta semana?", "r.orden+r.dias", "agenda7"); o("¿cuál es mi próximo evento?", "r.orden+r.uno", "agendatrue");
        o("¿Cuántos días faltan para Navidad?", "r.dias", "4"); o("¿cuánto falta para año nuevo?", "r.dias", "11"); o("¿cuántos días quedan para el 1 de febrero?", "r.dias", "42");
        o("Crea una nota que diga Ideas para el viaje", T, "nota|Ideas para el viaje"); o("Apunta que el código es 42", T, "nota|El código es 42");
        o("¿Cuánto es 15% de 80?", "r.expr", "(15/100*80)"); o("cuánto es doce por ocho", "r.expr", "12*8"); o("2+2", "r.expr", "2+2"); o("raíz cuadrada de 81", "r.expr", "(81^0,5)"); o("100 entre 4 más 3", "r.expr", "100/4+3");
        o("10 millas a km", "r.valor", "16,09 km"); o("¿Cuántos centímetros son 5 pulgadas?", "r.valor", "12,7 cm"); o("86 grados fahrenheit a celsius", "r.valor", "30 °C"); o("convierte 2 kilos en libras", "r.valor", "4,41 libras");
        o("¿Qué tiempo hace?", q, "tiempo"); o("¿Va a llover hoy?", "r.orden+r.lluvia", "tiempotrue");
        o("Sube el volumen", "r.orden+r.paso", "volumen0.1"); o("pon el volumen al 30%", "r.orden+r.valor", "volumen0.3"); o("silencia el sonido", "r.orden+r.silencio", "volumentrue"); o("baja el brillo", "r.orden+r.paso", "brillo-0.1"); o("brillo al máximo", "r.orden+r.valor", "brillo1");
        o("activa el modo oscuro", S, "ajuste|oscuro|true"); o("quita el modo oscuro", S, "ajuste|oscuro|false"); o("pon el modo claro", S, "ajuste|oscuro|false"); o("apaga el wifi", S, "ajuste|wifi|false"); o("enciende el Bluetooth", S, "ajuste|bluetooth|true"); o("activa no molestar", S, "ajuste|molestar|true");
        o("¿Cuánta batería queda?", q, "bateria"); o("bloquea la pantalla", "r.que", "bloquear"); o("apaga el ordenador", "r.que", "apagar"); o("haz una captura de pantalla", "r.que", "captura"); o("cierra sesión", "r.orden+r.que", "sistemasesion");
        o("siguiente canción", "r.que", "next"); o("pausa la música", "r.que", "play-pause"); o("¿qué canción suena?", "r.que", "titulo");
        o("busca recetas de paella en internet", T, "web|recetas de paella"); o("busca en Google Año Nuevo", T, "web|Año Nuevo"); o("Busca el archivo Presupuesto", T, "archivos|Presupuesto"); o("¿Dónde está la carpeta Facturas?", T, "archivos|Facturas");
        o("Abre Archivos", T, "abrir|Archivos"); o("abre la calculadora por favor", T, "abrir|calculadora"); o("cierra Notas", T, "cerrar|Notas"); o("¿Quién ganó el mundial?", q, "duda"); o("asdf", q, "nose"); o("   ", q, "nada");
    }
    void frases() { QFETCH(QString, t); QFETCH(QString, out); QFETCH(QString, r); QCOMPARE(ask(t, out), r); }
};
QTEST_GUILESS_MAIN(TstAsistente)
#include "tst_asistente.moc"
