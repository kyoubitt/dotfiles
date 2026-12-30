#include "grabber.h"
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#include <QDebug>
#include <drm_fourcc.h>
#include <pipewire/pipewire.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/dynamic.h>
#include <unistd.h>
#include <vector>

static constexpr int Widest = 960, Tallest = 720;           // the largest a picture is ever shown
static constexpr qint64 Pace = 33'000'000;                  // a live one: thirty a second are enough

Shot::~Shot() { for (int i = 0; i < planes; i++) if (fd[i] >= 0) ::close(fd[i]); }

struct Source { EGLImageKHR image = EGL_NO_IMAGE_KHR; GLuint tex = 0, fbo = 0; };
struct Stream {
    GrabberPrivate *d; quint64 window; bool live;
    pw_stream *stream = nullptr; spa_hook hook {}; spa_source *timer = nullptr;
    int w = 0, h = 0; quint32 format = 0; quint64 modifier = 0;
    GLuint tex = 0, fbo = 0; EGLImageKHR image = EGL_NO_IMAGE_KHR; ShotPtr shot;
    pw_buffer *held = nullptr; qint64 last = 0;
    std::vector<Source *> images;
};
struct GrabberPrivate {
    Grabber *q; pw_thread_loop *loop = nullptr; pw_context *context = nullptr; pw_core *core = nullptr;
    EGLDisplay egl = EGL_NO_DISPLAY; EGLContext gl = EGL_NO_CONTEXT; bool ready = false;
    std::vector<EGLuint64KHR> modifiers; QHash<quint64, Stream *> streams;
    PFNEGLCREATEIMAGEKHRPROC createImage = nullptr; PFNEGLDESTROYIMAGEKHRPROC destroyImage = nullptr;
    PFNEGLQUERYDMABUFMODIFIERSEXTPROC queryModifiers = nullptr; PFNGLEGLIMAGETARGETTEXTURE2DOESPROC target = nullptr;
    PFNEGLEXPORTDMABUFIMAGEQUERYMESAPROC exportQuery = nullptr; PFNEGLEXPORTDMABUFIMAGEMESAPROC exportImage = nullptr;

    // The context follows the thread that draws. PipeWire may run the very first call in the caller's thread, so it is let go there again.
    void use() { if (eglGetCurrentContext() != gl) { eglBindAPI(EGL_OPENGL_ES_API); eglMakeCurrent(egl, EGL_NO_SURFACE, EGL_NO_SURFACE, gl); } }
    bool startGl() {
        const auto display = eglGetCurrentDisplay(); const auto context = eglGetCurrentContext(); const auto to = eglGetCurrentSurface(EGL_DRAW), from = eglGetCurrentSurface(EGL_READ);
        const bool ok = makeGl();
        if (egl != EGL_NO_DISPLAY) eglMakeCurrent(egl, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (context != EGL_NO_CONTEXT) eglMakeCurrent(display, to, from, context);
        return ok;
    }
    bool makeGl() {
        egl = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr);
        if (egl == EGL_NO_DISPLAY || !eglInitialize(egl, nullptr, nullptr) || !eglBindAPI(EGL_OPENGL_ES_API)) return false;
        const EGLint want[] = { EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE };
        gl = eglCreateContext(egl, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, want);
        if (gl == EGL_NO_CONTEXT || !eglMakeCurrent(egl, EGL_NO_SURFACE, EGL_NO_SURFACE, gl)) return false;
        auto get = [](auto &f, const char *name) { f = reinterpret_cast<std::decay_t<decltype(f)>>(eglGetProcAddress(name)); return f != nullptr; };
        if (!get(createImage, "eglCreateImageKHR") || !get(destroyImage, "eglDestroyImageKHR") || !get(queryModifiers, "eglQueryDmaBufModifiersEXT")
            || !get(target, "glEGLImageTargetTexture2DOES") || !get(exportQuery, "eglExportDMABUFImageQueryMESA") || !get(exportImage, "eglExportDMABUFImageMESA")) return false;
        EGLint n = 0; queryModifiers(egl, DRM_FORMAT_ARGB8888, 0, nullptr, nullptr, &n);
        std::vector<EGLuint64KHR> all(n); std::vector<EGLBoolean> outside(n);
        queryModifiers(egl, DRM_FORMAT_ARGB8888, n, all.data(), outside.data(), &n);
        for (int i = 0; i < n; i++) if (!outside[i]) modifiers.push_back(all[i]);
        return !modifiers.empty();
    }
    void drop(Stream *s) {
        if (s->held) { pw_stream_queue_buffer(s->stream, s->held); s->held = nullptr; }
        if (s->timer) pw_loop_destroy_source(pw_thread_loop_get_loop(loop), s->timer);
        spa_hook_remove(&s->hook); pw_stream_disconnect(s->stream);
        // the listener is gone, so the frames' own images go here
        pw_stream_destroy(s->stream);
        for (Source *b : s->images) freeSource(b);
        if (s->fbo) glDeleteFramebuffers(1, &s->fbo);
        if (s->tex) glDeleteTextures(1, &s->tex);
        if (s->image != EGL_NO_IMAGE_KHR) destroyImage(egl, s->image);
        delete s;
    }
    void freeSource(Source *b) {
        if (b->fbo) glDeleteFramebuffers(1, &b->fbo);
        if (b->tex) glDeleteTextures(1, &b->tex);
        if (b->image != EGL_NO_IMAGE_KHR) destroyImage(egl, b->image);
        delete b;
    }
};

