#include "thumbs.h"
#include "folder.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUrl>
#include <QImageWriter>

static QImage read(const QString &p, int size)
{
    QImageReader r(p);
    r.setAutoTransform(true);
    r.setDecideFormatFromContent(true);
    const QSize s = r.size();
    if (s.isValid() && (s.width() > size || s.height() > size)) r.setScaledSize(s.scaled(size, size, Qt::KeepAspectRatio).expandedTo({1, 1}));
    QImage i = r.read();
    if (!i.isNull() && (i.width() > size || i.height() > size)) i = i.scaled(size, size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return i;
}
static bool run(const QString &program, const QStringList &args, const std::atomic<bool> &stop)
{
    QProcess p;
    p.setStandardOutputFile(QProcess::nullDevice()); p.setStandardErrorFile(QProcess::nullDevice());
    p.start(program, args);
    if (!p.waitForStarted(2000)) return false;
    for (int i = 0; i < 80 && !p.waitForFinished(100); i++) if (stop) break;
    if (p.state() != QProcess::NotRunning) { p.kill(); p.waitForFinished(1000); return false; }
    return p.exitCode() == 0;
}
QImage thumbnail(const QString &path, int size, const std::atomic<bool> &stop)
{
    const QFileInfo f(path);
    if (!f.isFile()) return {};                                             // also no pipes or devices, which would never answer
    const QString kind = kindOf(f.fileName(), false);
    const bool big = size > 256;
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/thumbnails";
    const bool own = f.absoluteFilePath().startsWith(cache + '/');
    const QByteArray uri = QUrl::fromLocalFile(f.absoluteFilePath()).toEncoded(QUrl::FullyEncoded);
    const QString dir = cache + (big ? "/x-large" : "/large");
    const QString at = dir + '/' + QCryptographicHash::hash(uri, QCryptographicHash::Md5).toHex() + ".png";
    const QString time = QString::number(f.lastModified().toSecsSinceEpoch());
    if (!own) {
        QImageReader r(at);
        if (r.canRead() && r.text("Thumb::MTime") == time) { const QImage i = r.read(); if (!i.isNull()) return i; }
    }
    if (stop) return {};
    const int edge = big ? 512 : 256;
    QImage i;
    if (kind == "image") i = read(path, edge);
    if (i.isNull() && (kind == "video" || kind == "image" || kind == "pdf") && !stop) {
        QTemporaryDir t;
        const QString out = t.filePath("t");
        if (kind == "pdf") { if (run("pdftoppm", {"-f", "1", "-l", "1", "-singlefile", "-scale-to", QString::number(edge), "-png", f.absoluteFilePath(), out}, stop)) i = read(out + ".png", edge); }
        else if (run("ffmpegthumbnailer", {"-i", f.absoluteFilePath(), "-o", out + ".png", "-s", QString::number(edge), "-c", "png"}, stop)) i = read(out + ".png", edge);
    }
    if (i.isNull() || own) return i;
    QDir().mkpath(dir);
    QImage keep = i;
    keep.setText("Thumb::URI", QString::fromLatin1(uri)); keep.setText("Thumb::MTime", time); keep.setText("Thumb::Size", QString::number(f.size())); keep.setText("Software", "Umbra Files");
    QSaveFile s(at);
    if (s.open(QIODevice::WriteOnly)) { s.setPermissions(QFile::ReadOwner | QFile::WriteOwner); QImageWriter w(&s, "png"); if (w.write(keep)) s.commit(); }
    return i;
}

namespace {
class Response : public QQuickImageResponse, public QRunnable {
public:
    Response(QString path, int size) : m_path(std::move(path)), m_size(size) { setAutoDelete(false); }
    void run() override { if (!m_stop) m_image = thumbnail(m_path, m_size, m_stop); emit finished(); }
    void cancel() override { m_stop = true; }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? QString("no picture") : QString(); }
private:
    QString m_path; int m_size; QImage m_image; std::atomic<bool> m_stop{false};
};
}
QQuickImageResponse *Thumbs::requestImageResponse(const QString &id, const QSize &size)
{
    // the id is the path, percent-encoded, with the time it was changed behind a "?"
    auto *r = new Response(QUrl::fromPercentEncoding(id.left(id.lastIndexOf('?')).toUtf8()), std::max(size.width(), size.height()));
    m_pool.start(r);
    return r;
}
