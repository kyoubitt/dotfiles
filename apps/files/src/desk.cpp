#include "desk.h"
#include "folder.h"
#include "fsx.h"
#include <QClipboard>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QtConcurrent>

static const char *GNOME = "x-special/gnome-copied-files";

Desk::Desk(QObject *parent) : QObject(parent)
{
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, [this] { if (!clip()["cut"].toBool()) m_cut.clear(); emit clipChanged(); });
}
QString Desk::home() const { return QDir::homePath(); }
bool Desk::isDir(const QString &p) const { return p == "trash:" || QFileInfo(p).isDir(); }
QVariantMap Desk::entry(const QString &p) const
{
    const QFileInfo f(p);
    return {{"there", fsx::exists(p)}, {"kind", kindOf(f.fileName(), f.isDir())}, {"size", f.size()}, {"time", double(f.lastModified().toMSecsSinceEpoch())}};
}
QString Desk::parentOf(const QString &p) const { return p == "trash:" || p == "/" ? QString() : QFileInfo(p).path(); }
int Desk::keys() const { return int(QGuiApplication::queryKeyboardModifiers()); }
bool Desk::sameDrive(const QString &a, const QString &b) const { return QStorageInfo(a).device() == QStorageInfo(b).device(); }

// A program is never started from here, only looked at with one: a file from the internet can call itself anything.
static bool program(const QString &path)
{
    const QFileInfo f(path);
    const QString type = QMimeDatabase().mimeTypeForFile(f).name();
    static const QSet<QString> no{"application/x-executable", "application/x-sharedlib", "application/x-pie-executable", "application/vnd.appimage", "application/x-iso9660-appimage", "application/x-desktop",
        "application/x-ms-dos-executable", "application/vnd.microsoft.portable-executable", "application/x-msdownload", "application/x-msi", "application/x-java-archive", "application/java-archive"};
    return no.contains(type) || f.fileName().endsWith(".desktop") || f.fileName().endsWith(".appimage", Qt::CaseInsensitive);
}
QString Desk::open(const QString &path)
{
    if (!QFileInfo::exists(path)) return QFileInfo(path).isSymLink() ? "What this link points to is gone" : "It is not there any more";
    if (program(path)) return "This is a program. Start it from the launcher, or choose Open with";
    QProcess::startDetached("xdg-open", {path});
    return {};
}
static QString deskFile(const QString &id)
{
    if (id.contains('/')) return {};
    return QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id);
}
QVariantList Desk::apps(const QString &path) const
{
    const QMimeType type = QMimeDatabase().mimeTypeForFile(QFileInfo(path));
    QStringList ids;
    auto ask = [&](const QString &t) {
        QProcess p; QProcessEnvironment e = QProcessEnvironment::systemEnvironment(); e.insert("LC_ALL", "C"); p.setProcessEnvironment(e);
        p.start("gio", {"mime", t}); if (!p.waitForFinished(2000)) return;
        auto it = QRegularExpression("([^\\s/]+\\.desktop)").globalMatch(QString::fromUtf8(p.readAllStandardOutput()));
        while (it.hasNext()) { const QString id = it.next().captured(1); if (!ids.contains(id)) ids << id; }
    };
    ask(type.name());
    if (type.inherits("text/plain") && type.name() != "text/plain") ask("text/plain");
    QVariantList out;
    for (const QString &id : std::as_const(ids)) {
        const QString at = deskFile(id); if (at.isEmpty()) continue;
        QFile f(at); if (!f.open(QIODevice::ReadOnly)) continue;
        QString name, icon; bool main = false, hidden = false;
        for (const QString &l : QString::fromUtf8(f.readAll()).split('\n')) {
            if (l.startsWith('[')) main = l.trimmed() == "[Desktop Entry]";
            else if (main && l.startsWith("Name=")) name = l.mid(5).trimmed();
            else if (main && l.startsWith("Icon=")) icon = l.mid(5).trimmed();
            else if (main && l.startsWith("Hidden=true")) hidden = true;
        }
        if (!hidden && !name.isEmpty()) out << QVariantMap{{"id", id}, {"name", name}, {"icon", icon}, {"first", out.isEmpty()}};
    }
    return out;
}
void Desk::openWith(const QString &app, const QStringList &paths, bool always)
{
    const QString at = deskFile(app);
    if (at.isEmpty() || paths.isEmpty()) return;
    if (always) QProcess::startDetached("gio", {"mime", QMimeDatabase().mimeTypeForFile(QFileInfo(paths.first())).name(), app});
    QProcess::startDetached("gio", QStringList{"launch", at} + paths);
}

QStringList Desk::uris(const QStringList &paths) const { QStringList l; for (const QString &p : paths) l << url(p); return l; }
QStringList Desk::paths(const QList<QUrl> &urls) const { QStringList l; for (const QUrl &u : urls) if (u.isLocalFile()) l << QDir::cleanPath(u.toLocalFile()); return l; }
void Desk::copy(const QStringList &paths, bool cut)
{
    if (paths.isEmpty()) return;
    auto *m = new QMimeData;
    m->setData("text/uri-list", uris(paths).join("\r\n").toUtf8() + "\r\n");
    m->setData(GNOME, (cut ? "cut\n" : "copy\n") + uris(paths).join('\n').toUtf8());
    m->setText(paths.join('\n'));
    m_cut = cut ? paths : QStringList();
    QGuiApplication::clipboard()->setMimeData(m);
    emit clipChanged();
}
void Desk::copyText(const QString &t) { QGuiApplication::clipboard()->setText(t); }
QVariantMap Desk::clip() const
{
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    if (!m) return {};
    QList<QUrl> urls; bool cut = false;
    if (m->hasFormat(GNOME)) {
        const QList<QByteArray> l = m->data(GNOME).split('\n');
        cut = l.value(0).trimmed() == "cut";
        for (qsizetype i = 1; i < l.size(); i++) if (!l[i].trimmed().isEmpty()) urls << QUrl::fromEncoded(l[i].trimmed());
    } else if (m->hasUrls()) urls = m->urls();
    return {{"paths", paths(urls)}, {"cut", cut}};
}
bool Desk::canPaste() const { const QMimeData *m = QGuiApplication::clipboard()->mimeData(); return m && (m->hasFormat(GNOME) || m->hasUrls()); }
void Desk::forgetCut() { m_cut.clear(); QGuiApplication::clipboard()->clear(); emit clipChanged(); }

