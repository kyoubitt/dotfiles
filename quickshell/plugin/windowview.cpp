#include "windowview.h"
#include "picture.h"
#include <QSGGeometryNode>
#include <QSGMaterial>
#include <QSGRendererInterface>
#include <cstring>

class WindowMaterial : public QSGMaterial {
public:
    WindowMaterial() { setFlag(Blending); }
    QSGMaterialType *type() const override { static QSGMaterialType t; return &t; }
    QSGMaterialShader *createShader(QSGRendererInterface::RenderMode) const override;
    int compare(const QSGMaterial *o) const override { return this < o ? -1 : this > o ? 1 : 0; }
    QSGTexture *texture = nullptr; float crop[4] = { 0, 0, 1, 1 }, size[2] = {}, texel[2] = {}, radius = 0;
};
class WindowShader : public QSGMaterialShader {
public:
    WindowShader() { setShaderFileName(VertexStage, QStringLiteral(":/umbra-windows/window.vert.qsb")); setShaderFileName(FragmentStage, QStringLiteral(":/umbra-windows/window.frag.qsb")); }
    bool updateUniformData(RenderState &state, QSGMaterial *now, QSGMaterial *) override {
        auto *m = static_cast<WindowMaterial *>(now); char *b = state.uniformData()->data();
        const QMatrix4x4 matrix = state.combinedMatrix(); const float opacity = state.opacity();
        memcpy(b, matrix.constData(), 64); memcpy(b + 64, m->crop, 16); memcpy(b + 80, m->size, 8); memcpy(b + 88, m->texel, 8); memcpy(b + 96, &opacity, 4); memcpy(b + 100, &m->radius, 4);
        return true;
    }
    void updateSampledImage(RenderState &state, int binding, QSGTexture **texture, QSGMaterial *now, QSGMaterial *) override {
        if (binding != 1) return;
        auto *t = static_cast<WindowMaterial *>(now)->texture; t->commitTextureOperations(state.rhi(), state.resourceUpdateBatch()); *texture = t;
    }
};
QSGMaterialShader *WindowMaterial::createShader(QSGRendererInterface::RenderMode) const { return new WindowShader; }

struct WindowNode : QSGGeometryNode {
    WindowNode() : geometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), 4) { setGeometry(&geometry); setMaterial(&material); }
    QSGGeometry geometry; WindowMaterial material; std::unique_ptr<Picture> picture;
};

WindowView::WindowView(QQuickItem *parent) : QQuickItem(parent) {
    setFlag(ItemHasContents);
    connect(Caster::self(), &Caster::drew, this, &WindowView::take);
}
WindowView::~WindowView() { Caster::self()->leave(this); }
void WindowView::setTarget(qreal w) {
    if (w == m_target) return;
    m_target = w; m_shot = w > 0 ? Caster::self()->last(quint64(w)) : nullptr;
    emit targetChanged(); emit readyChanged(); ask(); update();
}
void WindowView::setLive(bool on) { if (on == m_live) return; m_live = on; emit liveChanged(); ask(); }
void WindowView::setRadius(qreal r) { if (r == m_radius) return; m_radius = r; emit radiusChanged(); update(); }
void WindowView::ask() { if (m_target > 0 && isVisible() && window()) Caster::self()->look(this, quint64(m_target), m_live); else Caster::self()->leave(this); }
void WindowView::take(quint64 w) {
    if (w != quint64(m_target)) return;
    const auto shot = Caster::self()->last(w);
    if (shot != m_shot) { m_shot = shot; emit readyChanged(); }
    update();
}
void WindowView::itemChange(ItemChange change, const ItemChangeData &data) {
    QQuickItem::itemChange(change, data);
    if (change == ItemVisibleHasChanged || change == ItemSceneChange) ask();
}
void WindowView::geometryChange(const QRectF &now, const QRectF &before) { QQuickItem::geometryChange(now, before); if (now.size() != before.size()) update(); }

QSGNode *WindowView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *node = static_cast<WindowNode *>(old);
    if (!m_shot || width() < 1 || height() < 1 || window()->rendererInterface()->graphicsApi() != QSGRendererInterface::OpenGL) { delete node; return nullptr; }
    if (!node) node = new WindowNode;
    if (!node->picture || node->picture->shot != m_shot) { node->picture = std::make_unique<Picture>(m_shot, window()); node->material.texture = node->picture->texture.get(); }
    if (!node->picture->texture) { delete node; return nullptr; }
    // it fills the item; what is too much is cut off at the sides, or at the foot
    const double want = width() / height(), have = double(m_shot->size.width()) / m_shot->size.height();
    const float cw = have > want ? float(want / have) : 1, ch = have > want ? 1 : float(have / want);
    auto &m = node->material;
    m.crop[0] = (1 - cw) / 2; m.crop[1] = 0; m.crop[2] = cw; m.crop[3] = ch;
    m.size[0] = float(width()); m.size[1] = float(height()); m.radius = float(std::min({ m_radius, width() / 2, height() / 2 }));
    m.texel[0] = cw / float(width()) / 3; m.texel[1] = ch / float(height()) / 3;
    QSGGeometry::updateTexturedRectGeometry(&node->geometry, QRectF(0, 0, width(), height()), QRectF(0, 0, 1, 1));
    node->markDirty(QSGNode::DirtyGeometry | QSGNode::DirtyMaterial);
    return node;
}
