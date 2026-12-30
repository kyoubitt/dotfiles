#include "flipview.h"
#include <QGuiApplication>
#include "picture.h"
#include <QImageReader>
#include <QPointer>
#include <QPolygonF>
#include <QSGImageNode>
#include <QSGMaterial>
#include <QSGRendererInterface>
#include <QThreadPool>
#include <QUrl>
#include <algorithm>
#include <cmath>
#include <cstring>

static QHash<QString, QImage> s_icons;                          // what apps look like, by the name of their icon
static constexpr double Edge = 3;                               // room round a card for its smooth edge

// ---- drawing
class CardMaterial : public QSGMaterial {
public:
    CardMaterial() { setFlag(Blending); setFlag(RequiresFullMatrix); setFlag(NoBatching); }
    QSGMaterialType *type() const override { static QSGMaterialType t; return &t; }
    QSGMaterialShader *createShader(QSGRendererInterface::RenderMode) const override;
    int compare(const QSGMaterial *o) const override { return this < o ? -1 : this > o ? 1 : 0; }
    QSGTexture *texture = nullptr;
    struct { float crop[4] = { 0, 0, 1, 1 }, base[4] = {}, size[2] = {}, opacity = 1, radius = 0, dim = 0, lit = 0, shown = 0; } v;
};
class CardShader : public QSGMaterialShader {
public:
    CardShader() { setShaderFileName(VertexStage, QStringLiteral(":/umbra-windows/card.vert.qsb")); setShaderFileName(FragmentStage, QStringLiteral(":/umbra-windows/card.frag.qsb")); }
    bool updateUniformData(RenderState &state, QSGMaterial *now, QSGMaterial *) override {
        auto v = static_cast<CardMaterial *>(now)->v; v.opacity = state.opacity();
        const QMatrix4x4 matrix = state.combinedMatrix(); char *b = state.uniformData()->data();
        memcpy(b, matrix.constData(), 64); memcpy(b + 64, &v, sizeof v);
        return true;
    }
    void updateSampledImage(RenderState &state, int binding, QSGTexture **texture, QSGMaterial *now, QSGMaterial *) override {
        if (binding != 1) return;
        auto *t = static_cast<CardMaterial *>(now)->texture; t->commitTextureOperations(state.rhi(), state.resourceUpdateBatch()); *texture = t;
    }
};
QSGMaterialShader *CardMaterial::createShader(QSGRendererInterface::RenderMode) const { return new CardShader; }

struct CardNode : QSGOpacityNode {
    CardNode() : geometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), 4) { face.setGeometry(&geometry); face.setMaterial(&material); for (QSGNode *n : { static_cast<QSGNode *>(&face), static_cast<QSGNode *>(&turned) }) n->setFlag(OwnedByParent, false); turned.appendChildNode(&face); appendChildNode(&turned); }
    ~CardNode() override { turned.removeAllChildNodes(); removeAllChildNodes(); delete sign; }
    QSGTransformNode turned; QSGGeometry geometry; CardMaterial material; QSGGeometryNode face; QSGImageNode *sign = nullptr; std::unique_ptr<Picture> picture; std::unique_ptr<QSGTexture> still; qint64 stillKey = 0;
};
struct FlipRoot : QSGNode {
    ~FlipRoot() override { removeAllChildNodes(); qDeleteAll(cards); qDeleteAll(icons); delete blank; }
    QHash<quint64, CardNode *> cards; QHash<QString, QSGTexture *> icons; QSGTexture *blank = nullptr; QList<quint64> order;
};

