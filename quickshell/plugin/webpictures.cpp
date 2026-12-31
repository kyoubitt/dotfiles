#include "webpictures.h"
#include <QBuffer>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QImageReader>
#include <QNetworkReply>
#include <QSaveFile>
#include <QThread>
#include <sys/resource.h>
#include <unistd.h>

static constexpr int WIDE = 1100, SHARP_AT_ONCE = 4, SMALL_AT_ONCE = 12;
static constexpr qint64 MOST = 80 << 20;

static QString folder() { static const QString d = QDir::homePath() + "/.cache/umbra/online/"; return d; }
// The picker's own frames come first. Qt's thread priorities do nothing on Linux; this is for the one thread, not the shell.
static void behind() { static thread_local const int done = setpriority(PRIO_PROCESS, gettid(), 15); Q_UNUSED(done) }
static bool there(const QString &file)
{
    QFile f(file); if (!f.open(QIODevice::ReadWrite | QIODevice::ExistingOnly) || f.size() == 0) return false;
    f.setFileTime(QDateTime::currentDateTime(), QFileDevice::FileModificationTime);          // the oldest go first
    return true;
}
static bool fine(const QUrl &u) { return u.scheme() == "https" && (u.host() == "w.wallhaven.cc" || u.host() == "th.wallhaven.cc" || u.host() == "www.bing.com"); }
static bool plain(const QString &id)
{
    if (id.isEmpty() || id.size() > 90) return false;
    for (QChar c : id) if (!(c.isLetterOrNumber() || c == '-' || c == '_')) return false;
    return true;
}
static bool write(const QString &file, const QByteArray &data) { QSaveFile f(file); return f.open(QIODevice::WriteOnly) && f.write(data) == data.size() && f.commit(); }
static QImage read(const QByteArray &data, int wide)
{
    QBuffer b; b.setData(data); b.open(QIODevice::ReadOnly);
    QImageReader r(&b); r.setAutoTransform(true);
    const QSize s = r.size();
    if (s.width() > wide) r.setScaledSize(QSize(wide, qMax(1, qRound(double(wide) * s.height() / s.width()))));
    return r.read();
}
static int lightOf(const QImage &img)
{
    const QImage i = img.scaled(64, 36, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    qint64 sum = 0;
    for (int y = 0; y < i.height(); ++y) { auto p = reinterpret_cast<const QRgb *>(i.constScanLine(y)); for (int x = 0; x < i.width(); ++x) sum += qMax(qRed(p[x]), qMax(qGreen(p[x]), qBlue(p[x]))); }
    return int(sum * 100 / 255 / qMax(1, i.width() * i.height()));
}

WebPictures::WebPictures(QObject *parent) : QObject(parent)
{
    pool.setMaxThreadCount(qBound(1, QThread::idealThreadCount() / 4, 2));
    net.setTransferTimeout(20000);
}
WebPictures::~WebPictures() { stop(); pool.clear(); pool.waitForDone(); }

void WebPictures::warm()
{
    QDir().mkpath(folder());
    for (const char *h : {"w.wallhaven.cc", "th.wallhaven.cc"}) net.connectToHostEncrypted(h);
}

void WebPictures::small(const QVariantList &items)
{
    for (const QVariant &v : items) { const auto m = v.toMap(); previews.append({m["id"].toString(), QUrl(m["small"].toString()), false}); }
    next();
}

void WebPictures::look(const QVariantList &items)
{
    wanted.clear();
    QSet<QString> keep;
    for (const QVariant &v : items) { const auto m = v.toMap(); wanted.append({m["id"].toString(), QUrl(m["url"].toString()), true}); keep.insert(wanted.last().id); }
    const auto now = sharp;                                  // abort() ends them at once and changes the list
    for (auto i = now.begin(); i != now.end(); ++i) if (!keep.contains(i.key()) && i->part < 0.6) i->reply->abort();
    next();
}

void WebPictures::stop()
{
    wanted.clear(); previews.clear(); failed.clear();
    const auto a = sharp, b = little;
    for (const auto &r : a) r.reply->abort();
    for (const auto &r : b) r.reply->abort();
}

void WebPictures::next()
{
    while (sharp.size() < SHARP_AT_ONCE && !wanted.isEmpty()) {
        const Job j = wanted.takeFirst();
        if (!sharp.contains(j.id) && !busy.contains(j.id) && !failed.contains(j.id)) fetch(j);
    }
    while (little.size() < SMALL_AT_ONCE && !previews.isEmpty()) { const Job j = previews.takeFirst(); if (!little.contains(j.id)) fetch(j); }
}

void WebPictures::fetch(const Job &job)
{
    if (!plain(job.id)) return;
    const QString base = folder() + job.id;
    for (const QString &have : job.sharp ? QStringList{base + "-sharp.jpg"} : QStringList{base + "-sharp.jpg", base + ".jpg"}) {
        if (!there(have)) continue;
        if (job.sharp) { emit sharpReady(job.id, have); return; }
        pool.start([this, job, have] { behind(); const int l = lightOf(QImage(have)); QMetaObject::invokeMethod(this, [this, job, have, l] { emit smallReady(job.id, have, l); }, Qt::QueuedConnection); });
        return;
    }
    if (!fine(job.url)) return;
    QNetworkRequest q(job.url);
    q.setHeader(QNetworkRequest::UserAgentHeader, "wallpaper-picker/1");
    q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);     // to nowhere else
    QNetworkReply *r = net.get(q);
    auto &list = job.sharp ? sharp : little;
    list.insert(job.id, {r});
    connect(r, &QNetworkReply::downloadProgress, this, [this, r, job](qint64 got, qint64 all) {
        if (got > MOST || all > MOST) { failed.insert(job.id); r->abort(); return; }
        auto &l = job.sharp ? sharp : little; const auto i = l.find(job.id);
        if (i != l.end() && all > 0) i->part = double(got) / all;
    });
    connect(r, &QNetworkReply::finished, this, [this, r, job] {
        (job.sharp ? sharp : little).remove(job.id);
        const bool good = r->error() == QNetworkReply::NoError && r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 200;
        if (good) make(job, r->readAll());
        else if (r->error() != QNetworkReply::OperationCanceledError) failed.insert(job.id);
        r->deleteLater();
        QMetaObject::invokeMethod(this, [this] { next(); }, Qt::QueuedConnection);
    });
}

void WebPictures::make(const Job &job, const QByteArray &data)
{
    if (job.sharp) busy.insert(job.id);
    pool.start([this, job, data] {
        behind();
        const QString base = folder() + job.id;
        const bool bing = job.id.startsWith("bing-");        // these come in the right size
        const QString to = base + (job.sharp || bing ? "-sharp.jpg" : ".jpg");
        QImage img = read(data, WIDE);
        bool ok = !img.isNull();
        if (ok && job.sharp) {
            QByteArray out; QBuffer b(&out); b.open(QIODevice::WriteOnly);
            ok = img.convertToFormat(QImage::Format_RGB32).save(&b, "JPG", 88) && write(to, out);
        } else if (ok) ok = write(to, data);
        const int light = ok && !job.sharp ? lightOf(img) : 0;
        QMetaObject::invokeMethod(this, [this, job, to, ok, light] {
            busy.remove(job.id);
            if (!ok) failed.insert(job.id); else if (job.sharp) emit sharpReady(job.id, to); else emit smallReady(job.id, to, light);
        }, Qt::QueuedConnection);
        if (ok && job.sharp) write(base + ".full", data);    // Enter then has nothing left to load
    }, job.sharp ? 1 : 0);
}
