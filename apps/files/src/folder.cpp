#include "folder.h"
#include "fsx.h"
#include <QCollator>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QtConcurrent>
#include <unistd.h>

QString kindOf(const QString &name, bool dir)
{
    if (dir) return "folder";
    static const QHash<QString, QString> kinds = [] {
        QHash<QString, QString> k;
        const std::pair<const char *, const char *> all[] = {
            {"image", "png jpg jpeg webp gif bmp svg avif heic heif jxl tif tiff ico ppm"}, {"video", "mp4 mkv webm mov avi m4v flv wmv mpg mpeg ts"},
            {"audio", "mp3 flac ogg opus wav m4a aac wma mid"}, {"pdf", "pdf ps epub djvu"}, {"archive", "zip tar gz xz zst bz2 7z rar tgz iso img deb rpm cab"},
            {"text", "txt md log rtf nfo"}, {"doc", "odt doc docx pages"}, {"sheet", "ods xls xlsx csv tsv"}, {"slides", "odp ppt pptx key"},
            {"code", "c h cpp hpp cc py js ts tsx jsx rs go java kt lua sh bash zsh fish html css scss json jsonc xml yaml yml toml ini conf cfg kdl qml pro frag vert sql rb php nix vim"},
            {"font", "ttf otf woff woff2"}, {"app", "appimage desktop exe msi jar flatpakref"}};
        for (auto &[kind, ends] : all) for (const QString &e : QString(ends).split(' ')) if (!k.contains(e)) k[e] = kind;
        return k;
    }();
    const int dot = int(name.lastIndexOf('.'));
    return dot > 0 ? kinds.value(name.mid(dot + 1).toLower(), "file") : "file";
}

static Entry entryOf(const QFileInfo &f)
{
    Entry e;
    e.path = f.filePath(); e.name = f.fileName(); e.dir = f.isDir(); e.link = f.isSymLink();
    e.hidden = e.name.startsWith('.');
    e.kind = kindOf(e.name, e.dir);
    if (e.kind == "file" && f.isFile() && f.isExecutable()) e.kind = "app";
    e.size = e.dir ? -1 : f.size();
    e.time = f.lastModified().toMSecsSinceEpoch();
    return e;
}
static QStringList trashes()
{
    QStringList all{QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash/files"};
    const QString me = QString::number(getuid());
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) {
        if (!s.isValid() || !s.device().startsWith("/dev/")) continue;
        const QString top = s.rootPath() == "/" ? "" : s.rootPath();
        for (const QString &t : {top + "/.Trash-" + me + "/files", top + "/.Trash/" + me + "/files"}) if (QFileInfo(t).isDir() && !all.contains(t)) all << t;
    }
    return all;
}

QList<Entry> readFolder(const QString &path, bool hidden, const QString &query, const std::atomic<bool> &stop, QString &error, bool &more)
{
    QList<Entry> out;
    const QDir::Filters what = QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System | QDir::Hidden;
    if (path == "trash:") {
        for (const QString &t : trashes()) for (const QFileInfo &f : QDir(t).entryInfoList(what)) {
            if (stop) return {};
            Entry e = entryOf(f);
            const QString was = fsx::trashedFrom(e.path);
            if (!was.isEmpty()) { e.name = QFileInfo(was).fileName(); e.where = QFileInfo(was).path(); e.kind = kindOf(e.name, e.dir); }
            e.hidden = false;
            if (query.isEmpty() || e.name.contains(query, Qt::CaseInsensitive)) out << e;
        }
        return out;
    }
    const QFileInfo here(path);
    if (!here.exists()) { error = "This folder is not there any more"; return {}; }
    if (!here.isDir()) { error = "This is not a folder"; return {}; }
    if (!here.isReadable() || !here.isExecutable()) { error = "You are not allowed to look into this folder"; return {}; }
    if (query.isEmpty()) {
        QDirIterator it(path, what);
        while (it.hasNext()) {
            if (stop) return {};
            const Entry e = entryOf(it.nextFileInfo());
            if (!e.name.startsWith(".umbra-part-") && (hidden || !e.hidden)) out << e;
        }
        return out;
    }
    // a search goes through every folder below, nearest first; links are not followed
    QStringList todo{path};
    const QString base = path == "/" ? path : path + '/';
    qsizetype seen = 0;
    while (!todo.isEmpty()) {
        const QString dir = todo.takeFirst();
        QDirIterator it(dir, what);
        while (it.hasNext()) {
            if (stop) return {};
            const QFileInfo f = it.nextFileInfo();
            const QString n = f.fileName();
            if (!hidden && n.startsWith('.')) continue;
            if (n.contains(query, Qt::CaseInsensitive)) {
                Entry e = entryOf(f);
                e.where = dir == path ? QString() : dir.mid(base.size());
                out << e;
                if (out.size() >= 3000) { more = true; return out; }
            }
            if (f.isDir() && !f.isSymLink() && f.filePath() != "/proc" && f.filePath() != "/sys") todo << f.filePath();
            if (++seen > 600000) { more = true; return out; }
        }
    }
    return out;
}

