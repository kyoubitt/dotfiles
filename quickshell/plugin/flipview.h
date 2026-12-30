#pragma once
#include "caster.h"
#include <QAbstractAnimation>
#include <QColor>
#include <QImage>
#include <QMatrix4x4>
#include <QQuickItem>
#include <QVariantList>
#include <qqmlregistration.h>

// Alt+Tab: the open windows on a circle, seen a little from above, the chosen one in front; going on, the circle turns. FlipView { cards: [{ id, aspect, icon, still }]; turn: 3; shown: true }. `turn` counts on past the ends, so the circle
// turns the way it was asked to. `still`: a screenshot for where niri sends no pictures. All places and movements are worked out here, one draw for each window.
class FlipView : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QVariantList cards READ cards WRITE setCards NOTIFY cardsChanged)
    Q_PROPERTY(int turn READ turn WRITE setTurn NOTIFY turnChanged)
    Q_PROPERTY(bool shown READ shown WRITE setShown NOTIFY shownChanged)
    Q_PROPERTY(int hovered READ hovered WRITE setHovered NOTIFY hoveredChanged)
    Q_PROPERTY(int duration MEMBER m_duration)                                      // of one turn, ms; 0: no movement
    Q_PROPERTY(qreal tall READ tall WRITE setTall NOTIFY tallChanged)               // height of the front card
    Q_PROPERTY(qreal drop READ drop NOTIFY tallChanged)                             // its middle lies so far below ours
    Q_PROPERTY(qreal radius MEMBER m_radius)
    Q_PROPERTY(QColor base MEMBER m_base)                                           // until there is a picture
public:
    explicit FlipView(QQuickItem *parent = nullptr);
    ~FlipView() override;
    QVariantList cards() const { return m_list; }
    void setCards(const QVariantList &l);
    int turn() const { return m_turn; }
    void setTurn(int t);
    bool shown() const { return m_shown; }
    void setShown(bool on);
    int hovered() const { return m_hovered; }
    void setHovered(int i);
    qreal tall() const { return m_tall; }
    void setTall(qreal t);
    qreal drop() const;
    Q_INVOKABLE int cardAt(qreal x, qreal y) const;                                  // -1: none
    Q_INVOKABLE bool hasIcon(const QString &name) const;
    Q_INVOKABLE void giveIcon(const QString &name, const QVariant &image);           // kept for the next time as well
    Q_INVOKABLE int frames() const { return m_frames; }                              // drawn so far, for tests
signals:
    void cardsChanged(); void turnChanged(); void shownChanged(); void hoveredChanged(); void tallChanged();
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void itemChange(ItemChange change, const ItemChangeData &data) override;
    void geometryChange(const QRectF &now, const QRectF &before) override;
private:
    friend struct FlipRoot;
    struct Card {
        quint64 id = 0; double aspect = 1.6; QString icon, still; ShotPtr shot; QImage image;
        double slip = 0, lift = 0;                                                   // left over from before a change, under the pointer
        double d = 0, deep = 0, opacity = 0, dim = 0, lit = 0; QSizeF size; QMatrix4x4 place; char look = 0; std::shared_ptr<char> key = std::make_shared<char>(0);        // key: who is looking, for Caster
    };
    struct Motion : QAbstractAnimation {
        explicit Motion(FlipView *v) : view(v) {}
        int duration() const override { return -1; }
        void updateCurrentTime(int) override { view->step(); }
        FlipView *view;
    };
    void step();
    void place();
    void move();
    void ask();
    void fetch(quint64 id, const QString &still);
    double behind(int i) const;
    QVariantList m_list; QList<Card> m_cards; QList<int> m_order;                    // m_order: far ones first
    int m_turn = 0, m_hovered = -1, m_duration = 240, m_frames = 0; bool m_shown = false; qreal m_tall = 460, m_radius = 24; QColor m_base = Qt::black;
    double m_at = 0, m_speed = 0, m_rise = 0, m_rising = 0;
    QElapsedTimer m_clock; Motion m_motion { this };
};
