#include "keypipe.h"
#include <QFile>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

KeyPipe::~KeyPipe() { close(); }
void KeyPipe::close()
{
    delete m_watch; m_watch = nullptr;
    // the file goes too, unless a newer shell has put its own there already
    struct stat mine, there;
    if (m_fd >= 0 && !fstat(m_fd, &mine) && !stat(m_path.constData(), &there) && mine.st_ino == there.st_ino && mine.st_dev == there.st_dev) unlink(m_path.constData());
    if (m_fd >= 0) ::close(m_fd);
    m_fd = -1; m_rest.clear();
}
void KeyPipe::setName(const QString &name)
{
    if (name == m_name) return;
    close(); m_name = name; emit nameChanged();
    const QByteArray dir = qgetenv("XDG_RUNTIME_DIR");
    if (name.isEmpty() || name.contains('/') || dir.isEmpty()) return;
    m_path = dir + '/' + QFile::encodeName(name);
    // always a new one: whatever still listens to an old one would take every second key away
    unlink(m_path.constData());
    if (mkfifo(m_path.constData(), 0600)) { qWarning("umbra: no keys through %s", m_path.constData()); return; }
    m_fd = open(m_path.constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);              // written to as well: it never ends when a key has been sent
    if (m_fd < 0) { qWarning("umbra: no keys through %s", m_path.constData()); return; }
    m_watch = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
    connect(m_watch, &QSocketNotifier::activated, this, &KeyPipe::read);
}
void KeyPipe::read()
{
    char b[512]; ssize_t n;
    while ((n = ::read(m_fd, b, sizeof b)) > 0) m_rest.append(b, n);
    for (qsizetype at; (at = m_rest.indexOf('\n')) >= 0;) { const QString word = QString::fromUtf8(m_rest.first(at)).trimmed(); m_rest.remove(0, at + 1); if (!word.isEmpty()) emit pressed(word); }
    if (m_rest.size() > 4096) m_rest.clear();
}