QSGNode *FlipView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *root = static_cast<FlipRoot *>(old); m_frames++;
    if (!root) root = new FlipRoot;
    if (!root->blank) { QImage i(1, 1, QImage::Format_RGBA8888_Premultiplied); i.fill(Qt::transparent); root->blank = window()->createTextureFromImage(i); }
    const bool gl = window()->rendererInterface()->graphicsApi() == QSGRendererInterface::OpenGL;
    QList<quint64> order;
    for (int i : std::as_const(m_order)) {
        const Card &c = m_cards[i]; order << c.id;
        auto *&n = root->cards[c.id];
        if (!n) { n = new CardNode; n->setFlag(QSGNode::OwnedByParent, false); }
        n->setOpacity(c.opacity); n->turned.setMatrix(c.place);
        const double w = c.size.width(), h = c.size.height();
        auto &m = n->material; auto &v = m.v;
        if (gl && c.shot && (!n->picture || n->picture->shot != c.shot)) n->picture = std::make_unique<Picture>(c.shot, window());
        if (!c.shot && !c.image.isNull() && n->stillKey != c.image.cacheKey()) { n->still.reset(window()->createTextureFromImage(c.image)); n->still->setFiltering(QSGTexture::Linear); n->stillKey = c.image.cacheKey(); }
        QSGTexture *seen = n->picture && n->picture->texture ? n->picture->texture.get() : n->still.get();
        const bool has = seen; m.texture = has ? seen : root->blank; v.shown = has ? 1 : 0;
        if (has) {                                              // it fills the card; what is too much is cut off at the sides, or at the foot
            const double want = w / h, have = double(seen->textureSize().width()) / std::max(1, seen->textureSize().height());
            v.crop[2] = have > want ? float(want / have) : 1; v.crop[3] = have > want ? 1 : float(have / want); v.crop[0] = (1 - v.crop[2]) / 2; v.crop[1] = 0;
        }
        v.base[0] = m_base.redF(); v.base[1] = m_base.greenF(); v.base[2] = m_base.blueF(); v.base[3] = 1;
        v.size[0] = float(w); v.size[1] = float(h); v.radius = float(m_radius); v.dim = float(c.dim); v.lit = float(c.lit);
        QSGGeometry::updateTexturedRectGeometry(&n->geometry, QRectF(-Edge, -Edge, w + 2 * Edge, h + 2 * Edge), QRectF(-Edge / w, -Edge / h, 1 + 2 * Edge / w, 1 + 2 * Edge / h));
        n->face.markDirty(QSGNode::DirtyGeometry | QSGNode::DirtyMaterial);
        // the app: small in the corner of those behind, large in the middle while there is no picture
        auto icon = s_icons.constFind(c.icon);
        if (icon != s_icons.constEnd()) {
            auto *&t = root->icons[c.icon]; if (!t) { t = window()->createTextureFromImage(*icon, QQuickWindow::TextureHasAlphaChannel); t->setFiltering(QSGTexture::Linear); }
            if (!n->sign) { n->sign = window()->createImageNode(); n->sign->setFlag(QSGNode::OwnedByParent, false); n->sign->setOwnsTexture(false); n->sign->setFiltering(QSGTexture::Linear); n->turned.appendChildNode(n->sign); }
            n->sign->setTexture(t);
            const double small = h * 0.1, big = h * 0.22, far = std::min(1.0, std::abs(c.d));
            const double s = has ? small * far : big;
            const double out = 0.5 + 0.5 * std::clamp(c.lit * 4, -1.0, 1.0);        // in the corner that no other card covers
            n->sign->setRect(has ? QRectF(h * 0.04 + small / 2 + (w - h * 0.08 - small) * out - s / 2, h - h * 0.04 - small / 2 - s / 2, s, s) : QRectF((w - s) / 2, (h - s) / 2, s, s));
        }
    }
    for (auto i = root->cards.begin(); i != root->cards.end();) {
        if (order.contains(i.key())) { ++i; continue; }
        if (i.value()->parent()) root->removeChildNode(i.value());
        delete i.value(); i = root->cards.erase(i);
        root->order.clear();
    }
    if (order != root->order) { root->removeAllChildNodes(); for (quint64 w : std::as_const(order)) root->appendChildNode(root->cards[w]); root->order = order; }
    return root;
}

// ---- moving
FlipView::FlipView(QQuickItem *parent) : QQuickItem(parent) {
    setFlag(ItemHasContents);
    connect(Caster::self(), &Caster::drew, this, [this](quint64 w) { for (Card &c : m_cards) if (c.id == w) { c.shot = Caster::self()->last(w); update(); } });
}
FlipView::~FlipView() { m_motion.stop(); for (const Card &c : std::as_const(m_cards)) Caster::self()->leave(c.key.get()); }

