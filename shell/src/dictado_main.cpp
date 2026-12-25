// bc-dictado <carpeta del modelo> [micrófono]: escucha el micrófono y escribe lo que entiende, línea a línea, sin internet.
//   N 0.42   volumen (veinte veces por segundo)      L          listo (el modelo ya está cargado; antes ya se guardaba lo dicho)
//   P texto  lo que va entendiendo                   T {json}   frase entendida, con el tiempo de cada palabra
//   E mic | E modelo | E motor                       F          fin
// Acaba al recibir «fin» o cerrarse la entrada. Va aparte del panel: el modelo ocupa memoria solo mientras se dicta.
// libvosk y libpulse-simple se cargan aquí mismo (dlopen): sin ellas, el resto de BC OS funciona igual.
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <dlfcn.h>
#include <mutex>
#include <string>
#include <thread>
#include <unistd.h>
#include <vector>

namespace {
constexpr int kRate = 16000, kChunk = 800;            // 50 ms
std::mutex outLock, lock; std::condition_variable more; std::deque<std::vector<int16_t>> queue_; std::atomic<bool> stop{false}; bool ended = false;
void say(const char *k, const std::string &s = {}) { std::lock_guard<std::mutex> g(outLock); fputs(k, stdout); if (!s.empty()) { fputc(' ', stdout); fwrite(s.data(), 1, s.size(), stdout); } fputc('\n', stdout); fflush(stdout); }
std::string flat(const char *json) { std::string r; if (json) for (const char *p = json; *p; ++p) r += *p == '\n' ? ' ' : *p; return r; }
// {"partial" : "texto"} → texto (vosk no pone más campos; solo escapa comillas y barras, que no salen en las palabras)
std::string partial(const char *json) { const std::string s = json ? json : ""; const auto a = s.find(':'), b = s.find('"', a), c = s.rfind('"'); return a == std::string::npos || c <= b ? "" : s.substr(b + 1, c - b - 1); }
void *open(std::initializer_list<const char *> names) { for (const char *n : names) if (n && *n) if (void *p = dlopen(n, RTLD_NOW | RTLD_LOCAL)) return p; return nullptr; }

void push(std::vector<int16_t> v) {
    double sum = 0; for (int16_t x : v) sum += double(x) * x;
    const double rms = std::sqrt(sum / v.size()) / 32768, db = 20 * std::log10(rms + 1e-6); char b[16]; snprintf(b, sizeof b, "%.2f", std::max(0.0, std::min(1.0, (db + 52) / 40))); say("N", b);
    { std::lock_guard<std::mutex> g(lock); queue_.push_back(std::move(v)); } more.notify_one();
}
void finished() { { std::lock_guard<std::mutex> g(lock); ended = true; } more.notify_one(); }

// Micrófono por PipeWire (interfaz «simple» de PulseAudio)
struct Spec { int format; uint32_t rate; uint8_t channels; }; struct Attr { uint32_t maxlength, tlength, prebuf, minreq, fragsize; };
std::string run(const char *cmd) { std::string r; if (FILE *p = popen(cmd, "r")) { char b[512]; while (size_t n = fread(b, 1, sizeof b, p)) r.append(b, n); pclose(p); } return r; }
// Sin micrófono, el sistema ofrece como entrada «lo que suena por los altavoces» (.monitor): eso no se dicta nunca. Devuelve
// false si no hay ninguno; si el elegido ya no está conectado, se usa otro. Sin pactl decide el propio sistema.
bool pick(std::string &want) {
    const std::string all = run("pactl list short sources 2>/dev/null"); if (all.empty()) return true;
    std::vector<std::string> real; size_t i = 0;
    while (i < all.size()) { size_t e = all.find('\n', i); if (e == std::string::npos) e = all.size(); const std::string l = all.substr(i, e - i); i = e + 1; const size_t a = l.find('\t'), b = l.find('\t', a + 1); if (a == std::string::npos || b == std::string::npos) continue;
                             const std::string n = l.substr(a + 1, b - a - 1); if (n.size() < 8 || n.compare(n.size() - 8, 8, ".monitor") != 0) real.push_back(n); }
    if (real.empty()) return false; const auto has = [&](const std::string &n) { for (const auto &r : real) if (r == n) return true; return false; };
    if (!want.empty() && has(want)) return true; std::string def = run("pactl get-default-source 2>/dev/null"); while (!def.empty() && (def.back() == '\n' || def.back() == ' ')) def.pop_back(); want = has(def) ? def : real.front(); return true;
}
void microphone(const char *asked) {
    std::string name = asked ? asked : ""; if (!pick(name)) { say("E", "mic"); finished(); return; } const char *source = name.c_str();
    void *l = open({"libpulse-simple.so.0", "libpulse-simple.so"});
    using New = void *(*)(const char *, const char *, int, const char *, const char *, const Spec *, const void *, const Attr *, int *); using Read = int (*)(void *, void *, size_t, int *); using Free = void (*)(void *);
    const auto make = l ? New(dlsym(l, "pa_simple_new")) : nullptr; const auto read = l ? Read(dlsym(l, "pa_simple_read")) : nullptr; const auto drop = l ? Free(dlsym(l, "pa_simple_free")) : nullptr;
    const Spec spec{3 /* s16le */, kRate, 1}; const Attr attr{uint32_t(-1), uint32_t(-1), uint32_t(-1), uint32_t(-1), kChunk * 2}; int err = 0;
    void *s = make && read && drop ? make(nullptr, "BC OS", 2 /* grabar */, source && *source ? source : nullptr, "Dictado", &spec, nullptr, &attr, &err) : nullptr;
    if (!s) { say("E", "mic"); finished(); return; }
    while (!stop) { std::vector<int16_t> v(kChunk); if (read(s, v.data(), v.size() * 2, &err) < 0) { say("E", "mic"); break; } push(std::move(v)); }
    finished(); drop(s);
}
// Pruebas: un archivo de 16 kHz, mono, s16le, al ritmo de verdad (o de golpe si BC_DICTADO_PRISA)
void recording(const char *file) {
    FILE *f = fopen(file, "rb"); if (!f) { say("E", "mic"); finished(); return; }
    const bool fast = getenv("BC_DICTADO_PRISA"); auto next = std::chrono::steady_clock::now();
    while (!stop) { std::vector<int16_t> v(kChunk); const size_t n = fread(v.data(), 2, v.size(), f); if (!n) { if (fast) break; } push(std::move(v)); if (!fast) std::this_thread::sleep_until(next += std::chrono::milliseconds(50)); }
    fclose(f); finished();
}
}

