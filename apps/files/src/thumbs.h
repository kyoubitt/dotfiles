// Small pictures of pictures, videos and PDFs, kept where every desktop program keeps them (freedesktop thumbnails), so
// what one has made the others use too.
#pragma once
#include <QQuickAsyncImageProvider>
#include <QThreadPool>

QImage thumbnail(const QString &path, int size, const std::atomic<bool> &stop);

class Thumbs : public QQuickAsyncImageProvider {
public:
    Thumbs() { m_pool.setMaxThreadCount(std::clamp(QThread::idealThreadCount() / 2, 2, 4)); m_pool.setThreadPriority(QThread::LowPriority); }
    ~Thumbs() override { m_pool.clear(); m_pool.waitForDone(); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &size) override;
private:
    QThreadPool m_pool;
};