// the same place on a circle of n, between -n/2 and n/2
static double round(double d, double n) { return n > 1 ? d - n * std::floor(d / n + 0.5) : 0; }
// how many steps a card is from the front: to the right, or below 0 to the left
double FlipView::behind(int i) const { return ::round(i - m_at, double(m_cards.size())); }
void FlipView::setCards(const QVariantList &l) {
    QHash<quint64, Card> before; for (const Card &c : std::as_const(m_cards)) before.insert(c.id, c);
    m_list = l; m_cards.clear();
    for (const QVariant &v : l) {
        const QVariantMap m = v.toMap(); const quint64 id = quint64(m.value(QStringLiteral("id")).toDouble());
        Card c = before.take(id); c.id = id; c.aspect = std::clamp(m.value(QStringLiteral("aspect"), 1.6).toDouble(), 0.62, 1.78); c.icon = m.value(QStringLiteral("icon")).toString(); c.shot = Caster::self()->last(id);
        const QString still = m.value(QStringLiteral("still")).toString(); if (still != c.still) { c.still = still; if (!still.isEmpty()) fetch(id, still); }
        m_cards << c;
    }
    for (const Card &c : std::as_const(before)) Caster::self()->leave(c.key.get());
    m_hovered = -1; emit cardsChanged(); emit tallChanged();
    // the others close the gap instead of jumping: each keeps for a moment what it was off by
    const bool moving = m_rise > 0.5;
    m_at = m_turn; m_speed = 0;
    for (int i = 0; i < m_cards.size(); i++) { Card &c = m_cards[i]; c.slip = moving && c.opacity > 0 ? ::round(c.d - behind(i), double(m_cards.size())) : 0; }
    ask(); place(); move();
}
void FlipView::setTurn(int t) { if (t == m_turn) return; m_turn = t; emit turnChanged(); if (!m_shown) { m_at = t; m_speed = 0; } ask(); place(); move(); }
void FlipView::setShown(bool on) { if (on == m_shown) return; m_shown = on; emit shownChanged(); if (!on) { m_rise = m_rising = 0; } ask(); place(); move(); }
void FlipView::setHovered(int i) { if (i == m_hovered) return; m_hovered = i; emit hoveredChanged(); move(); }
void FlipView::setTall(qreal t) { if (t == m_tall) return; m_tall = t; emit tallChanged(); place(); }
qreal FlipView::drop() const { return m_cards.size() > 1 ? 0.13 * m_tall : 0; }
void FlipView::itemChange(ItemChange change, const ItemChangeData &data) { QQuickItem::itemChange(change, data); if (change == ItemVisibleHasChanged || change == ItemSceneChange) ask(); }
void FlipView::geometryChange(const QRectF &now, const QRectF &before) { QQuickItem::geometryChange(now, before); place(); }

// a screenshot is read beside the rest, no larger than a card needs
void FlipView::fetch(quint64 id, const QString &still) {
    const int tall = std::max(400, int(m_tall));
    QThreadPool::globalInstance()->start([self = QPointer<FlipView>(this), id, still, tall] {
        QImageReader r(QUrl(still).path()); const QSize s = r.size(); if (s.height() > tall) r.setScaledSize(s.scaled(QSize(4096, tall), Qt::KeepAspectRatio));
        const QImage i = r.read(); if (i.isNull()) return;
        QMetaObject::invokeMethod(qApp, [=] { if (!self) return; for (Card &c : self->m_cards) if (c.id == id && c.still == still) { c.image = i; self->update(); } });
    });
}
// The front one is live, those near it get one fresh picture, and so does any that has none yet
void FlipView::ask() {
    const int n = int(m_cards.size()), front = n ? ((m_turn % n) + n) % n : 0;
    const bool on = isVisible() && window();
    for (int i = 0; i < n; i++) {
        Card &c = m_cards[i]; const void *key = c.key.get();
        const int away = std::min((i - front + n) % n, (front - i + n) % n);
        const char look = !on || (away > 5 && c.shot) ? 0 : i == front && m_shown ? 2 : 1;
        if (look == c.look) continue;
        c.look = look;
        if (look) Caster::self()->look(key, c.id, look == 2); else Caster::self()->leave(key);
    }
}
void FlipView::move() { if (m_motion.state() != QAbstractAnimation::Running && isVisible()) { m_clock.invalidate(); m_motion.start(); } }

