#include "places.h"
#include <QtDBus>
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QStorageInfo>

using Props = QMap<QString, QVariantMap>;
using Objects = QMap<QDBusObjectPath, Props>;
Q_DECLARE_METATYPE(Props)
Q_DECLARE_METATYPE(Objects)
static const QString UD = "org.freedesktop.UDisks2";

Places::Places(QObject *parent) : QObject(parent)
{
    qDBusRegisterMetaType<Props>(); qDBusRegisterMetaType<Objects>();
    m_soon.setSingleShot(true); m_soon.setInterval(250);
    connect(&m_soon, &QTimer::timeout, this, &Places::look);
    m_slow.start(20000);                                    // the free space
    connect(&m_slow, &QTimer::timeout, this, &Places::look);
    auto bus = QDBusConnection::systemBus();
    if (bus.isConnected()) {
        bus.connect(UD, "/org/freedesktop/UDisks2", "org.freedesktop.DBus.ObjectManager", "InterfacesAdded", &m_soon, SLOT(start()));
        bus.connect(UD, "/org/freedesktop/UDisks2", "org.freedesktop.DBus.ObjectManager", "InterfacesRemoved", &m_soon, SLOT(start()));
        bus.connect(UD, QString(), "org.freedesktop.DBus.Properties", "PropertiesChanged", &m_soon, SLOT(start()));
    }
    look();
}
static QVariantMap space(QVariantMap m, const QString &path)
{
    const QStorageInfo s(path);
    m["free"] = s.bytesAvailable(); m["total"] = s.bytesTotal();
    return m;
}
void Places::look()
{
    QVariantList f;
    const std::tuple<QStandardPaths::StandardLocation, const char *, const char *> all[] = {
        {QStandardPaths::HomeLocation, "Home", "home"}, {QStandardPaths::DownloadLocation, "Downloads", "download"}, {QStandardPaths::DocumentsLocation, "Documents", "description"},
        {QStandardPaths::PicturesLocation, "Pictures", "image"}, {QStandardPaths::MusicLocation, "Music", "music_note"}, {QStandardPaths::MoviesLocation, "Videos", "movie"}};
    for (auto &[where, name, icon] : all) {
        const QString p = QStandardPaths::writableLocation(where);
        if (QDir(p).exists() && (f.isEmpty() || p != QDir::homePath())) f << QVariantMap{{"name", name}, {"icon", icon}, {"path", p}};
    }
    f << QVariantMap{{"name", "Trash"}, {"icon", "delete"}, {"path", "trash:"}};

    QVariantList d{space({{"name", "This computer"}, {"icon", "hard_drive"}, {"path", "/"}, {"id", ""}, {"mounted", true}, {"canEject", false}}, "/")};
    auto show = [this, f](const QVariantList &d) { if (f != m_folders || d != m_drives) { m_folders = f; m_drives = d; emit changed(); } };
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) { show(d); return; }
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(QDBusMessage::createMethodCall(UD, "/org/freedesktop/UDisks2", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"), 4000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [=] {
        w->deleteLater();
        const QDBusPendingReply<Objects> r = *w;
        QVariantList drives = d;
        if (r.isValid()) {
            const Objects o = r.value();
            for (auto [at, what] : o.asKeyValueRange()) {
                const QVariantMap b = what.value(UD + ".Block");
                if (b["IdUsage"].toString() != "filesystem" || b["HintSystem"].toBool() || b["HintIgnore"].toBool() || !what.contains(UD + ".Filesystem")) continue;
                QString mount;
                const QList<QByteArray> points = qdbus_cast<QList<QByteArray>>(what[UD + ".Filesystem"]["MountPoints"]);
                if (!points.isEmpty()) mount = QFile::decodeName(points.first().constData());
                const QVariantMap drive = o.value(b["Drive"].value<QDBusObjectPath>()).value(UD + ".Drive");
                QString name = b["IdLabel"].toString();
                if (name.isEmpty()) name = (drive["Vendor"].toString() + ' ' + drive["Model"].toString()).simplified();
                if (name.isEmpty()) name = "Drive";
                QVariantMap m{{"name", name}, {"icon", "usb"}, {"path", mount}, {"id", at.path()}, {"mounted", !mount.isEmpty()}, {"canEject", true}, {"free", 0}, {"total", b["Size"]}};
                drives << (mount.isEmpty() ? m : space(m, mount));
            }
        }
        show(drives);
    });
}
static QString plain(const QDBusError &e)
{
    if (e.name().endsWith("DeviceBusy")) return "Something still uses this drive. Close it and try again";
    if (e.name().contains("NotAuthorized")) return "You are not allowed to do that with this drive";
    return e.message();
}
void Places::mount(const QString &id)
{
    auto m = QDBusMessage::createMethodCall(UD, id, UD + ".Filesystem", "Mount"); m << QVariantMap(); m.setInteractiveAuthorizationAllowed(true);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [=, this] {
        w->deleteLater();
        const QDBusPendingReply<QString> r = *w;
        if (r.isError()) emit said(plain(r.error()), true); else { look(); emit ready(id, r.value()); }
    });
}
void Places::eject(const QString &id)
{
    auto m = QDBusMessage::createMethodCall(UD, id, UD + ".Filesystem", "Unmount"); m << QVariantMap(); m.setInteractiveAuthorizationAllowed(true);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 300000), this);      // it writes what is still waiting
    connect(w, &QDBusPendingCallWatcher::finished, this, [=, this] {
        w->deleteLater();
        const QDBusPendingReply<> r = *w;
        if (r.isError()) { emit said(plain(r.error()), true); return; }
        // the drive under it can be switched off when nothing else on it is in use
        QDBusInterface block(UD, id, UD + ".Block", QDBusConnection::systemBus());
        const QString drive = block.property("Drive").value<QDBusObjectPath>().path();
        if (drive.size() > 1) { auto off = QDBusMessage::createMethodCall(UD, drive, UD + ".Drive", "PowerOff"); off << QVariantMap(); QDBusConnection::systemBus().asyncCall(off); }
        emit said("You can pull it out now", false);
        look();
    });
}
