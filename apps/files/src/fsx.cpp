#include "fsx.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QUrl>
#include <cerrno>
#include <dirent.h>
#include <fcntl.h>
#include <filesystem>
#include <linux/fs.h>
#include <memory>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>
#include <vector>

namespace fsx {
static QByteArray enc(const QString &p) { return QFile::encodeName(p); }
static QString base(const QString &p) { return p.mid(p.lastIndexOf('/') + 1); }
static QString parent(const QString &p) { const int i = p.lastIndexOf('/'); return i <= 0 ? QStringLiteral("/") : p.left(i); }
static QString join(const QString &d, const QString &n) { return d.endsWith('/') ? d + n : d + '/' + n; }

static QString why(int e)
{
    switch (e) {
    case ENOSPC: case EDQUOT: return "there is no room left on that drive";
    case EACCES: case EPERM: return "you are not allowed to";
    case ENOENT: return "it is not there any more";
    case EEXIST: return "there is already something with that name";
    case EROFS: return "that drive can only be read";
    case ENAMETOOLONG: return "the name is too long";
    case EFBIG: return "the file is too big for that drive";
    case EIO: return "the drive reported an error";
    case EINVAL: return "that drive does not take this name";
    default: return QString::fromLocal8Bit(strerror(e));
    }
}
[[noreturn]] static void fail(const QString &path, int e) { throw Error{base(path) + ": " + why(e)}; }

struct Fd {
    int n;
    explicit Fd(int n) : n(n) {}
    Fd(const Fd &) = delete;
    ~Fd() { if (n >= 0) ::close(n); }
    int close() { const int r = ::close(n); n = -1; return r; }
};

static struct stat look(const QString &p)
{
    struct stat s;
    if (lstat(enc(p), &s) != 0) fail(p, errno);
    return s;
}
bool exists(const QString &p) { struct stat s; return lstat(enc(p), &s) == 0; }

// names in a folder, as they are on the drive
static std::vector<QByteArray> names(const QString &dir)
{
    std::unique_ptr<DIR, int (*)(DIR *)> d(opendir(enc(dir)), closedir);
    if (!d) fail(dir, errno);
    std::vector<QByteArray> out;
    errno = 0;
    while (dirent *e = readdir(d.get())) {
        const QByteArray n(e->d_name);
        if (n != "." && n != "..") out.push_back(n);
        errno = 0;
    }
    if (errno) fail(dir, errno);
    return out;
}
static QString child(const QString &dir, const QByteArray &n)
{
    const QString s = QFile::decodeName(n);
    if (enc(s) != n) throw Error{base(dir) + ": it holds a name that can't be read"};
    return join(dir, s);
}

qint64 weigh(const QString &p, const Ctl &c)
{
    c.check();
    const struct stat s = look(p);
    if (S_ISREG(s.st_mode)) return s.st_size;
    qint64 sum = 0;
    if (S_ISDIR(s.st_mode)) for (const auto &n : names(p)) sum += weigh(child(p, n), c);
    return sum;
}

QString nameProblem(const QString &n)
{
    if (n.trimmed().isEmpty()) return "It needs a name";
    if (n == "." || n == "..") return "That name is taken by the system";
    if (n.contains('/') || n.contains(QChar(0))) return "A name can't have a / in it";
    if (enc(n).size() > 255) return "That name is too long";
    return {};
}

QString freeName(const QString &dir, const QString &name, bool isDir)
{
    if (!exists(join(dir, name))) return join(dir, name);
    int dot = isDir ? -1 : name.lastIndexOf('.');
    if (dot > 0) for (const char *two : {".tar.gz", ".tar.xz", ".tar.zst", ".tar.bz2"}) if (name.endsWith(QLatin1String(two))) dot = name.size() - int(strlen(two));
    QString stem = dot > 0 ? name.left(dot) : name;
    const QString ext = dot > 0 ? name.mid(dot) : QString();
    for (int i = 2;; i++) {
        const QString tail = QString(" (%1)").arg(i) + ext;
        while (enc(stem + tail).size() > 255 && !stem.isEmpty()) stem.chop(1);
        if (!exists(join(dir, stem + tail))) return join(dir, stem + tail);
    }
}

void renameTo(const QString &from, const QString &to)
{
    const QByteArray a = enc(from), b = enc(to);
    if (renameat2(AT_FDCWD, a, AT_FDCWD, b, RENAME_NOREPLACE) == 0) return;
    int e = errno;
    struct stat x, y;
    if (e == EEXIST) {
        // a drive that does not tell big from small letters: the same file under its new spelling
        if (from != to && from.compare(to, Qt::CaseInsensitive) == 0 && lstat(a, &x) == 0 && lstat(b, &y) == 0 && x.st_ino == y.st_ino && x.st_dev == y.st_dev && x.st_nlink == 1 && rename(a, b) == 0) return;
        throw Error{base(to) + ": " + why(EEXIST)};
    }
    if (e == EINVAL || e == ENOSYS) {           // some drives don't know "only if it is free": look first
        if (lstat(a, &x) == 0 && S_ISDIR(x.st_mode) && (to + '/').startsWith(from + '/')) throw Error{base(from) + ": a folder can't go into itself"};
        if (exists(to)) throw Error{base(to) + ": " + why(EEXIST)};
        if (rename(a, b) == 0) return;
        e = errno;
    }
    if (e == EXDEV) throw EXDEV;
    fail(from, e);
}

static void removeTreeAt(const QString &p)
{
    std::error_code ec;
    std::filesystem::remove_all(std::filesystem::path(enc(p).constData()), ec);     // does not follow links
    if (ec) fail(p, ec.value());
}
void removeTree(const QString &p) { removeTreeAt(p); }

static void copyFile(const QString &from, const QString &to, Ctl &c)
{
    Fd in(open(enc(from), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK));
    if (in.n < 0) fail(from, errno);
    struct stat s;
    if (fstat(in.n, &s) != 0) fail(from, errno);
    if (!S_ISREG(s.st_mode)) throw Error{base(from) + ": it changed while it was being copied"};
    Fd out(open(enc(to), O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600));
    if (out.n < 0) fail(from, errno);
    if (ioctl(out.n, FICLONE, in.n) == 0) {     // same drive, same blocks: done at once
        c.cloned.insert(to);
        c.done += s.st_size;
    } else {
        std::vector<char> buf(1 << 20);
        for (;;) {
            c.check();
            const ssize_t n = read(in.n, buf.data(), buf.size());
            if (n < 0) { if (errno == EINTR) continue; fail(from, errno); }
            if (n == 0) break;
            for (ssize_t at = 0; at < n;) {
                const ssize_t w = write(out.n, buf.data() + at, size_t(n - at));
                if (w < 0) { if (errno == EINTR) continue; fail(from, errno); }
                at += w;
            }
            c.done += n;
        }
    }
    // rights and dates; a drive without them (a USB stick) is no reason to stop
    (void)!fchmod(out.n, s.st_mode & 0777);
    const timespec t[2] = {s.st_atim, s.st_mtim};
    futimens(out.n, t);
    if (fsync(out.n) != 0 && errno != EINVAL) fail(from, errno);
    if (out.close() != 0) fail(from, errno);
}

static void copyTree(const QString &from, const QString &to, Ctl &c)
{
    c.check();
    const struct stat s = look(from);
    if (S_ISREG(s.st_mode)) return copyFile(from, to, c);
    if (S_ISLNK(s.st_mode)) {
        QByteArray buf(PATH_MAX, 0);
        const ssize_t n = readlink(enc(from), buf.data(), size_t(buf.size()));
        if (n < 0) fail(from, errno);
        buf.truncate(n);
        if (symlink(buf, enc(to)) != 0) { if (errno == EPERM) throw Error{base(from) + ": that drive can't hold links"}; fail(from, errno); }
        const timespec t[2] = {s.st_atim, s.st_mtim};
        utimensat(AT_FDCWD, enc(to), t, AT_SYMLINK_NOFOLLOW);
        return;
    }
    if (!S_ISDIR(s.st_mode)) throw Error{base(from) + ": it is not a normal file (a device or a pipe)"};
    if (mkdir(enc(to), 0700) != 0) fail(from, errno);
    for (const auto &n : names(from)) copyTree(child(from, n), child(to, n), c);
    chmod(enc(to), s.st_mode & 0777);
    const timespec t[2] = {s.st_atim, s.st_mtim};
    utimensat(AT_FDCWD, enc(to), t, 0);
}

static void readFull(int fd, std::vector<char> &buf, ssize_t &n, const QString &p)
{
    n = 0;
    while (n < ssize_t(buf.size())) {
        const ssize_t r = read(fd, buf.data() + n, buf.size() - size_t(n));
        if (r < 0) { if (errno == EINTR) continue; fail(p, errno); }
        if (r == 0) break;
        n += r;
    }
}
// Is the copy the same as the original, read back from the drive?
static void compare(const QString &a, const QString &b, Ctl &c)
{
    c.check();
    const struct stat x = look(a), y = look(b);
    const auto differ = [&] { return Error{base(a) + ": the copy is not the same as the original, so the original stays"}; };
    if ((x.st_mode & S_IFMT) != (y.st_mode & S_IFMT)) throw differ();
    if (S_ISDIR(x.st_mode)) {
        auto na = names(a), nb = names(b);
        std::sort(na.begin(), na.end()); std::sort(nb.begin(), nb.end());
        if (na != nb) throw differ();
        for (const auto &n : na) compare(child(a, n), child(b, n), c);
    } else if (S_ISREG(x.st_mode)) {
        if (x.st_size != y.st_size) throw differ();
        if (c.cloned.contains(b)) return;
        Fd fa(open(enc(a), O_RDONLY | O_NOFOLLOW | O_CLOEXEC)), fb(open(enc(b), O_RDONLY | O_NOFOLLOW | O_CLOEXEC));
        if (fa.n < 0) fail(a, errno);
        if (fb.n < 0) fail(b, errno);
        posix_fadvise(fb.n, 0, 0, POSIX_FADV_DONTNEED);      // from the drive, not from memory
        std::vector<char> ba(1 << 20), bb(1 << 20);
        for (;;) {
            c.check();
            ssize_t ra, rb;
            readFull(fa.n, ba, ra, a); readFull(fb.n, bb, rb, b);
            if (ra != rb || memcmp(ba.data(), bb.data(), size_t(ra)) != 0) throw differ();
            if (ra == 0) break;
        }
    } else if (S_ISLNK(x.st_mode)) {
        QByteArray la(PATH_MAX, 0), lb(PATH_MAX, 0);
        if (readlink(enc(a), la.data(), PATH_MAX - 1) < 0 || readlink(enc(b), lb.data(), PATH_MAX - 1) < 0 || la != lb) throw differ();
    }
}

static QString partName(const QString &dir)
{
    static std::atomic<int> n{0};
    QString p;
    do p = join(dir, QString(".umbra-part-%1-%2").arg(getpid()).arg(++n)); while (exists(p));
    return p;
}
static void syncDir(const QString &dir) { Fd d(open(enc(dir), O_RDONLY | O_DIRECTORY | O_CLOEXEC)); if (d.n >= 0) fsync(d.n); }

// The whole thing under a temporary name in `dir`, or nothing at all.
static QString copyPart(const QString &from, const QString &dir, bool verify, Ctl &c)
{
    const QString part = partName(dir);
    try {
        copyTree(from, part, c);
        if (verify) compare(from, part, c);
        return part;
    } catch (...) {
        try { if (exists(part)) removeTreeAt(part); } catch (const Error &) {}
        throw;
    }
}
static void dropPart(const QString &part) { try { removeTreeAt(part); } catch (const Error &) {} }

// After the copy has its name: the original goes. If that fails, both are there and nothing is lost.
static void removeOriginal(const QString &from)
{
    try { removeTreeAt(from); }
    catch (const Error &e) { throw Error{e.text + ". It was copied, but the original could not be removed completely"}; }
}

static void guard(const QString &from, const QString &dir)
{
    const struct stat s = look(from);
    if (!S_ISDIR(s.st_mode)) return;
    const QString a = QFileInfo(from).canonicalFilePath(), d = QFileInfo(dir).canonicalFilePath();
    if (!a.isEmpty() && (d == a || d.startsWith(a + '/'))) throw Error{base(from) + ": a folder can't go into itself"};
}

Step place(const QString &from, const QString &dir, bool move, Ctl &c)
{
    c.check();
    const struct stat s = look(from);
    struct stat d;
    if (stat(enc(dir), &d) != 0) fail(dir, errno);
    if (!S_ISDIR(d.st_mode)) throw Error{base(dir) + ": it is not a folder"};
    guard(from, dir);
    const bool same = QFileInfo(parent(from)).canonicalFilePath() == QFileInfo(dir).canonicalFilePath();
    if (same && move) return {};
    const bool isDir = S_ISDIR(s.st_mode);
    QString to = join(dir, base(from));
    bool replace = false;
    if (exists(to)) {
        const Choice pick = same ? KeepBoth : c.ask(from, to);
        c.check();
        if (pick == Skip) return {};
        if (pick == KeepBoth) to = freeName(dir, base(from), isDir);
        // what is replaced must not hold the thing that replaces it
        else if (QFileInfo(from).absoluteFilePath().startsWith(QFileInfo(to).absoluteFilePath() + '/')) throw Error{base(from) + ": it is inside the folder it would replace"};
        else replace = true;
    }

    const bool near = move && s.st_dev == d.st_dev;
    QString part;
    if (!near) {
        struct statvfs v;
        const qint64 need = c.total > 0 && !isDir ? s.st_size : weigh(from, c);
        if (s.st_dev != d.st_dev && statvfs(enc(dir), &v) == 0 && quint64(need) > quint64(v.f_bavail) * v.f_frsize)
            throw Error{base(from) + ": there is not enough room on that drive"};
        part = copyPart(from, dir, move, c);
    }
    const QString source = near ? from : part;
    Step step{from, to, {}};
    try {
        for (;;) {
            if (replace) step.replaced = trash(to);
            try { renameTo(source, step.to); break; }
            catch (const Error &) {
                if (!step.replaced.isEmpty()) { Ctl quiet; restore(step.replaced, quiet); step.replaced.clear(); throw; }
                // somebody took the name in the meantime: next free one
                if (!exists(step.to)) throw;
                step.to = freeName(dir, base(from), isDir);
            }
        }
    } catch (int) {                             // the same drive number, but not one piece (a btrfs subvolume)
        if (!step.replaced.isEmpty()) { Ctl quiet; restore(step.replaced, quiet); step.replaced.clear(); }
        part = copyPart(from, dir, true, c);
        try {
            if (replace) step.replaced = trash(to);
            renameTo(part, step.to);
        } catch (const Error &) { dropPart(part); throw; }
        syncDir(dir);
        removeOriginal(from);
        return step;
    } catch (const Error &) { if (!part.isEmpty()) dropPart(part); throw; }
    if (move && !near) { syncDir(dir); removeOriginal(from); }
    else if (near) c.done += c.total > 0 ? weigh(step.to, c) : 0;
    return step;
}

void moveExact(const QString &from, const QString &to, Ctl &c)
{
    look(from);
    const QString dir = parent(to);
    if (!QFileInfo(dir).isDir()) throw Error{base(to) + ": the folder it was in is gone"};
    guard(from, dir);
    try { renameTo(from, to); return; } catch (int) {}
    const QString part = copyPart(from, dir, true, c);
    try { renameTo(part, to); } catch (const Error &) { dropPart(part); throw; }
    syncDir(dir);
    removeOriginal(from);
}

// ---- Trash (the one every desktop shares: freedesktop.org trash specification)
QString trash(const QString &path)
{
    look(path);
    QString in;
    QFile f(path);
    if (!f.moveToTrash() || exists(path)) throw Error{base(path) + ": it could not go to the trash, so it stays where it is"};
    in = f.fileName();
    if (in.isEmpty() || !exists(in)) throw Error{base(path) + ": it went to the trash, but it can't be found there"};
    return in;
}
static bool inTrash(const QString &p)
{
    const QString files = parent(p);
    return base(files) == "files" && QFileInfo(parent(files) + "/info").isDir();
}
static QString infoOf(const QString &p) { return parent(parent(p)) + "/info/" + base(p) + ".trashinfo"; }
QString trashedFrom(const QString &p)
{
    if (!inTrash(p)) return {};
    QFile f(infoOf(p));
    if (!f.open(QIODevice::ReadOnly)) return {};
    for (const QByteArray &line : f.read(65536).split('\n')) if (line.startsWith("Path=")) {
        QString at = QFile::decodeName(QByteArray::fromPercentEncoding(line.mid(5).trimmed()));
        if (at.startsWith('/')) return QDir::cleanPath(at);
        // on another drive it is written from that drive's top: <top>/.Trash-1000/files or <top>/.Trash/1000/files
        QString top = parent(parent(parent(p)));
        if (base(top) == ".Trash") top = parent(top);
        at = QDir::cleanPath(join(top, at));
        return at.startsWith(top == "/" ? top : top + '/') ? at : QString();
    }
    return {};
}
QString restore(const QString &p, Ctl &c)
{
    const QString was = trashedFrom(p);
    if (was.isEmpty()) throw Error{base(p) + ": the trash does not say where it came from"};
    const QString dir = parent(was);
    if (!QFileInfo(dir).isDir() && !QDir().mkpath(dir)) throw Error{base(was) + ": the folder it was in can't be made again"};
    const QString to = freeName(dir, base(was), QFileInfo(p).isDir() && !QFileInfo(p).isSymLink());
    moveExact(p, to, c);
    QFile::remove(infoOf(p));
    return to;
}
void destroy(const QString &p)
{
    if (!inTrash(p)) throw Error{base(p) + ": it is not in the trash"};
    removeTreeAt(p);
    QFile::remove(infoOf(p));
}
}
