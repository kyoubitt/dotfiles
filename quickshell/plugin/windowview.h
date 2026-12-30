#pragma once
#include "caster.h"
#include <QQuickItem>
#include <qqmlregistration.h>

// WindowView { window: 12; live: true; radius: 14 } shows one of niri's windows. While it is visible the picture is fresh;
// `live` keeps it moving. `ready` turns true with the first picture.
class WindowView : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal window READ target WRITE setTarget NOTIFY targetChanged)            // niri counts them in 64 bits
    Q_PROPERTY(bool live READ live WRITE setLive NOTIFY liveChanged)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY radiusChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(QSize sourceSize READ sourceSize NOTIFY readyChanged)
public:
    explicit WindowView(QQuickItem *parent = nullptr);
    ~WindowView() override;
    qreal target() const { return m_target; }
    void setTarget(qreal w);
    bool live() const { return m_live; }
    void setLive(bool on);
    qreal radius() const { return m_radius; }
    void setRadius(qreal r);
    bool ready() const { return m_shot != nullptr; }
    QSize sourceSize() const { return m_shot ? m_shot->full : QSize(); }
signals:
    void targetChanged(); void liveChanged(); void radiusChanged(); void readyChanged();
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void itemChange(ItemChange change, const ItemChangeData &data) override;
    void geometryChange(const QRectF &now, const QRectF &before) override;
private:
    void ask();
    void take(quint64 window);
    qreal m_target = 0, m_radius = 0; bool m_live = false; ShotPtr m_shot;
};

// For the shell: does this work here, and which windows are still there.
class Windows : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool works READ works NOTIFY worksChanged)
public:
    explicit Windows(QObject *parent = nullptr) : QObject(parent) { connect(Caster::self(), &Caster::worksChanged, this, &Windows::worksChanged); }
    bool works() const { return Caster::self()->works(); }
    Q_INVOKABLE void keep(const QList<qreal> &open) { QSet<quint64> s; for (qreal w : open) s.insert(quint64(w)); Caster::self()->forget(s); }
signals:
    void worksChanged();
};