Folder::Folder(QObject *parent) : QAbstractListModel(parent), m_stop(std::make_shared<std::atomic<bool>>(false))
{
    m_wait.setSingleShot(true);
    connect(&m_wait, &QTimer::timeout, this, &Folder::reload);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { if (!m_wait.isActive()) m_wait.start(140); });
}
Folder::~Folder() { *m_stop = true; }

QHash<int, QByteArray> Folder::roleNames() const
{
    return {{Path, "path"}, {Name, "name"}, {Dir, "isDir"}, {Size, "size"}, {Time, "time"}, {Kind, "kind"}, {Link, "isLink"}, {Hidden, "isHidden"}, {Where, "where"}, {Chosen, "chosen"}};
}
QVariant Folder::data(const QModelIndex &i, int role) const
{
    if (i.row() < 0 || i.row() >= m_rows.size()) return {};
    const Entry &e = m_rows[i.row()];
    switch (role) {
    case Path: return e.path; case Name: return e.name; case Dir: return e.dir; case Size: return e.size; case Time: return e.time;
    case Kind: return e.kind; case Link: return e.link; case Hidden: return e.hidden; case Where: return e.where; case Chosen: return m_chosen.contains(e.path);
    }
    return {};
}
QVariantMap Folder::get(int row) const
{
    QVariantMap m;
    if (row >= 0 && row < m_rows.size()) for (auto [role, name] : roleNames().asKeyValueRange()) m[name] = data(index(row), role);
    return m;
}
bool Folder::writable() const { return !isTrash() && QFileInfo(m_path).isWritable(); }

void Folder::setPath(const QString &p)
{
    const QString to = p == "trash:" ? p : QDir::cleanPath(p);
    if (to == m_path) return;
    if (!m_watch.directories().isEmpty()) m_watch.removePaths(m_watch.directories());
    m_path = to; m_query.clear(); m_wanted.clear(); m_chosen.clear(); m_current.clear(); m_anchor.clear();
    beginResetModel(); m_rows.clear(); endResetModel();
    if (isTrash()) m_watch.addPaths(trashes()); else m_watch.addPath(to);
    emit pathChanged(); emit viewChanged(); emit countChanged(); emit chosenChanged();
    reload();
}
void Folder::reload()
{
    m_wait.stop();
    *m_stop = true;
    if (m_path.isEmpty()) return;
    auto stop = m_stop = std::make_shared<std::atomic<bool>>(false);
    if (!m_busy) { m_busy = true; emit busyChanged(); }
    struct Got { QList<Entry> rows; QString error; bool more = false; };
    QPointer<Folder> self(this);
    (void)QtConcurrent::run([=, this, path = m_path, hidden = m_hidden, query = m_query.trimmed()] {
        auto got = std::make_shared<Got>();
        got->rows = readFolder(path, hidden, query, *stop, got->error, got->more);
        if (*stop) return;
        QMetaObject::invokeMethod(qApp, [=] {
            if (!self || *stop) return;
            self->m_error = got->error; self->m_more = got->more;
            self->take(got->rows);
            self->m_busy = false; emit self->busyChanged(); emit self->loaded();
        });
    });
}
void Folder::arrange(QList<Entry> &rows) const
{
    QCollator c; c.setNumericMode(true); c.setCaseSensitivity(Qt::CaseInsensitive);
    // the key of a name is made once: comparing 10,000 of them otherwise takes a second
    std::vector<std::pair<QCollatorSortKey, qsizetype>> order; order.reserve(size_t(rows.size()));
    for (qsizetype i = 0; i < rows.size(); i++) order.emplace_back(c.sortKey(rows[i].name), i);
    std::sort(order.begin(), order.end(), [&](const auto &x, const auto &y) {
        const Entry &a = rows[x.second], &b = rows[y.second];
        if (a.dir != b.dir) return a.dir;
        int d = 0;
        if (m_sort == "size") d = a.size < b.size ? 1 : a.size > b.size ? -1 : 0;           // the largest and the newest first
        else if (m_sort == "time") d = a.time < b.time ? 1 : a.time > b.time ? -1 : 0;
        else if (m_sort == "kind") d = a.kind.compare(b.kind);
        if (d == 0) { d = x.first.compare(y.first); if (d == 0) d = a.path.compare(b.path); }
        return m_back ? d > 0 : d < 0;
    });
    QList<Entry> out; out.reserve(rows.size());
    for (auto &o : order) out << std::move(rows[o.second]);
    rows = std::move(out);
}
void Folder::take(QList<Entry> rows)
{
    arrange(rows);
    const auto before = m_rows.size();
    QSet<QString> now; now.reserve(rows.size());
    for (const Entry &e : rows) now << e.path;
    qsizetype gone = 0, stay = 0;
    for (const Entry &e : m_rows) now.contains(e.path) ? ++stay : ++gone;
    bool reset = m_rows.isEmpty() || gone + (rows.size() - stay) > 400;
    if (!reset) {
        for (qsizetype i = m_rows.size() - 1; i >= 0; i--) if (!now.contains(m_rows[i].path)) { beginRemoveRows({}, int(i), int(i)); m_rows.removeAt(i); endRemoveRows(); }
        QSet<QString> old; for (const Entry &e : m_rows) old << e.path;
        for (qsizetype i = 0; i < rows.size(); i++) {
            if (i < m_rows.size() && m_rows[i].path == rows[i].path) { if (!(m_rows[i] == rows[i])) { m_rows[i] = rows[i]; emit dataChanged(index(int(i)), index(int(i))); } continue; }
            if (old.contains(rows[i].path)) {                               // it is further down: the order changed
                qsizetype from = i + 1; while (from < m_rows.size() && m_rows[from].path != rows[i].path) from++;
                if (from >= m_rows.size() || rows.size() > 2000) { reset = true; break; }
                beginMoveRows({}, int(from), int(from), {}, int(i)); m_rows.move(from, i); endMoveRows();
                if (!(m_rows[i] == rows[i])) { m_rows[i] = rows[i]; emit dataChanged(index(int(i)), index(int(i))); }
                continue;
            }
            beginInsertRows({}, int(i), int(i)); m_rows.insert(i, rows[i]); endInsertRows();
        }
    }
    if (reset) { beginResetModel(); m_rows = std::move(rows); endResetModel(); }
    if (m_rows.size() != before) emit countChanged();
    QSet<QString> keep = m_chosen; keep.intersect(now);
    int at = -1;
    if (!m_wanted.isEmpty()) {
        QSet<QString> here; for (const QString &w : std::as_const(m_wanted)) if (now.contains(w)) here << w;
        if (!here.isEmpty()) { keep = here; for (int i = 0; i < m_rows.size() && at < 0; i++) if (here.contains(m_rows[i].path)) at = i; m_current = m_anchor = m_rows[at].path; }
        if (here.size() == m_wanted.size()) m_wanted.clear();
    }
    setChosen(keep);
    emit chosenChanged();
    if (at >= 0) emit arrived(at);
}

