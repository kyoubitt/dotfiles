// Runs in throwaway folders in /tmp and /dev/shm (two different drives as far as the system is concerned), with a trash
// of its own. FSX_SMALL is a tiny drive to fill up (tests/run.sh makes one).
#include "../src/fsx.h"
#include <QtTest>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <thread>
using namespace fsx;

class FsxTest : public QObject {
    Q_OBJECT
    QTemporaryDir *a = nullptr, *b = nullptr;
    QString A(const QString &p = {}) { return a->path() + (p.isEmpty() ? "" : "/" + p); }
    QString B(const QString &p = {}) { return b->path() + (p.isEmpty() ? "" : "/" + p); }
    static void put(const QString &p, const QByteArray &t) { QDir().mkpath(QFileInfo(p).path()); QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(t); }
    static QByteArray get(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<none>"); }
    static int parts(const QString &d) { return int(QDir(d).entryList({".umbra-part-*"}, QDir::AllEntries | QDir::Hidden | QDir::System).size()); }
    template <class F> static QString error(F f) { try { f(); } catch (const Error &e) { return e.text; } catch (const Cancelled &) { return "cancelled"; } return {}; }
private slots:
    void init()
    {
        a = new QTemporaryDir("/tmp/fsxa-XXXXXX"); b = new QTemporaryDir("/dev/shm/fsxb-XXXXXX");
        QDir().mkpath(A("data")); qputenv("XDG_DATA_HOME", A("data").toUtf8()); qputenv("HOME", A().toUtf8());
        struct stat x, y; stat(A().toUtf8(), &x); stat(B().toUtf8(), &y); QVERIFY(x.st_dev != y.st_dev);
    }
    void cleanup() { delete a; delete b; }

    void copyKeepsEverything()
    {
        put(A("s/one.txt"), "hello"); put(A("s/deep/two"), QByteArray(3 << 20, 'x')); chmod(A("s/one.txt").toUtf8(), 0640);
        symlink("one.txt", A("s/link").toUtf8()); symlink("/nowhere", A("s/broken").toUtf8());
        const timespec t[2] = {{1000, 0}, {1000, 0}}; utimensat(AT_FDCWD, A("s/one.txt").toUtf8(), t, 0);
        Ctl c; c.total = weigh(A("s"), c); const Step s = place(A("s"), B(), false, c);
        QCOMPARE(s.to, B("s")); QCOMPARE(get(B("s/one.txt")), QByteArray("hello")); QCOMPARE(QFileInfo(B("s/deep/two")).size(), 3 << 20);
        struct stat st; stat(B("s/one.txt").toUtf8(), &st); QCOMPARE(int(st.st_mode & 0777), 0640); QCOMPARE(qint64(st.st_mtime), 1000);
        QVERIFY(QFileInfo(B("s/link")).isSymLink()); QVERIFY(fsx::exists(B("s/broken"))); QVERIFY(QFile::exists(A("s/one.txt")));
        QCOMPARE(c.done.load(), c.total.load()); QCOMPARE(parts(B()), 0);
    }
    void moveNearAndFar()
    {
        put(A("n/f"), "near"); QDir().mkdir(A("to")); Ctl c;
        QCOMPARE(place(A("n"), A("to"), true, c).to, A("to/n")); QVERIFY(!fsx::exists(A("n"))); QCOMPARE(get(A("to/n/f")), QByteArray("near"));
        put(A("far/f"), QByteArray(2500000, 'f')); symlink("f", A("far/l").toUtf8());
        QCOMPARE(place(A("far"), B(), true, c).to, B("far")); QVERIFY(!fsx::exists(A("far"))); QCOMPARE(get(B("far/f")).size(), 2500000); QVERIFY(QFileInfo(B("far/l")).isSymLink());
    }
    void movingALinkLeavesWhatItPointsTo()
    {
        put(A("real/f"), "keep"); symlink(A("real").toUtf8(), A("l").toUtf8()); Ctl c;
        place(A("l"), B(), true, c); QVERIFY(!fsx::exists(A("l"))); QCOMPARE(get(A("real/f")), QByteArray("keep"));
        symlink(A("real").toUtf8(), A("dir2").toUtf8()); const QString t = trash(A("dir2")); QVERIFY(QFileInfo(t).isSymLink()); destroy(t); QCOMPARE(get(A("real/f")), QByteArray("keep"));
    }
    void clash()
    {
        put(A("f.txt"), "new"); put(B("f.txt"), "old"); Ctl c;
        int asked = 0; c.ask = [&](const QString &, const QString &) { asked++; return Skip; };
        QVERIFY(place(A("f.txt"), B(), false, c).to.isEmpty()); QCOMPARE(asked, 1); QCOMPARE(get(B("f.txt")), QByteArray("old"));
        c.ask = [](const QString &, const QString &) { return KeepBoth; };
        QCOMPARE(place(A("f.txt"), B(), false, c).to, B("f (2).txt")); QCOMPARE(place(A("f.txt"), B(), false, c).to, B("f (3).txt")); QCOMPARE(get(B("f.txt")), QByteArray("old"));
    }
    void replaceKeepsTheOldOneInTheTrash()
    {
        put(A("d/f.txt"), "new"); put(A("t/f.txt"), "old"); Ctl c; c.ask = [](const QString &, const QString &) { return Replace; };
        for (bool move : {false, true}) {
            const Step s = place(A("d/f.txt"), A("t"), move, c);
            QCOMPARE(s.to, A("t/f.txt")); QCOMPARE(get(s.to), QByteArray("new")); QCOMPARE(get(s.replaced), QByteArray(move ? "new" : "old"));
        }
        QVERIFY(!fsx::exists(A("d/f.txt")));
        // a folder must not be replaced by something from inside itself
        put(A("x/x/f"), "in"); QVERIFY(error([&] { place(A("x/x"), A(), true, c); }).contains("inside")); QCOMPARE(get(A("x/x/f")), QByteArray("in"));
    }
    void sameFolder()
    {
        put(A("s/f"), "1"); Ctl c;
        QCOMPARE(place(A("s/f"), A("s"), false, c).to, A("s/f (2)")); QVERIFY(place(A("s/f"), A("s"), true, c).to.isEmpty()); QCOMPARE(get(A("s/f")), QByteArray("1"));
    }
    void intoItself()
    {
        put(A("s/in/f"), "1"); Ctl c;
        for (bool move : {false, true}) { QVERIFY(error([&] { place(A("s"), A("s/in"), move, c); }).contains("itself")); QVERIFY(error([&] { place(A("s"), A("s"), move, c); }).contains("itself")); }
        symlink(A("s/in").toUtf8(), A("way").toUtf8()); QVERIFY(error([&] { place(A("s"), A("way"), true, c); }).contains("itself"));
        QCOMPARE(get(A("s/in/f")), QByteArray("1")); QCOMPARE(parts(A("s/in")), 0);
    }
    void neverOverwritesWithRename()
    {
        put(A("a"), "a"); put(A("b"), "b");
        QVERIFY(error([&] { renameTo(A("a"), A("b")); }).contains("already")); QCOMPARE(get(A("a")), QByteArray("a")); QCOMPARE(get(A("b")), QByteArray("b"));
        Ctl c; QVERIFY(!error([&] { moveExact(A("a"), A("b"), c); }).isEmpty()); put(B("b"), "far"); QVERIFY(!error([&] { moveExact(A("a"), B("b"), c); }).isEmpty());
        QCOMPARE(get(B("b")), QByteArray("far")); QCOMPARE(get(A("a")), QByteArray("a")); QCOMPARE(parts(B()), 0);
        renameTo(A("a"), A("A")); QCOMPARE(get(A("A")), QByteArray("a"));
    }
    void noPermission()
    {
        if (geteuid() == 0) QSKIP("root may do anything");
        put(A("s/ok"), "1"); put(A("s/secret"), "2"); chmod(A("s/secret").toUtf8(), 0); Ctl c;
        for (bool move : {false, true}) { QVERIFY(error([&] { place(A("s"), B(), move, c); }).contains("not allowed")); QVERIFY(!fsx::exists(B("s"))); QCOMPARE(parts(B()), 0); }
        QCOMPARE(get(A("s/ok")), QByteArray("1"));
        QDir().mkdir(A("shut")); put(A("f"), "f"); chmod(A("shut").toUtf8(), 0555);
        for (bool move : {false, true}) QVERIFY(error([&] { place(A("f"), A("shut"), move, c); }).contains("not allowed"));
        QCOMPARE(get(A("f")), QByteArray("f"));
        // the original's folder can't be changed: the copy arrives, the original stays
        put(A("ro/f"), "f"); chmod(A("ro").toUtf8(), 0555); QVERIFY(error([&] { place(A("ro/f"), B(), true, c); }).contains("copied")); QCOMPARE(get(A("ro/f")), QByteArray("f")); QCOMPARE(get(B("f")), QByteArray("f"));
        QVERIFY(error([&] { trash(A("ro/f")); }).contains("stays")); QCOMPARE(get(A("ro/f")), QByteArray("f"));
        chmod(A("ro").toUtf8(), 0755); chmod(A("shut").toUtf8(), 0755); chmod(A("s/secret").toUtf8(), 0644);
    }
    void oddNames()
    {
        const QStringList odd = {"new\nline", "-rf", " lead", "trail ", "quo'te\"", "$(touch x)", "%41%2F", "émoji 🌒", "a;b&c|d", "*?[x]", "\\back\\", "#hash?q=1", QString(250, 'n') + ".txt"};
        QDir().mkdir(A("s")); QDir().mkdir(A("t"));
        for (const auto &n : odd) {
            put(A("s/") + n, "odd"); Ctl c; c.ask = [](const QString &, const QString &) { return KeepBoth; };
            QCOMPARE(place(A("s/") + n, A("t"), false, c).to, A("t/") + n);
            const Step two = place(A("s/") + n, A("t"), false, c); QVERIFY(fsx::exists(two.to)); QVERIFY(two.to != A("t/") + n);
            place(A("s/") + n, B(), true, c); QCOMPARE(get(B(n)), QByteArray("odd"));
            // the trash adds .trashinfo to a name: a very long one can't go there, and then it has to stay
            if (n.size() > 240) { QVERIFY(error([&] { trash(A("t/") + n); }).contains("stays")); QCOMPARE(get(A("t/") + n), QByteArray("odd")); continue; }
            QString in; const QString e = error([&] { in = trash(A("t/") + n); }); QVERIFY2(e.isEmpty(), qPrintable(e)); QCOMPARE(trashedFrom(in), A("t/") + n); QCOMPARE(restore(in, c), A("t/") + n); QCOMPARE(get(A("t/") + n), QByteArray("odd"));
        }
        // a name that is not text at all: refused, nothing half done
        const QByteArray raw = A("s/").toUtf8() + "bad\xff\xfe"; close(open(raw, O_CREAT | O_WRONLY, 0600)); Ctl c;
        QVERIFY(error([&] { place(A("s"), B(), true, c); }).contains("can't be read")); struct stat st; QCOMPARE(lstat(raw, &st), 0); QCOMPARE(parts(B()), 0);
        for (const char *n : {"", "  ", ".", "..", "a/b"}) QVERIFY(!nameProblem(n).isEmpty());
        QVERIFY(!nameProblem(QString(256, 'x')).isEmpty()); QVERIFY(nameProblem("fine name.txt").isEmpty());
        QCOMPARE(freeName(A("t"), "x.tar.gz", false), A("t/x.tar.gz")); put(A("t/x.tar.gz"), ""); QCOMPARE(freeName(A("t"), "x.tar.gz", false), A("t/x (2).tar.gz")); put(A("t/.rc"), ""); QCOMPARE(freeName(A("t"), ".rc", false), A("t/.rc (2)"));
    }
    void specialFiles()
    {
        mkfifo((A("pipe")).toUtf8(), 0600); put(A("s/f"), "1"); mkfifo(A("s/pipe").toUtf8(), 0600); Ctl c;
        QVERIFY(error([&] { place(A("pipe"), B(), false, c); }).contains("not a normal file")); QVERIFY(error([&] { place(A("s"), B(), true, c); }).contains("not a normal file"));
        QCOMPARE(parts(B()), 0); QCOMPARE(get(A("s/f")), QByteArray("1"));
    }
    void cancelHalfWay()
    {
        put(A("s/1"), QByteArray(64 << 20, 'a')); put(A("s/2"), QByteArray(64 << 20, 'b'));
        for (bool move : {false, true}) {
            Ctl c; std::thread stop([&] { while (c.done < (70 << 20)) std::this_thread::yield(); c.cancel = true; });
            const QString e = error([&] { place(A("s"), B(), move, c); }); c.done = 1 << 30; stop.join();
            QCOMPARE(e, QString("cancelled")); QVERIFY(!fsx::exists(B("s"))); QCOMPARE(parts(B()), 0); QCOMPARE(QFileInfo(A("s/2")).size(), 64 << 20); QCOMPARE(QFileInfo(A("s/1")).size(), 64 << 20);
        }
    }
    void originalGoneOrChanged()
    {
        Ctl c; QVERIFY(error([&] { place(A("none"), B(), true, c); }).contains("not there")); QVERIFY(error([&] { place(A("data"), B("none"), true, c); }).contains("not there")); put(A("f"), "f"); put(B("file"), ""); QVERIFY(error([&] { place(A("f"), B("file"), true, c); }).contains("not a folder"));
    }
    void trashAndBack()
    {
        put(A("d/f"), "1"); const QString one = trash(A("d/f")); QVERIFY(!fsx::exists(A("d/f"))); put(A("d/f"), "2"); const QString two = trash(A("d/f")); QVERIFY(one != two);
        Ctl c; QCOMPARE(restore(two, c), A("d/f")); QCOMPARE(restore(one, c), A("d/f (2)")); QCOMPARE(get(A("d/f")), QByteArray("2")); QCOMPARE(get(A("d/f (2)")), QByteArray("1"));
        const QString three = trash(A("d")); QCOMPARE(restore(three, c), A("d")); QVERIFY(QDir(A("data/Trash/info")).isEmpty());
        // the folder it was in is gone too
        const QString in = trash(A("d/f")); removeTree(A("d")); QCOMPARE(restore(in, c), A("d/f"));
        // only things in a trash can be destroyed
        QVERIFY(error([&] { destroy(A("d/f")); }).contains("not in the trash")); QCOMPARE(get(A("d/f")), QByteArray("2")); destroy(trash(A("d/f"))); QVERIFY(QDir(A("data/Trash/files")).isEmpty());
        // on the other drive
        put(B("f"), "b"); const QString far = trash(B("f")); QVERIFY(!fsx::exists(B("f"))); QCOMPARE(restore(far, c), B("f")); QCOMPARE(get(B("f")), QByteArray("b"));
    }
    void fullDrive()
    {
        const QString small = qEnvironmentVariable("FSX_SMALL"); if (small.isEmpty()) QSKIP("no small drive");
        put(A("big"), QByteArray(8 << 20, 'x')); Ctl c;
        for (bool move : {false, true}) QVERIFY(error([&] { place(A("big"), small, move, c); }).contains("not enough room"));
        // it fits by its size when the copy starts, but the drive fills up on the way
        put(small + "/s/f", QByteArray(2500000, 'y')); QDir().mkdir(small + "/t");
        QVERIFY(error([&] { place(small + "/s", small + "/t", false, c); }).contains("no room")); QCOMPARE(parts(small + "/t"), 0); QVERIFY(QDir(small + "/t").isEmpty());
        QCOMPARE(QFileInfo(small + "/s/f").size(), 2500000); QCOMPARE(QFileInfo(A("big")).size(), 8 << 20);
    }
    void tenThousand()
    {
        QDir().mkdir(A("many")); for (int i = 0; i < 10000; i++) { QFile f(A("many/") + QString::number(i)); QVERIFY(f.open(QIODevice::WriteOnly)); f.write("x"); }
        QElapsedTimer t; t.start(); Ctl c; place(A("many"), B(), true, c); QCOMPARE(QDir(B("many")).entryList(QDir::Files).size(), 10000); QVERIFY(!fsx::exists(A("many"))); qInfo() << "10000 files to another drive:" << t.elapsed() << "ms";
    }
};
QTEST_GUILESS_MAIN(FsxTest)
#include "fsx_test.moc"
