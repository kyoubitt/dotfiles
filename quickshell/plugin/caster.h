// Which windows are being looked at. It asks niri for their pictures (D-Bus, the same way screen sharing does), hands
// the streams to the worker and keeps the last picture of every window, so the next view has something at once.
#pragma once
#include "grabber.h"
#include <QDBusContext>
#include <QDBusObjectPath>
#include <QElapsedTimer>
#include <QSet>
#include <QTimer>

class Caster : public QObject, protected QDBusContext {
    Q_OBJECT
public:
    static Caster *self();
    void look(const void *view, quint64 window, bool live);         // live: it keeps moving; else one fresh picture
    void leave(const void *view);
    ShotPtr last(quint64 window) const { return m_last.value(window).shot; }
    void forget(const QSet<quint64> &open);                         // the pictures of windows that are gone
    bool works() const { return m_works; }                          // turns false when niri takes the question but sends nothing
signals:
    void worksChanged();
    void drew(quint64 window);
private slots:
    void streamAdded(uint node);
private:
    struct Cast { quint64 window; QString session, stream; bool live = false, seen = false, asking = true, over = false; qint64 since = 0; };
    struct Last { ShotPtr shot; qint64 at = 0; };
    explicit Caster(QObject *parent);
    ~Caster() override;
    void settle(quint64 window);                                    // start, keep or stop what is running for a window
    void next();
    void watch();
    void begin(quint64 window, bool live);
    void end(quint64 window);
    void give(Cast *cast, const QString &why);                       // the questions to niri ended early
    Grabber m_grabber; QElapsedTimer m_clock; QTimer m_watch; bool m_works; int m_silent = 0;
    QHash<const void *, std::pair<quint64, bool>> m_views;
    QHash<quint64, Cast *> m_casts; QHash<quint64, Last> m_last; QList<quint64> m_queue;
};