// a spring without a bounce. It keeps its speed when it is sent on, so quick presses run into one movement
static void spring(double &x, double &v, double to, double w, double t) { const double a = x - to, b = v + a * w, e = std::exp(-w * t); x = to + (a + b * t) * e; v = (v - w * b * t) * e; }
void FlipView::step() {
    const double t = m_clock.isValid() ? std::min(0.05, m_clock.nsecsElapsed() / 1e9) : 1 / 60.0; m_clock.start();
    bool still = true;
    if (m_duration <= 0) { m_at = m_turn; m_rise = m_shown; m_speed = m_rising = 0; for (Card &c : m_cards) c.slip = 0; }
    const double w = 6.6 / (std::max(1, m_duration) / 1000.0), soft = std::exp(-w * 0.8 * t);
    spring(m_at, m_speed, m_turn, w, t); spring(m_rise, m_rising, m_shown ? 1 : 0, w, t);
    if (std::abs(m_at - m_turn) < 0.0008 && std::abs(m_speed) < 0.02) { m_at = m_turn; m_speed = 0; } else still = false;
    if (std::abs(m_rise - (m_shown ? 1 : 0)) < 0.002) { m_rise = m_shown; m_rising = 0; } else still = false;
    for (int i = 0; i < m_cards.size(); i++) {
        Card &c = m_cards[i]; const double lift = i == m_hovered ? 1 : 0;
        c.slip *= soft; c.lift = lift + (c.lift - lift) * soft;
        if (std::abs(c.slip) < 0.001) c.slip = 0; else still = false;
        if (std::abs(c.lift - lift) < 0.004) c.lift = lift; else still = false;
    }
    place();
    if (still) m_motion.stop();
}
void FlipView::place() {
    const double k = m_tall / 460, n = double(m_cards.size()), pi = 3.14159265358979; m_order.clear();
    // with many windows the ones near the front keep more room than those at the back: the first is at least 26 degrees away
    const double first = 2 / std::max(n, 2.0), want = 26 / 180.0, spread = want > first ? (want - first) / (first * (1 - want)) : 0;
    for (int i = 0; i < m_cards.size(); i++) {
        Card &c = m_cards[i]; c.d = ::round(behind(i) + c.slip, n);
        const double u = std::abs(c.d) / std::max(n / 2, 1.0), a = std::copysign(pi * m_rise * u * (1 + spread) / (1 + spread * u), c.d);
        const double side = std::sin(a), near = std::min(1.0, std::abs(c.d)) * m_rise;
        c.deep = (1 - std::cos(a)) / 2;                                              // 0: in front, 1: right at the back
        const double h = m_tall, w = std::round(h * c.aspect);
        c.size = QSizeF(w, h); c.opacity = std::min(1.0, m_rise * 2);
        c.dim = std::max(0.0, 0.5 * std::pow(c.deep, 0.7) - 0.12 * c.lift * near); c.lit = side;
        QMatrix4x4 m; m.translate(float(std::round(width() * 0.5)), float(std::round(height() * 0.5 + drop())));
        m.translate(float(k * 660 * side), float(-k * 350 * c.deep));
        m.scale(float(1 / (1 + c.deep))); m.projectedRotate(float(-42 * side), 0, 1, 0, float(1024 * std::max(k, 0.5))); m.translate(float(-w / 2), float(-h / 2));
        c.place = m;
        if (c.opacity > 0.004) m_order << i;
    }
    std::sort(m_order.begin(), m_order.end(), [this](int a, int b) { return m_cards[a].deep > m_cards[b].deep; });
    update();
}
int FlipView::cardAt(qreal x, qreal y) const {
    for (auto i = m_order.crbegin(); i != m_order.crend(); ++i) {
        const Card &c = m_cards[*i];
        QPolygonF p; for (const QPointF &q : { QPointF(0, 0), QPointF(c.size.width(), 0), QPointF(c.size.width(), c.size.height()), QPointF(0, c.size.height()) }) p << c.place.map(q);
        if (p.containsPoint({ x, y }, Qt::OddEvenFill)) return *i;
    }
    return -1;
}

// ---- icons
bool FlipView::hasIcon(const QString &name) const { return s_icons.contains(name); }
void FlipView::giveIcon(const QString &name, const QVariant &image) { const QImage i = image.value<QImage>(); if (i.isNull()) return; s_icons.insert(name, i); update(); }
