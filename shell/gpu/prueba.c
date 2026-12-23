/* bc-prueba-gpu: cuánto tarda la gráfica en componer un fotograma de 1920×1080 parecido a los del escritorio (cuatro
 * capas a pantalla completa y dos pasadas de desenfoque). Sin ventana ni pantalla: EGL sobre el dispositivo.
 * Salida: «<ms por fotograma> <nombre del renderizador>». Código 1 si no hay OpenGL ES 2 utilizable. Tarda ~0,4 s. */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

#ifndef EGL_PLATFORM_DEVICE_EXT
#define EGL_PLATFORM_DEVICE_EXT 0x313F
#endif
#ifndef EGL_PLATFORM_SURFACELESS_MESA
#define EGL_PLATFORM_SURFACELESS_MESA 0x31DD
#endif
#define W 1920
#define H 1080

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }

static int start(EGLDisplay d) {
    static const EGLint ca[] = {EGL_SURFACE_TYPE, 0, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT, EGL_NONE};
    static const EGLint xa[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE};
    EGLConfig c; EGLint n = 0;
    if (d == EGL_NO_DISPLAY || !eglInitialize(d, NULL, NULL)) return 0;
    eglBindAPI(EGL_OPENGL_ES_API);
    if (!eglChooseConfig(d, ca, &c, 1, &n) || n < 1) return 0;
    EGLContext x = eglCreateContext(d, c, EGL_NO_CONTEXT, xa);
    return x != EGL_NO_CONTEXT && eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, x);
}
static int software(void) {
    const char *r = (const char *)glGetString(GL_RENDERER);
    return !r || strstr(r, "llvmpipe") || strstr(r, "softpipe") || strstr(r, "swrast");
}
static int context(int soft) {
    PFNEGLGETPLATFORMDISPLAYEXTPROC get = (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
    PFNEGLQUERYDEVICESEXTPROC list = (PFNEGLQUERYDEVICESEXTPROC)eglGetProcAddress("eglQueryDevicesEXT");
    if (!get) return 0;
    if (list) {
        EGLDeviceEXT dev[8]; EGLint n = 0;
        if (list(8, dev, &n)) for (int i = 0; i < n; ++i) {
            EGLDisplay d = get(EGL_PLATFORM_DEVICE_EXT, dev[i], NULL);
            if (start(d) && (soft || !software())) return 1;
        }
    }
    return start(get(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, NULL)) && (soft || !software());
}
static GLuint program(const char *fs) {
    static const char *vs = "attribute vec2 p; varying vec2 t; void main() { t = p * 0.5 + 0.5; gl_Position = vec4(p, 0.0, 1.0); }";
    GLuint pr = glCreateProgram(), v = glCreateShader(GL_VERTEX_SHADER), f = glCreateShader(GL_FRAGMENT_SHADER); GLint ok = 0;
    glShaderSource(v, 1, &vs, NULL); glCompileShader(v); glShaderSource(f, 1, &fs, NULL); glCompileShader(f);
    glAttachShader(pr, v); glAttachShader(pr, f); glBindAttribLocation(pr, 0, "p"); glLinkProgram(pr);
    glGetProgramiv(pr, GL_LINK_STATUS, &ok);
    return ok ? pr : 0;
}
static void target(GLuint *tex, GLuint *fbo, int w, int h) {
    glGenTextures(1, tex); glBindTexture(GL_TEXTURE_2D, *tex);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glGenFramebuffers(1, fbo); glBindFramebuffer(GL_FRAMEBUFFER, *fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, *tex, 0);
}
static void pass(GLuint prog, GLuint src, GLuint dst, int w, int h) {
    glBindFramebuffer(GL_FRAMEBUFFER, dst); glViewport(0, 0, w, h);
    glUseProgram(prog); glBindTexture(GL_TEXTURE_2D, src);
    glUniform2f(glGetUniformLocation(prog, "d"), 1.5f / w, 1.5f / h);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
}

int main(int argc, char **argv) {
    static const GLfloat quad[] = {-1, -1, 1, -1, -1, 1, 1, 1};
    if (!context(argc > 1 && !strcmp(argv[1], "--software"))) return 1;
    GLuint copy = program("precision mediump float; varying vec2 t; uniform sampler2D s; void main() { gl_FragColor = texture2D(s, t) * 0.8; }");
    GLuint blur = program("precision mediump float; varying vec2 t; uniform sampler2D s; uniform vec2 d; void main() {"
                          "vec4 c = texture2D(s, t) * 4.0; c += texture2D(s, t + d) + texture2D(s, t - d) + texture2D(s, t + vec2(d.x, -d.y)) + texture2D(s, t + vec2(-d.x, d.y));"
                          "gl_FragColor = c / 8.0; }");
    if (!copy || !blur) return 1;
    GLuint t0, f0, t1, f1, t2, f2, t3, f3;
    target(&t0, &f0, W, H); target(&t1, &f1, W, H); target(&t2, &f2, W / 2, H / 2); target(&t3, &f3, W / 4, H / 4);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) return 1;
    glEnableVertexAttribArray(0); glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, quad);
    glBindFramebuffer(GL_FRAMEBUFFER, f0); glClearColor(0.2f, 0.4f, 0.8f, 1); glClear(GL_COLOR_BUFFER_BIT);
    const double t = now(); double from = 0; int n = 0;
    while (1) {
        glDisable(GL_BLEND);
        pass(blur, t0, f2, W / 2, H / 2); pass(blur, t2, f3, W / 4, H / 4); pass(blur, t3, f2, W / 2, H / 2); pass(blur, t2, f1, W, H);
        glEnable(GL_BLEND); glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        for (int i = 0; i < 4; ++i) pass(copy, t0, f1, W, H);
        glFinish();
        const double k = now() - t;
        if (from == 0) { if (k > 120) from = k; }           /* los primeros calientan: la gráfica sube de frecuencia */
        else { ++n; if (k - from > 250 && n > 1) { printf("%.2f %s\n", (k - from) / n, glGetString(GL_RENDERER)); return 0; } }
    }
}
