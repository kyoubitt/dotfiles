// Everything that changes files goes through here: one job after another on a thread of its own, with how far it is,
// cancel, questions about names that are taken, and undo. The work itself is in fsx.
#pragma once
#include "fsx.h"
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QWaitCondition>
#include <QMutex>
#include <QThreadPool>
#include <memory>

class Ops : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(qreal progress READ progress NOTIFY ticked)
    Q_PROPERTY(qint64 done READ done NOTIFY ticked)
    Q_PROPERTY(qint64 total READ total NOTIFY ticked)
    Q_PROPERTY(int waiting READ waiting NOTIFY changed)
    Q_PROPERTY(QString undoTitle READ undoTitle NOTIFY changed)
public:
    explicit Ops(QObject *parent = nullptr);
    ~Ops() override;
    bool busy() const { return m_running > 0; }
    int waiting() const { return std::max(0, m_running - 1); }
    QString title() const { return m_title; }
    qint64 done() const { return m_ctl ? m_ctl->done.load() : 0; }
    qint64 total() const { return m_ctl ? m_ctl->total.load() : 0; }
    qreal progress() const { return total() > 0 ? std::min(1.0, double(done()) / double(total())) : 0; }
    QString undoTitle() const { return m_undo.isEmpty() ? QString() : m_undo.last().title; }

    Q_INVOKABLE void put(const QStringList &paths, const QString &dir, bool move);
    Q_INVOKABLE void trash(const QStringList &paths);
    Q_INVOKABLE void restore(const QStringList &paths);
    Q_INVOKABLE void destroy(const QStringList &paths);              // for good; the window asks first
    Q_INVOKABLE void rename(const QString &path, const QString &name);
    Q_INVOKABLE void newFolder(const QString &dir, const QString &name);
    Q_INVOKABLE QString nameProblem(const QString &name) const { return fsx::nameProblem(name); }
    Q_INVOKABLE void undo();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void answer(int choice, bool forAll);                 // 0 skip, 1 keep both, 2 replace
signals:
    void changed();
    void ticked();
    void ask(const QString &from, const QString &to, int left);
    void said(const QString &text, bool bad, bool canUndo);
    void made(const QStringList &paths);                              // what is new, so the view can choose it
private:
    enum Kind { Place, Rename, Trash, Restore, New };
    struct Undo { Kind kind; bool moved; QString title; QList<fsx::Step> steps; };
    struct Out { Undo undo; QStringList problems, fresh; QString good; bool cancelled = false; };
    void queue(const QString &title, std::function<void(fsx::Ctl &, Out &)> work);
    QThreadPool m_pool;
    std::shared_ptr<fsx::Ctl> m_ctl;
    QList<std::weak_ptr<fsx::Ctl>> m_all;
    int m_running = 0;
    QString m_title;
    QTimer m_tick;
    QList<Undo> m_undo;
    QMutex m_lock; QWaitCondition m_wake; int m_answer = -1; bool m_forAll = false; bool m_quit = false;
};
