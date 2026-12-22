#pragma once
#include <QByteArray>
#include <vector>

// Ejecutor mínimo de redes neuronales para una sola tarea: separar al sujeto de una foto (U²-Netp, Apache 2.0).
// Solo CPU, sin bibliotecas externas; el formato lo genera tools/modelos/onnx2bcnn.py.
class TinyNet {
public:
    static constexpr int Side = 320;                       // entrada: 3×320×320
    explicit TinyNet(const QByteArray &data) : m_data(data) {}
    std::vector<float> run(const std::vector<float> &input) const;   // vacío si el archivo no es válido
private:
    QByteArray m_data;
};