static GLuint framebuffer(GLuint tex) {
    GLuint f; glGenFramebuffers(1, &f); glBindFramebuffer(GL_FRAMEBUFFER, f);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
    const bool ok = glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE; glBindFramebuffer(GL_FRAMEBUFFER, 0);
    if (!ok) { glDeleteFramebuffers(1, &f); return 0; }
    return f;
}

// One of niri's buffers, as something that can be drawn from.
static void added(void *data, pw_buffer *b) {
    auto *s = static_cast<Stream *>(data); auto *d = s->d; auto *spa = b->buffer;
    auto *src = new Source; b->user_data = src; s->images.push_back(src);
    if (spa->n_datas < 1 || spa->datas[0].type != SPA_DATA_DmaBuf) return;
    static const EGLint F[4] = { EGL_DMA_BUF_PLANE0_FD_EXT, EGL_DMA_BUF_PLANE1_FD_EXT, EGL_DMA_BUF_PLANE2_FD_EXT, EGL_DMA_BUF_PLANE3_FD_EXT },
        O[4] = { EGL_DMA_BUF_PLANE0_OFFSET_EXT, EGL_DMA_BUF_PLANE1_OFFSET_EXT, EGL_DMA_BUF_PLANE2_OFFSET_EXT, EGL_DMA_BUF_PLANE3_OFFSET_EXT },
        P[4] = { EGL_DMA_BUF_PLANE0_PITCH_EXT, EGL_DMA_BUF_PLANE1_PITCH_EXT, EGL_DMA_BUF_PLANE2_PITCH_EXT, EGL_DMA_BUF_PLANE3_PITCH_EXT },
        L[4] = { EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, EGL_DMA_BUF_PLANE1_MODIFIER_LO_EXT, EGL_DMA_BUF_PLANE2_MODIFIER_LO_EXT, EGL_DMA_BUF_PLANE3_MODIFIER_LO_EXT },
        H[4] = { EGL_DMA_BUF_PLANE0_MODIFIER_HI_EXT, EGL_DMA_BUF_PLANE1_MODIFIER_HI_EXT, EGL_DMA_BUF_PLANE2_MODIFIER_HI_EXT, EGL_DMA_BUF_PLANE3_MODIFIER_HI_EXT };
    const EGLint four = s->format == SPA_VIDEO_FORMAT_BGRx ? DRM_FORMAT_XRGB8888 : DRM_FORMAT_ARGB8888;
    std::vector<EGLint> a { EGL_WIDTH, s->w, EGL_HEIGHT, s->h, EGL_LINUX_DRM_FOURCC_EXT, four };
    for (uint i = 0; i < spa->n_datas && i < 4; i++) {
        a.insert(a.end(), { F[i], EGLint(spa->datas[i].fd), O[i], EGLint(spa->datas[i].chunk->offset), P[i], EGLint(spa->datas[i].chunk->stride) });
        if (s->modifier != DRM_FORMAT_MOD_INVALID) a.insert(a.end(), { L[i], EGLint(s->modifier & 0xffffffff), H[i], EGLint(s->modifier >> 32) });
    }
    a.push_back(EGL_NONE);
    src->image = d->createImage(d->egl, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, nullptr, a.data());
    if (src->image == EGL_NO_IMAGE_KHR) { qWarning("Umbra.Windows: a frame could not be used (%x)", eglGetError()); return; }
    glGenTextures(1, &src->tex); glBindTexture(GL_TEXTURE_2D, src->tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    d->target(GL_TEXTURE_2D, src->image); src->fbo = framebuffer(src->tex);
}
static void removed(void *data, pw_buffer *b) {
    auto *s = static_cast<Stream *>(data); auto *src = static_cast<Source *>(b->user_data);
    if (s->held == b) s->held = nullptr;
    if (src) { std::erase(s->images, src); s->d->freeSource(src); b->user_data = nullptr; }
}

// The small picture's own place in graphics memory; made anew when the window changes its size.
static bool room(Stream *s) {
    auto *d = s->d;
    const double k = std::min({ 1.0, double(Widest) / s->w, double(Tallest) / s->h });
    const QSize size(std::max(1, qRound(s->w * k)), std::max(1, qRound(s->h * k)));
    if (s->shot && s->shot->size == size && s->shot->full == QSize(s->w, s->h)) return true;
    if (s->fbo) glDeleteFramebuffers(1, &s->fbo);
    if (s->tex) glDeleteTextures(1, &s->tex);
    if (s->image != EGL_NO_IMAGE_KHR) d->destroyImage(d->egl, s->image);
    s->fbo = s->tex = 0; s->image = EGL_NO_IMAGE_KHR; s->shot.reset();
    glGenTextures(1, &s->tex); glBindTexture(GL_TEXTURE_2D, s->tex);
    glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, size.width(), size.height());
    if (!(s->fbo = framebuffer(s->tex))) return false;
    s->image = d->createImage(d->egl, d->gl, EGL_GL_TEXTURE_2D_KHR, reinterpret_cast<EGLClientBuffer>(quintptr(s->tex)), nullptr);
    if (s->image == EGL_NO_IMAGE_KHR) return false;
    auto shot = std::make_shared<Shot>(); EGLuint64KHR mods[4] = {}; int n = 0;
    if (!d->exportQuery(d->egl, s->image, &shot->fourcc, &n, mods) || n < 1 || n > 4) return false;
    if (!d->exportImage(d->egl, s->image, shot->fd, shot->stride, shot->offset)) return false;
    // planes may share one file
    for (int i = 1; i < n; i++) if (shot->fd[i] < 0) shot->fd[i] = dup(shot->fd[0]);
    shot->planes = n; shot->modifier = mods[0]; shot->size = size; shot->full = QSize(s->w, s->h); s->shot = shot;
    return true;
}