int main(int argc, char **argv) {
    if (argc < 2) { fputs("uso: bc-dictado <carpeta del modelo> [micrófono]\n", stderr); return 2; }
    void *l = open({getenv("BC_VOSK"), "libvosk.so", "/usr/lib/libvosk.so"}); if (!l) { fprintf(stderr, "%s\n", dlerror()); say("E", "motor"); return 1; }
#define F(name, ret, ...) const auto name = reinterpret_cast<ret (*)(__VA_ARGS__)>(dlsym(l, #name))
    F(vosk_set_log_level, void, int); F(vosk_model_new, void *, const char *); F(vosk_recognizer_new, void *, void *, float); F(vosk_recognizer_set_words, void, void *, int);
    F(vosk_recognizer_accept_waveform_s, int, void *, const short *, int); F(vosk_recognizer_result, const char *, void *); F(vosk_recognizer_partial_result, const char *, void *); F(vosk_recognizer_final_result, const char *, void *);
    if (!vosk_model_new || !vosk_recognizer_new || !vosk_recognizer_accept_waveform_s || !vosk_recognizer_result || !vosk_recognizer_partial_result || !vosk_recognizer_final_result) { say("E", "motor"); return 1; }
    if (vosk_set_log_level) vosk_set_log_level(-1);
    // Se escucha desde el primer instante: lo dicho mientras carga el modelo no se pierde
    const char *fake = getenv("BC_DICTADO_AUDIO"); std::thread ear(fake ? [](const char *p) { recording(p); } : [](const char *p) { microphone(p); }, fake ? fake : argc > 2 ? argv[2] : "");
    std::thread([] { char b[64]; while (true) { const ssize_t n = ::read(0, b, sizeof b); if (n <= 0 || memmem(b, size_t(n), "fin", 3)) break; } stop = true; }).detach();
    void *model = vosk_model_new(argv[1]), *rec = model ? vosk_recognizer_new(model, float(kRate)) : nullptr;
    if (!rec) { say("E", "modelo"); stop = true; ear.join(); return 1; }
    if (vosk_recognizer_set_words) vosk_recognizer_set_words(rec, 1);
    say("L"); std::string last; int count = 0;
    while (true) {
        std::vector<int16_t> v; { std::unique_lock<std::mutex> g(lock); more.wait(g, [] { return !queue_.empty() || ended; }); if (queue_.empty()) break; v = std::move(queue_.front()); queue_.pop_front(); }
        if (vosk_recognizer_accept_waveform_s(rec, v.data(), int(v.size()))) { say("T", flat(vosk_recognizer_result(rec))); last.clear(); }
        else if (++count % 2 == 0) if (const std::string p = partial(vosk_recognizer_partial_result(rec)); p != last) { last = p; say("P", p); }
    }
    say("T", flat(vosk_recognizer_final_result(rec))); say("F"); ear.join();
    _exit(0);                                              // el sistema recoge el modelo antes que libvosk
}
