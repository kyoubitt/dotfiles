// The worker: one thread with its own PipeWire loop and its own graphics context. It takes a window's frames as graphics
// memory, draws them smaller on the graphics card and keeps only that. Nothing passes through the processor's memory.
#pragma once
#include <QHash>
#include <QObject>
#include <QSize>
#include <memory>
#include <mutex>

// A small picture in graphics memory that every window of the shell can use.
struct Shot {
    int planes = 0, fd[4] = { -1, -1, -1, -1 }, stride[4] = {}, offset[4] = {};
    int fourcc = 0; quint64 modifier = 0;
    QSize size, full;
    ~Shot();
};
using ShotPtr = std::shared_ptr<Shot>;

struct GrabberPrivate;
class Grabber : public QObject {
    Q_OBJECT
public:
    explicit Grabber(QObject *parent = nullptr);
    ~Grabber() override;
    bool works() const;                                 // PipeWire and the graphics card both answered
    void open(quint64 window, uint node, bool live);
    void setLive(quint64 window, bool live);
    void close(quint64 window);
signals:                                                // from the worker's thread
    void drew(quint64 window, ShotPtr shot);
    void lost(quint64 window);
private:
    std::unique_ptr<GrabberPrivate> d;
};
Q_DECLARE_METATYPE(ShotPtr)