static qint64 clockNow() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1'000'000'000ll + t.tv_nsec; }
static void draw(Stream *s) {
    auto *d = s->d; auto *b = s->held; s->held = nullptr;
    auto *src = b ? static_cast<Source *>(b->user_data) : nullptr;
    const bool ok = src && src->fbo && room(s);
    if (ok) {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, src->fbo); glBindFramebuffer(GL_DRAW_FRAMEBUFFER, s->fbo);
        glBlitFramebuffer(0, 0, s->w, s->h, 0, 0, s->shot->size.width(), s->shot->size.height(), GL_COLOR_BUFFER_BIT, GL_LINEAR);
        glFlush(); s->last = clockNow();
    }
    if (b) pw_stream_queue_buffer(s->stream, b);
    if (ok) emit d->q->drew(s->window, s->shot);
}
static void later(void *data, uint64_t) { auto *s = static_cast<Stream *>(data); if (s->held) draw(s); }
static void process(void *data) {
    auto *s = static_cast<Stream *>(data);
    while (auto *b = pw_stream_dequeue_buffer(s->stream)) {              // only the newest counts
        auto *h = static_cast<spa_meta_header *>(spa_buffer_find_meta_data(b->buffer, SPA_META_Header, sizeof(spa_meta_header)));
        if ((h && (h->flags & SPA_META_HEADER_FLAG_CORRUPTED)) || (b->buffer->datas[0].chunk->flags & SPA_CHUNK_FLAG_CORRUPTED)) { pw_stream_queue_buffer(s->stream, b); continue; }
        if (s->held) pw_stream_queue_buffer(s->stream, s->held);
        s->held = b;
    }
    if (!s->held || (!s->live && s->last)) return;
    const qint64 wait = s->last ? Pace - (clockNow() - s->last) : 0;
    if (wait <= 0) { draw(s); return; }
    timespec t { 0, long(wait) }; pw_loop_update_timer(pw_thread_loop_get_loop(s->d->loop), s->timer, &t, nullptr, false);
}
static void changed(void *data, uint32_t id, const spa_pod *param) {
    auto *s = static_cast<Stream *>(data);
    if (!param || id != SPA_PARAM_Format) return;
    spa_video_info_raw raw {}; if (spa_format_video_raw_parse(param, &raw) < 0) return;
    s->w = raw.size.width; s->h = raw.size.height; s->format = raw.format;
    s->modifier = spa_pod_find_prop(param, nullptr, SPA_FORMAT_VIDEO_modifier) ? raw.modifier : DRM_FORMAT_MOD_INVALID;
    uint8_t mem[512]; spa_pod_builder b = SPA_POD_BUILDER_INIT(mem, sizeof mem);
    const spa_pod *p[2] = {
        static_cast<spa_pod *>(spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_ParamBuffers, SPA_PARAM_Buffers, SPA_PARAM_BUFFERS_buffers, SPA_POD_CHOICE_RANGE_Int(3, 2, 6), SPA_PARAM_BUFFERS_dataType, SPA_POD_CHOICE_FLAGS_Int(1 << SPA_DATA_DmaBuf))),
        static_cast<spa_pod *>(spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_ParamMeta, SPA_PARAM_Meta, SPA_PARAM_META_type, SPA_POD_Id(SPA_META_Header), SPA_PARAM_META_size, SPA_POD_Int(sizeof(spa_meta_header))))
    };
    pw_stream_update_params(s->stream, p, 2);
}
static void state(void *data, pw_stream_state, pw_stream_state now, const char *error) {
    auto *s = static_cast<Stream *>(data);
    if (now == PW_STREAM_STATE_ERROR) { qWarning("Umbra.Windows: %s", error ? error : "a stream broke off"); emit s->d->q->lost(s->window); }
}
static const pw_stream_events events = [] {
    pw_stream_events e {}; e.version = PW_VERSION_STREAM_EVENTS; e.state_changed = state; e.param_changed = changed; e.add_buffer = added; e.remove_buffer = removed; e.process = process; return e;
}();

