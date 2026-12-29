#include "ops.h"
#include <QFileInfo>
#include <QDir>

static QString name(const QString &p) { return QFileInfo(p).fileName(); }
static QString things(const QStringList &l) { return l.size() == 1 ? name(l.first()) : QString("%1 things").arg(l.size()); }

Ops::Ops(QObject *parent) : QObject(parent)
{
    m_pool.setMaxThreadCount(1);
    m_tick.setInterval(100);
    connect(&m_tick, &QTimer::timeout, this, &Ops::ticked);
}
Ops::~Ops()
{
    // closing the window stops the copy; what is half done is taken away again by fsx
    { QMutexLocker l(&m_lock); m_quit = true; m_wake.wakeAll(); }
    for (auto &w : m_all) if (auto c = w.lock()) c->cancel = true;
    m_pool.waitForDone();
}

void Ops::queue(const QString &title, std::function<void(fsx::Ctl &, Out &)> work)
{
    auto ctl = std::make_shared<fsx::Ctl>();
    m_all.removeIf([](const auto &w) { return w.expired(); });
    m_all << ctl;
    m_running++;
    emit changed();
    m_pool.start([=, this] {
        QMetaObject::invokeMethod(this, [=, this] { m_ctl = ctl; m_title = title; m_tick.start(); emit changed(); emit ticked(); });
        // one answer can count for all the names that are taken in this job
        ctl->ask = [this, all = -1](const QString &from, const QString &to) mutable {
            if (all >= 0) return fsx::Choice(all);
            QMutexLocker l(&m_lock);
            m_answer = -1;
            QMetaObject::invokeMethod(this, [=, this] { emit ask(from, to, 0); });
            while (m_answer < 0 && !m_quit) m_wake.wait(&m_lock);
            if (m_quit) return fsx::Skip;
            if (m_forAll) all = m_answer;
            return fsx::Choice(m_answer);
        };
        auto out = std::make_shared<Out>();
        try { work(*ctl, *out); }
        catch (const fsx::Cancelled &) { out->cancelled = true; }
        catch (const fsx::Error &e) { out->problems << e.text; }
        QMetaObject::invokeMethod(this, [=, this] {
            m_running--;
            if (m_running == 0) { m_ctl.reset(); m_title.clear(); m_tick.stop(); }
            const bool can = !out->undo.steps.isEmpty();
            if (can) { m_undo << out->undo; if (m_undo.size() > 50) m_undo.removeFirst(); }
            emit changed(); emit ticked();
            if (!out->fresh.isEmpty()) emit made(out->fresh);
            if (!out->problems.isEmpty()) emit said(out->problems.first() + (out->problems.size() > 1 ? QString(", and %1 more like this").arg(out->problems.size() - 1) : QString()), true, can);
            else if (out->cancelled) emit said(can ? "Stopped. What was finished stays" : "Stopped", false, can);
            else if (!out->good.isEmpty()) emit said(out->good, false, can);
        });
    });
}
// one thing that goes wrong does not stop the others
template <class F> static void each(const QStringList &paths, fsx::Ctl &c, QStringList &problems, F f)
{
    for (const QString &p : paths) { c.check(); try { f(p); } catch (const fsx::Error &e) { problems << e.text; } }
}

