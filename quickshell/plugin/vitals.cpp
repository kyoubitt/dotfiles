#include "vitals.h"
#include <QDir>
#include <fcntl.h>
#include <sys/statvfs.h>
#include <unistd.h>

static QByteArray all(const char *path)
{
    const int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return {};
    QByteArray b(4096, Qt::Uninitialized);
    const ssize_t n = ::read(fd, b.data(), b.size());
    close(fd);
    b.resize(qMax<ssize_t>(0, n));
    return b;
}
static double number(const QByteArray &path)
{
    bool ok = false;
    const double v = path.isEmpty() ? 0 : all(path.constData()).trimmed().toDouble(&ok);
    return ok ? v : -1;
}
static double field(const QByteArray &text, const char *name)
{
    const qsizetype at = text.indexOf(name);
    return at < 0 ? 0 : strtod(text.constData() + at + qstrlen(name), nullptr);
}

Vitals::Vitals(QObject *parent) : QObject(parent)
{
    for (const QString &c : QDir("/sys/class/drm").entryList({"card*"}, QDir::Dirs | QDir::System)) {
        const QByteArray p = "/sys/class/drm/" + c.toLatin1() + "/device/gpu_busy_percent";
        if (!access(p.constData(), R_OK)) { m_gpu = p; break; }
    }
    for (const QString &h : QDir("/sys/class/hwmon").entryList({"hwmon*"}, QDir::Dirs | QDir::System)) {
        const QByteArray d = "/sys/class/hwmon/" + h.toLatin1(), name = all((d + "/name").constData()).trimmed();
        if (name == "k10temp" || name == "coretemp") { m_temp = d + "/temp1_input"; break; }
    }
}

QVariantMap Vitals::read() const
{
    const QByteArray stat = all("/proc/stat"), mem = all("/proc/meminfo");
    const auto cpu = stat.left(stat.indexOf('\n')).simplified().split(' ');
    double idle = 0, total = 0;
    for (qsizetype i = 1; i < cpu.size(); ++i) { const double v = cpu[i].toDouble(); total += v; if (i == 4 || i == 5) idle += v; }
    struct statvfs d{};
    const bool disk = !statvfs("/", &d);
    const double unit = d.f_frsize / 1024.0, used = double(d.f_blocks - d.f_bfree) * unit, free = double(d.f_bavail) * unit;
    return {{"idle", idle}, {"total", total}, {"memTotal", field(mem, "MemTotal:")}, {"memFree", field(mem, "MemAvailable:")},
        {"diskUsed", disk ? used : 0}, {"diskTotal", disk ? double(d.f_blocks) * unit : 0}, {"diskPart", used + free > 0 ? used / (used + free) : 0},
        {"gpu", number(m_gpu)}, {"temp", number(m_temp)}};
}