static const spa_pod *offer(spa_pod_builder *b, const std::vector<EGLuint64KHR> &mods) {
    spa_pod_frame f[2]; const spa_rectangle size { 1280, 720 }, least { 1, 1 }, most { 16384, 16384 }; const spa_fraction any { 0, 1 }, slow { 0, 1 }, fast { 1000, 1 }, good { 60, 1 };
    spa_pod_builder_push_object(b, &f[0], SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat);
    spa_pod_builder_add(b, SPA_FORMAT_mediaType, SPA_POD_Id(SPA_MEDIA_TYPE_video), SPA_FORMAT_mediaSubtype, SPA_POD_Id(SPA_MEDIA_SUBTYPE_raw),
        SPA_FORMAT_VIDEO_format, SPA_POD_CHOICE_ENUM_Id(3, SPA_VIDEO_FORMAT_BGRA, SPA_VIDEO_FORMAT_BGRA, SPA_VIDEO_FORMAT_BGRx), 0);
    spa_pod_builder_prop(b, SPA_FORMAT_VIDEO_modifier, SPA_POD_PROP_FLAG_MANDATORY | SPA_POD_PROP_FLAG_DONT_FIXATE);
    spa_pod_builder_push_choice(b, &f[1], SPA_CHOICE_Enum, 0);
    spa_pod_builder_long(b, int64_t(mods[0])); for (auto m : mods) spa_pod_builder_long(b, int64_t(m));
    spa_pod_builder_pop(b, &f[1]);
    spa_pod_builder_add(b, SPA_FORMAT_VIDEO_size, SPA_POD_CHOICE_RANGE_Rectangle(&size, &least, &most), SPA_FORMAT_VIDEO_framerate, SPA_POD_Fraction(&any),
        SPA_FORMAT_VIDEO_maxFramerate, SPA_POD_CHOICE_RANGE_Fraction(&good, &slow, &fast), 0);
    return static_cast<spa_pod *>(spa_pod_builder_pop(b, &f[0]));
}

