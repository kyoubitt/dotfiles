#include "cliplist.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QPointer>
#include <QStandardPaths>
#include <QThreadPool>
#include <QtEndian>

// How long an mp4 is, in seconds: from its moov/mvhd box. 0 when it does not say.
static double seconds(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return 0;
    qint64 at = 0, end = f.size();
    for (int n = 0; n < 200 && at + 8 <= end; ++n) {
        if (!f.seek(at)) return 0;
        const QByteArray head = f.read(16);
        if (head.size() < 8) return 0;
        qint64 size = qFromBigEndian<quint32>(head.constData()), skip = 8;
        const QByteArray kind = head.mid(4, 4);
        if (size == 1 && head.size() == 16) { size = qFromBigEndian<qint64>(head.constData() + 8); skip = 16; }
        else if (size == 0) size = end - at;
        if (size < skip || size > end - at) return 0;
        if (kind == "moov") { end = at + size; at += skip; continue; }       // look inside
        if (kind == "mvhd") {
            if (!f.seek(at + skip)) return 0;
            const QByteArray b = f.read(32);
            if (b.size() < 32) return 0;
            const bool wide = b[0] == 1;
            const quint32 scale = qFromBigEndian<quint32>(b.constData() + (wide ? 20 : 12));
            const double length = wide ? double(qFromBigEndian<quint64>(b.constData() + 24)) : double(qFromBigEndian<quint32>(b.constData() + 16));
            return scale ? length / scale : 0;
        }
        at += size;
    }
    return 0;
}

// the same name as clip.sh gives it
static QString picture(const QFileInfo &i)
{
    const QByteArray key = QFile::encodeName(i.absoluteFilePath()) + QByteArray::number(i.lastModified().toSecsSinceEpoch());
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/umbra/videos/" + QString::fromLatin1(QCryptographicHash::hash(key, QCryptographicHash::Md5).toHex()) + ".jpg";
}

ClipList::ClipList(QObject *parent) : QObject(parent)
{
    m_soon.setSingleShot(true); m_soon.setInterval(120);
    connect(&m_soon, &QTimer::timeout, this, &ClipList::refresh);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { m_soon.start(); });
    connect(&m_make, &QProcess::finished, this, [this] { refresh(); });
    connect(&m_make, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) next(); });
}
ClipList::~ClipList() { m_make.disconnect(this); if (m_make.state() != QProcess::NotRunning) { m_make.kill(); m_make.waitForFinished(200); } }

void ClipList::setFolder(const QString &folder)
{
    if (folder == m_folder) return;
    if (!m_watch.directories().isEmpty()) m_watch.removePaths(m_watch.directories());
    m_folder = folder; m_tried.clear(); emit folderChanged(); refresh();
}

void ClipList::refresh()
{
    if (m_folder.isEmpty()) return;
    if (m_busy) { m_again = true; return; }
    m_busy = true;
    if (m_watch.directories().isEmpty() && QDir(m_folder).exists()) m_watch.addPath(m_folder);      // it may have been made only now
    QThreadPool::globalInstance()->start([self = QPointer<ClipList>(this), folder = m_folder, most = m_most] {
        QVariantList out;
        const auto all = QDir(folder).entryInfoList({"*.mp4"}, QDir::Files | QDir::Readable, QDir::Time);
        for (const QFileInfo &i : all.first(qMin<qsizetype>(most, all.size()))) {
            const QString pic = picture(i);
            out << QVariantMap{{"file", i.absoluteFilePath()}, {"pic", QFileInfo(pic).size() > 0 ? pic : QString()}, {"len", int(seconds(i.absoluteFilePath()))}};
        }
        QMetaObject::invokeMethod(qApp, [self, out, folder] { if (self) self->take(out, folder); }, Qt::QueuedConnection);
    });
}

void ClipList::take(const QVariantList &files, const QString &folder)
{
    m_busy = false;
    if (m_again || folder != m_folder) { m_again = false; refresh(); return; }
    if (files != m_files || !m_looked) { m_files = files; m_looked = true; emit filesChanged(); }
    m_missing.clear();
    for (const QVariant &v : files) { const auto m = v.toMap(); if (m["pic"].toString().isEmpty() && !m_tried.contains(m["file"].toString())) m_missing << m["file"].toString(); }
    next();
}

// one at a time, behind everything else
void ClipList::next()
{
    if (m_maker.isEmpty() || m_missing.isEmpty() || m_make.state() != QProcess::NotRunning) return;
    const QString file = m_missing.takeFirst();
    m_tried << file;
    m_make.setStandardOutputFile(QProcess::nullDevice()); m_make.setStandardErrorFile(QProcess::nullDevice());
    m_make.start("nice", {"-n", "15", m_maker, "thumb", file});
}
