#pragma once
#include "grabber.h"
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QQuickWindow>
#include <QSGTexture>
#include <vector>

#ifndef GL_TEXTURE_2D
#define GL_TEXTURE_2D 0x0DE1
#endif

// The small picture as a texture of the window that draws it. It looks at the worker's own memory, so a new frame needs nothing here.
struct Picture {
    ShotPtr shot; GLuint id = 0; EGLImageKHR image = EGL_NO_IMAGE_KHR; EGLDisplay egl = EGL_NO_DISPLAY; std::unique_ptr<QSGTexture> texture;
    explicit Picture(ShotPtr s, QQuickWindow *window) : shot(std::move(s)) {
        auto *gl = QOpenGLContext::currentContext(); egl = eglGetCurrentDisplay();
        static const auto create = reinterpret_cast<PFNEGLCREATEIMAGEKHRPROC>(eglGetProcAddress("eglCreateImageKHR"));
        using Target = void (*)(GLenum, void *); static const auto target = reinterpret_cast<Target>(eglGetProcAddress("glEGLImageTargetTexture2DOES"));
        if (!gl || egl == EGL_NO_DISPLAY || !create || !target) return;
        std::vector<EGLint> a { EGL_WIDTH, shot->size.width(), EGL_HEIGHT, shot->size.height(), EGL_LINUX_DRM_FOURCC_EXT, shot->fourcc };
        static const EGLint F[4] = { EGL_DMA_BUF_PLANE0_FD_EXT, EGL_DMA_BUF_PLANE1_FD_EXT, EGL_DMA_BUF_PLANE2_FD_EXT, EGL_DMA_BUF_PLANE3_FD_EXT };
        for (int i = 0; i < shot->planes; i++) {
            const EGLint f = F[i];      // offset and stride follow each file's number
            a.insert(a.end(), { f, shot->fd[i], f + 1, shot->offset[i], f + 2, shot->stride[i] });
            static const EGLint L[4] = { EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, EGL_DMA_BUF_PLANE1_MODIFIER_LO_EXT, EGL_DMA_BUF_PLANE2_MODIFIER_LO_EXT, EGL_DMA_BUF_PLANE3_MODIFIER_LO_EXT };
            if (shot->modifier != 0x00ffffffffffffffull) a.insert(a.end(), { L[i], EGLint(shot->modifier & 0xffffffff), L[i] + 1, EGLint(shot->modifier >> 32) });
        }
        a.push_back(EGL_NONE);
        image = create(egl, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, nullptr, a.data());
        if (image == EGL_NO_IMAGE_KHR) { qWarning("Umbra.Windows: a picture could not be shown (%x)", eglGetError()); return; }
        auto *f = gl->functions(); GLint before = 0; f->glGetIntegerv(GL_TEXTURE_BINDING_2D, &before);
        f->glGenTextures(1, &id); f->glBindTexture(GL_TEXTURE_2D, id);
        f->glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); f->glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        target(GL_TEXTURE_2D, image); f->glBindTexture(GL_TEXTURE_2D, before);
        texture.reset(QNativeInterface::QSGOpenGLTexture::fromNative(id, window, shot->size, QQuickWindow::TextureHasAlphaChannel));
        texture->setFiltering(QSGTexture::Linear); texture->setHorizontalWrapMode(QSGTexture::ClampToEdge); texture->setVerticalWrapMode(QSGTexture::ClampToEdge);
    }
    ~Picture() {
        texture.reset();
        if (id && QOpenGLContext::currentContext()) QOpenGLContext::currentContext()->functions()->glDeleteTextures(1, &id);
        static const auto destroy = reinterpret_cast<PFNEGLDESTROYIMAGEKHRPROC>(eglGetProcAddress("eglDestroyImageKHR"));
        if (image != EGL_NO_IMAGE_KHR && destroy) destroy(egl, image);
    }
};