template<class F> static void inside(GrabberPrivate *d, F f) {
    auto *run = new F(std::move(f));
    pw_loop_invoke(pw_thread_loop_get_loop(d->loop), [](spa_loop *, bool, uint32_t, const void *, size_t, void *p) { auto *g = static_cast<F *>(p); (*g)(); delete g; return 0; }, 0, nullptr, 0, false, run);
}

Grabber::Grabber(QObject *parent) : QObject(parent), d(new GrabberPrivate { this }) {
    qRegisterMetaType<ShotPtr>(); pw_init(nullptr, nullptr);
    d->loop = pw_thread_loop_new("umbra-windows", nullptr);
    if (!d->loop) return;
    d->context = pw_context_new(pw_thread_loop_get_loop(d->loop), nullptr, 0);
    if (!d->context || pw_thread_loop_start(d->loop) < 0) return;
    pw_thread_loop_lock(d->loop);
    d->core = pw_context_connect(d->context, nullptr, 0);
    pw_thread_loop_unlock(d->loop);
    if (!d->core) { qWarning("Umbra.Windows: PipeWire does not answer"); return; }
    pw_loop_invoke(pw_thread_loop_get_loop(d->loop), [](spa_loop *, bool, uint32_t, const void *, size_t, void *p) { auto *d = static_cast<GrabberPrivate *>(p); d->ready = d->startGl(); return 0; }, 0, nullptr, 0, true, d.get());
    if (!d->ready) qWarning("Umbra.Windows: the graphics card can't share pictures (%x)", eglGetError());
}
Grabber::~Grabber() {
    if (!d->loop) return;
    if (d->ready) pw_loop_invoke(pw_thread_loop_get_loop(d->loop), [](spa_loop *, bool, uint32_t, const void *, size_t, void *p) {
        auto *d = static_cast<GrabberPrivate *>(p); d->use(); for (auto *s : std::as_const(d->streams)) d->drop(s); d->streams.clear();
        eglMakeCurrent(d->egl, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT); eglDestroyContext(d->egl, d->gl); return 0; }, 0, nullptr, 0, true, d.get());
    pw_thread_loop_stop(d->loop);
    if (d->core) pw_core_disconnect(d->core);
    if (d->context) pw_context_destroy(d->context);
    pw_thread_loop_destroy(d->loop);
}
bool Grabber::works() const { return d->ready; }
void Grabber::open(quint64 window, uint node, bool live) {
    inside(d.get(), [d = d.get(), window, node, live] {
        d->use();
        if (auto *old = d->streams.take(window)) d->drop(old);
        auto *s = new Stream { d, window, live }; d->streams.insert(window, s);
        s->stream = pw_stream_new(d->core, "umbra-window", pw_properties_new(PW_KEY_MEDIA_TYPE, "Video", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Screen", nullptr));
        s->timer = pw_loop_add_timer(pw_thread_loop_get_loop(d->loop), later, s);
        pw_stream_add_listener(s->stream, &s->hook, &events, s);
        std::vector<uint8_t> mem(4096 + d->modifiers.size() * 16); spa_pod_builder b = SPA_POD_BUILDER_INIT(mem.data(), uint32_t(mem.size()));
        const spa_pod *p[1] = { offer(&b, d->modifiers) };
        if (pw_stream_connect(s->stream, PW_DIRECTION_INPUT, node, pw_stream_flags(PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_DONT_RECONNECT), p, 1) < 0) emit d->q->lost(window);
    });
}
void Grabber::setLive(quint64 window, bool live) { inside(d.get(), [d = d.get(), window, live] { if (auto *s = d->streams.value(window)) s->live = live; }); }
void Grabber::close(quint64 window) { inside(d.get(), [d = d.get(), window] { d->use(); if (auto *s = d->streams.take(window)) d->drop(s); }); }
