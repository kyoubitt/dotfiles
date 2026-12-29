// What Umbra Files does to files. Everything here is plain and synchronous so the tests can take it apart.
// The rules: a copy is made under a temporary name and gets its own once it is complete; nothing that exists is ever
// written over (what is replaced goes to the trash); a move between drives removes the original only after the copy
// was read back and compared; links are taken as links and never followed.
#pragma once
#include <QSet>
#include <QString>
#include <QStringList>
#include <atomic>
#include <functional>

namespace fsx {
enum Choice { Skip, KeepBoth, Replace };

struct Error { QString text; };
struct Cancelled {};

struct Ctl {
    std::atomic<bool> cancel{false};
    std::atomic<qint64> done{0}, total{0};
    std::function<Choice(const QString &from, const QString &to)> ask = [](const QString &, const QString &) { return Skip; };
    QSet<QString> cloned;                       // copies that share their blocks with the original: nothing to compare
    void check() const { if (cancel) throw Cancelled(); }
};

// One thing that happened, enough to take it back.
struct Step { QString from, to, replaced; };    // replaced: where the thing it took the place of is in the trash

bool exists(const QString &path);               // also true for a broken link
qint64 weigh(const QString &path, const Ctl &c);
QString freeName(const QString &dir, const QString &name, bool isDir);
void renameTo(const QString &from, const QString &to);              // fails if `to` exists
void removeTree(const QString &path);
Step place(const QString &from, const QString &dir, bool move, Ctl &c);   // to is empty if it was skipped
void moveExact(const QString &from, const QString &to, Ctl &c);           // for undo: to that very name, or fail
QString trash(const QString &path);                                  // where it is in the trash
QString restore(const QString &inTrash, Ctl &c);                     // where it is again
QString trashedFrom(const QString &inTrash);
void destroy(const QString &inTrash);                                // for good; only for things in a trash
QString nameProblem(const QString &name);                            // empty if it is a good name
}