void Desk::wallpaper(const QString &path) { QProcess::startDetached("qs", {"-c", "umbra", "ipc", "call", "wallpaper", "set", path}); }
void Desk::terminal(const QString &dir)
{
    if (!QStandardPaths::findExecutable("ghostty").isEmpty()) QProcess::startDetached("ghostty", {"--working-directory=" + dir}, dir);
    else QProcess::startDetached("xdg-terminal-exec", {}, dir);
}

QString Desk::thumb(const QString &path, double time) const { return "image://thumb/" + QString::fromLatin1(QUrl::toPercentEncoding(path)) + '?' + QString::number(qint64(time)); }
QString Desk::typed(const QString &text, const QString &dir) const
{
    QString t = text.trimmed();
    if (t.startsWith("file://")) t = QUrl(t).toLocalFile();
    if (t == "~" || t.startsWith("~/")) t = home() + t.mid(1);
    else if (t.startsWith("trash:")) return "trash:";
    else if (!t.startsWith('/')) t = (dir == "trash:" ? home() : dir) + '/' + t;
    return QDir::cleanPath(t);
}
QStringList Desk::complete(const QString &text, const QString &dir) const
{
    if (text.trimmed().isEmpty()) return {};
    const int cut = int(text.lastIndexOf('/')) + 1;
    const QString start = text.mid(cut), in = cut ? typed(text.left(cut), dir) : dir;
    QStringList l;
    for (const QString &d : QDir(in).entryList(QDir::Dirs | QDir::NoDotAndDotDot | (start.startsWith('.') ? QDir::Hidden : QDir::Filter(0)), QDir::Name | QDir::IgnoreCase))
        if (d.startsWith(start, Qt::CaseInsensitive)) { l << text.left(cut) + d; if (l.size() == 6) break; }
    return l;
}
QVariantList Desk::crumbs(const QString &path) const
{
    if (path == "trash:") return {QVariantMap{{"name", "Trash"}, {"path", path}}};
    QVariantList l; QString p = path;
    while (true) {
        if (p == home()) { l.prepend(QVariantMap{{"name", "Home"}, {"path", p}}); break; }
        if (p == "/" || p.isEmpty()) { l.prepend(QVariantMap{{"name", "This computer"}, {"path", "/"}}); break; }
        l.prepend(QVariantMap{{"name", QFileInfo(p).fileName()}, {"path", p}});
        p = QFileInfo(p).path();
    }
    return l;
}
QString Desk::bytes(double n) const
{
    if (n < 0) return {};
    if (n < 1000) return QString("%1 B").arg(n);
    static const char *u[] = {"KB", "MB", "GB", "TB", "PB"};
    int i = -1; while (n >= 999.5 && i < 4) { n /= 1000; i++; }
    return QString::number(n, 'f', n < 10 ? 1 : 0) + ' ' + u[std::max(0, i)];
}
QString Desk::when(double ms) const
{
    const QDateTime t = QDateTime::fromMSecsSinceEpoch(qint64(ms)); const QDate today = QDate::currentDate();
    const QLocale en(QLocale::English);
    if (t.date() == today) return "Today " + t.toString("HH:mm");
    if (t.date() == today.addDays(-1)) return "Yesterday " + t.toString("HH:mm");
    return en.toString(t, t.date().year() == today.year() ? "d MMM HH:mm" : "d MMM yyyy");
}
QString Desk::head(const QString &path) const
{
    QFile f(path);
    if (!QFileInfo(path).isFile() || !f.open(QIODevice::ReadOnly)) return {};
    const QByteArray b = f.read(60000);
    return b.left(4000).contains('\0') ? QString() : QString::fromUtf8(b);
}
QVariantMap Desk::facts(const QString &path) const
{
    const QFileInfo f(path); QVariantMap m;
    m["type"] = f.isDir() ? "Folder" : QMimeDatabase().mimeTypeForFile(f).comment();
    m["link"] = f.isSymLink() ? f.symLinkTarget() : QString();
    m["mayRun"] = f.isFile() && f.isExecutable();
    m["readOnly"] = !f.isWritable();
    if (kindOf(f.fileName(), f.isDir()) == "image") { const QSize s = QImageReader(path).size(); if (s.isValid()) m["dimensions"] = QString("%1 × %2").arg(s.width()).arg(s.height()); }
    if (f.isDir()) m["inside"] = int(QDir(path).entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System).size());
    return m;
}
void Desk::weigh(const QString &path)
{
    QPointer<Desk> self(this);
    (void)QtConcurrent::run([self, path] {
        fsx::Ctl c; qint64 n = -1;
        try { n = fsx::weigh(path, c); } catch (...) {}
        QMetaObject::invokeMethod(qApp, [=] { if (self) emit self->weighed(path, double(n)); });
    });
}