void Ops::put(const QStringList &paths, const QString &dir, bool move)
{
    if (paths.isEmpty()) return;
    queue((move ? "Moving " : "Copying ") + things(paths), [=](fsx::Ctl &c, Out &o) {
        o.undo = {Place, move, (move ? "moving " : "copying ") + things(paths), {}};
        qint64 all = 0;
        for (const QString &p : paths) { try { all += fsx::weigh(p, c); } catch (const fsx::Error &) {} }     // place() says what is wrong with it
        c.total = std::max<qint64>(1, all);
        each(paths, c, o.problems, [&](const QString &p) {
            const fsx::Step s = fsx::place(p, dir, move, c);
            if (!s.to.isEmpty()) { o.undo.steps << s; o.fresh << s.to; }
        });
        if (!o.fresh.isEmpty()) o.good = (move ? "Moved " : "Copied ") + things(o.fresh);
    });
}
void Ops::trash(const QStringList &paths)
{
    if (paths.isEmpty()) return;
    queue("Moving to the trash", [=](fsx::Ctl &c, Out &o) {
        o.undo = {Trash, true, "deleting " + things(paths), {}};
        each(paths, c, o.problems, [&](const QString &p) { o.undo.steps << fsx::Step{p, fsx::trash(p), {}}; });
        if (!o.undo.steps.isEmpty()) o.good = o.undo.steps.size() == 1 ? name(paths.first()) + " is in the trash" : QString("%1 things are in the trash").arg(o.undo.steps.size());
    });
}
void Ops::restore(const QStringList &paths)
{
    queue("Putting back", [=](fsx::Ctl &c, Out &o) {
        o.undo = {Restore, true, "putting back " + things(paths), {}};
        QStringList back;
        each(paths, c, o.problems, [&](const QString &p) { const QString to = fsx::restore(p, c); o.undo.steps << fsx::Step{p, to, {}}; back << to; });
        if (back.size() == 1) o.good = name(back.first()) + " is back in " + (QFileInfo(back.first()).path() == QDir::homePath() ? "Home" : name(QFileInfo(back.first()).path()));
        else if (!back.isEmpty()) o.good = QString("%1 things are back where they were").arg(back.size());
    });
}
void Ops::destroy(const QStringList &paths)
{
    queue("Deleting for good", [=](fsx::Ctl &c, Out &o) {
        int n = 0;
        each(paths, c, o.problems, [&](const QString &p) { fsx::destroy(p); n++; });
        if (n) o.good = n == 1 ? "Deleted for good" : QString("%1 things deleted for good").arg(n);
    });
}
void Ops::rename(const QString &path, const QString &to)
{
    if (to == name(path)) return;
    const QString bad = fsx::nameProblem(to);
    if (!bad.isEmpty()) { emit said(bad, true, false); return; }
    queue("Renaming", [=](fsx::Ctl &, Out &o) {
        const QString at = QFileInfo(path).path() + '/' + to;
        if (fsx::exists(at)) throw fsx::Error{to + " is already there"};
        fsx::renameTo(path, at);
        o.undo = {Rename, true, "renaming " + name(path), {{path, at, {}}}};
        o.fresh << at;
    });
}
void Ops::newFolder(const QString &dir, const QString &as)
{
    const QString bad = fsx::nameProblem(as);
    if (!bad.isEmpty()) { emit said(bad, true, false); return; }
    queue("New folder", [=](fsx::Ctl &, Out &o) {
        const QString at = dir + '/' + as;
        if (fsx::exists(at)) throw fsx::Error{as + " is already there"};
        if (!QDir(dir).mkdir(as)) throw fsx::Error{"The folder can't be made here"};
        o.undo = {New, true, "making " + as, {{{}, at, {}}}};
        o.fresh << at;
    });
}
void Ops::undo()
{
    if (m_undo.isEmpty() || busy()) return;
    const Undo u = m_undo.takeLast();
    queue("Undoing " + u.title, [=](fsx::Ctl &c, Out &o) {
        for (qsizetype i = u.steps.size() - 1; i >= 0; i--) {
            const fsx::Step &s = u.steps[i];
            try {
                switch (u.kind) {
                case Place: if (u.moved) fsx::moveExact(s.to, s.from, c); else fsx::trash(s.to); break;     // a copy may have been worked on since: to the trash
                case Rename: fsx::moveExact(s.to, s.from, c); break;
                case Trash: fsx::restore(s.to, c); break;
                case Restore: case New: fsx::trash(s.to); break;
                }
                if (!s.replaced.isEmpty()) fsx::restore(s.replaced, c);
                if (u.kind == Trash || (u.moved && !s.from.isEmpty() && u.kind != Restore)) o.fresh << s.from;
            } catch (const fsx::Error &e) { o.problems << e.text; }
        }
        o.good = "Undone: " + u.title;
    });
}
void Ops::cancel()
{
    if (m_ctl) m_ctl->cancel = true;
    answer(0, true);
}
void Ops::answer(int choice, bool forAll) { QMutexLocker l(&m_lock); m_answer = choice; m_forAll = forAll; m_wake.wakeAll(); }
