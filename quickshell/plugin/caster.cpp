#include "caster.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

static const QString Service = QStringLiteral("org.gnome.Mutter.ScreenCast"), Session = Service + QStringLiteral(".Session"), StreamI = Service + QStringLiteral(".Stream");
static constexpr int AtOnce = 6;                    // so many windows are asked for at the same time
static constexpr qint64 Fresh = 1500;               // a picture this young (ms) need not be taken again

template<class F> static void call(QObject *me, const QString &path, const QString &interface, const QString &method, const QVariantList &args, F done) {
    auto m = QDBusMessage::createMethodCall(Service, path, interface, method); m.setArguments(args);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 4000), me);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, me, [w, done] { w->deleteLater(); done(w->isError() ? w->error().message() : QString(), w->reply()); });
}

Caster *Caster::self() { static auto *c = new Caster(QCoreApplication::instance()); return c; }
Caster::Caster(QObject *parent) : QObject(parent), m_grabber(this), m_works(m_grabber.works()) {
    m_clock.start(); m_watch.setInterval(500); connect(&m_watch, &QTimer::timeout, this, &Caster::watch);
    connect(&m_grabber, &Grabber::drew, this, [this](quint64 w, ShotPtr shot) {
        auto *c = m_casts.value(w); m_last[w] = { shot, m_clock.elapsed() };
        const bool first = c && !c->seen; m_silent = 0;
        if (c) c->seen = true;
        emit drew(w);
        if (c && !c->live) end(w);
        if (first) next();
    }, Qt::QueuedConnection);
    connect(&m_grabber, &Grabber::lost, this, [this](quint64 w) { end(w); next(); }, Qt::QueuedConnection);
}
// niri keeps a session until it is told to stop, also when whoever asked for it is gone
Caster::~Caster() {
    for (auto *c : std::as_const(m_casts)) { if (!c->session.isEmpty()) QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(Service, c->session, Session, QStringLiteral("Stop")), QDBus::NoBlock); delete c; }
}
void Caster::look(const void *view, quint64 window, bool live) {
    const auto old = m_views.value(view);
    if (window == 0) { leave(view); return; }
    m_views.insert(view, { window, live });
    if (old.first && old.first != window) settle(old.first);
    settle(window);
}
void Caster::leave(const void *view) { const auto old = m_views.take(view); if (old.first) settle(old.first); }
void Caster::settle(quint64 window) {
    if (!m_works) return;
    bool seen = false, live = false;
    for (const auto &v : std::as_const(m_views)) if (v.first == window) { seen = true; live |= v.second; }
    auto *c = m_casts.value(window);
    if (!seen) { m_queue.removeAll(window); if (c) end(window); next(); return; }
    if (c) { c->live = live; m_grabber.setLive(window, live); if (!live && c->seen) end(window); return; }
    const auto last = m_last.constFind(window);
    if (!live && last != m_last.constEnd() && m_clock.elapsed() - last->at < Fresh) { m_queue.removeAll(window); return; }
    if (live) { m_queue.removeAll(window); begin(window, true); return; }          // the chosen one doesn't wait
    if (!m_queue.contains(window)) m_queue.append(window);
    next();
}
void Caster::next() {
    int busy = 0; for (auto *c : std::as_const(m_casts)) if (!c->seen) busy++;
    while (busy++ < AtOnce && !m_queue.isEmpty()) begin(m_queue.takeFirst(), false);
}
void Caster::begin(quint64 window, bool live) {
    auto *c = new Cast; c->window = window; c->live = live; c->since = m_clock.elapsed(); if (!m_watch.isActive()) m_watch.start(); m_casts.insert(window, c);
    // niri may take a moment to answer; whoever left in the meantime is cleaned up when it does
    call(this, QStringLiteral("/org/gnome/Mutter/ScreenCast"), Service, QStringLiteral("CreateSession"), { QVariantMap() }, [this, c](const QString &e, const QDBusMessage &r) {
        if (!e.isEmpty()) { give(c, e); return; }
        c->session = r.arguments().value(0).value<QDBusObjectPath>().path();
        if (c->over) { give(c, {}); return; }
        call(this, c->session, Session, QStringLiteral("RecordWindow"), { QVariantMap { { QStringLiteral("window-id"), QVariant::fromValue<qulonglong>(c->window) }, { QStringLiteral("cursor-mode"), 0u } } }, [this, c](const QString &e, const QDBusMessage &r) {
            if (!e.isEmpty() || c->over) { give(c, e); return; }
            c->stream = r.arguments().value(0).value<QDBusObjectPath>().path();
            QDBusConnection::sessionBus().connect(Service, c->stream, StreamI, QStringLiteral("PipeWireStreamAdded"), this, SLOT(streamAdded(uint)));
            call(this, c->session, Session, QStringLiteral("Start"), {}, [this, c](const QString &e, const QDBusMessage &) { if (!e.isEmpty() || c->over) give(c, e); else c->asking = false; });
        });
    });
}
void Caster::streamAdded(uint node) {
    const QString path = message().path();
    for (auto *c : std::as_const(m_casts)) if (c->stream == path) { m_grabber.open(c->window, node, c->live); return; }
}
void Caster::end(quint64 window) {
    auto *c = m_casts.take(window); if (!c) return;
    m_grabber.close(window);
    if (c->asking) { c->over = true; return; }
    give(c, {});
}
void Caster::give(Cast *c, const QString &why) {
    if (!why.isEmpty()) qWarning("Umbra.Windows: window %llu: %s", c->window, qPrintable(why));
    if (m_casts.value(c->window) == c) m_casts.remove(c->window);
    if (!c->stream.isEmpty()) QDBusConnection::sessionBus().disconnect(Service, c->stream, StreamI, QStringLiteral("PipeWireStreamAdded"), this, SLOT(streamAdded(uint)));
    if (!c->session.isEmpty()) QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(Service, c->session, Session, QStringLiteral("Stop")));
    delete c; next();
}
void Caster::forget(const QSet<quint64> &open) { for (auto i = m_last.begin(); i != m_last.end();) i = open.contains(i.key()) ? std::next(i) : m_last.erase(i); }
// A window without a first picture after a second and a half is asked once more. Three silences in a row, and the shell goes back to its old way.
void Caster::watch() {
    QList<quint64> late;
    for (auto *c : std::as_const(m_casts)) if (!c->seen && m_clock.elapsed() - c->since > 1500) late << c->window;
    // asked again while somebody still looks, so with a single window open it gets to three as well
    for (quint64 w : late) { end(w); m_silent++; for (const auto &v : std::as_const(m_views)) if (v.first == w && !m_queue.contains(w)) { m_queue.append(w); break; } }
    if (m_works && m_silent >= 3) { m_works = false; m_queue.clear(); qWarning("Umbra.Windows: niri sends no pictures"); emit worksChanged(); }
    else if (!late.isEmpty()) next();
    if (std::none_of(m_casts.cbegin(), m_casts.cend(), [](const Cast *c) { return !c->seen; })) m_watch.stop();      // looked at last: next() may have begun more
}