// ---- What is chosen
int Folder::rowOf(const QString &path) const { for (int i = 0; i < m_rows.size(); i++) if (m_rows[i].path == path) return i; return -1; }
int Folder::current() const { return m_current.isEmpty() ? -1 : rowOf(m_current); }
int Folder::rowStarting(const QString &letters, int after) const
{
    const int n = int(m_rows.size());
    for (int k = 0; k < n; k++) { const int i = (after + k + n) % n; if (m_rows[i].name.startsWith(letters, Qt::CaseInsensitive)) return i; }
    return -1;
}
void Folder::setChosen(const QSet<QString> &now)
{
    if (now == m_chosen) return;
    QSet<QString> was = m_chosen; m_chosen = now;
    int from = -1;                                                  // tell the views about each stretch that changed
    for (int i = 0; i <= m_rows.size(); i++) {
        const bool diff = i < m_rows.size() && was.contains(m_rows[i].path) != now.contains(m_rows[i].path);
        if (diff && from < 0) from = i;
        if (!diff && from >= 0) { emit dataChanged(index(from), index(i - 1), {Chosen}); from = -1; }
    }
}
void Folder::choose(int row, const QString &how)
{
    if (row < 0 || row >= m_rows.size()) return;
    const QString p = m_rows[row].path;
    m_wanted.clear();                                               // your own choice counts more than what was expected
    QSet<QString> now;
    if (how == "flip") { now = m_chosen; if (!now.remove(p)) now << p; m_anchor = p; }
    else if (how == "range") {
        const int a = std::max(0, rowOf(m_anchor));
        for (int i = std::min(a, row); i <= std::max(a, row); i++) now << m_rows[i].path;
    } else { now << p; m_anchor = p; }
    m_current = p;
    setChosen(now); emit chosenChanged();
}
void Folder::chooseRows(const QList<int> &rows, bool add)
{
    QSet<QString> now; if (add) now = m_chosen;
    for (int r : rows) if (r >= 0 && r < m_rows.size()) { now << m_rows[r].path; m_current = m_rows[r].path; }
    if (now == m_chosen) return;
    setChosen(now); emit chosenChanged();
}
void Folder::chooseAll() { QSet<QString> now; for (const Entry &e : m_rows) now << e.path; setChosen(now); emit chosenChanged(); }
void Folder::chooseNone() { setChosen({}); emit chosenChanged(); }
QStringList Folder::chosen() const { QStringList l; for (const Entry &e : m_rows) if (m_chosen.contains(e.path)) l << e.path; return l; }
qint64 Folder::chosenSize() const { qint64 n = 0; for (const Entry &e : m_rows) if (!e.dir && m_chosen.contains(e.path)) n += e.size; return n; }
void Folder::chooseWhenThere(const QStringList &paths) { m_wanted = paths; reload(); }
