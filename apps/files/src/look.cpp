#include "look.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QJsonDocument>

static QJsonObject load(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject(); }
static QJsonValue at(QJsonObject o, const QString &path)
{
    const QStringList parts = path.split('.');
    for (qsizetype i = 0; i + 1 < parts.size(); i++) o = o.value(parts[i]).toObject();
    return o.value(parts.last());
}
static QColor over(QColor base, QColor top, qreal a)
{
    return QColor::fromRgbF(float(base.redF() * (1 - a) + top.redF() * a), float(base.greenF() * (1 - a) + top.greenF() * a), float(base.blueF() * (1 - a) + top.blueF() * a));
}
static QColor deep(const QColor &k, qreal top)
{
    const qreal m = std::max({k.redF(), k.greenF(), k.blueF(), 0.001f}), q = std::min(1.0, top / m);
    return QColor::fromRgbF(float(k.redF() * q), float(k.greenF() * q), float(k.blueF() * q));
}
static QColor alpha(QColor c, qreal a) { c.setAlphaF(float(a)); return c; }

Look::Look(QObject *parent) : QObject(parent)
{
    const QString home = QDir::homePath();
    m_config = home + "/.config/umbra-shell/config.json"; m_colours = home + "/.cache/wallust/colors.json";
    m_soon.setSingleShot(true); m_soon.setInterval(120);
    connect(&m_soon, &QTimer::timeout, this, &Look::read);
    connect(&m_watch, &QFileSystemWatcher::fileChanged, &m_soon, qOverload<>(&QTimer::start));
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_soon, qOverload<>(&QTimer::start));
    read();
}
QVariant Look::option(const QString &key, const QVariant &otherwise) const { const QJsonValue v = at(m_options, "files." + key); return v.isUndefined() || v.isNull() ? otherwise : v.toVariant(); }

void Look::read()
{
    // a file that is replaced drops out of the watch, so its folder is watched as well
    for (const QString &p : {m_config, m_colours}) for (const QString &w : {p, QFileInfo(p).path()}) if (QFileInfo::exists(w)) m_watch.addPath(w);
    const QJsonObject o = load(m_config), pal = load(m_colours);
    if (!o.isEmpty() || m_options.isEmpty()) m_options = o;
    auto opt = [this](const QString &k, const QVariant &d) { const QJsonValue v = at(m_options, k); return v.isUndefined() || v.isNull() ? d : v.toVariant(); };
    const QString style = opt("bars.glass.style", "frosted").toString(), tint = opt("bars.glass.tint", "theme").toString();
    const bool dark = style == "dark", clear = style == "clear", themed = opt("bars.theme", "wallpaper").toString() != "wallpaper", pale = tint == "white" && !dark;
    const QColor ground(at(pal, "special.background").toString("#1a1412")), fore(at(pal, "special.foreground").toString("#e0c097"));
    const QString pick = opt("colours.accent", "").toString();
    accent = QColor(pick.isEmpty() ? at(pal, "colors.color4").toString("#ca8b4f") : pick);
    if (!accent.isValid()) accent = QColor("#ca8b4f");
    if (pale) accent = deep(accent, 0.5);
    const QColor shade = tint == "black" ? QColor(Qt::black) : tint == "clear" ? QColor("#0b0b0d") : pale ? QColor("#f4f4f7") : tint == "accent" ? deep(accent, 0.2) : deep(ground, themed ? 0.17 : 0.062);
    text = pale ? QColor("#17171b") : over(themed ? over(QColor("#f2f2f5"), fore, 0.5) : QColor("#e9e9ee"), accent, 0.08);
    surface = !dark && !clear && !pale ? over(shade, text, 0.055) : shade;
    // a window holds a lot of small text and niri softens what is behind it: a little more of the dark than the panels have
    const qreal t = dark ? 1 : std::min(0.95, std::clamp(opt("bars.glassTint", 65).toDouble(), 0.0, 100.0) / 100 * (tint == "clear" ? 0.5 : 1) * (clear ? 0.8 : 1) + 0.12);
    glass = alpha(surface, t);
    solid = over(surface, text, 0.06);
    card = alpha(text, 0.075); cardHigh = alpha(text, 0.14);
    subtext = over(shade, text, 0.86); faint = alpha(text, 0.55);
    onAccent = pale ? QColor(Qt::white) : 0.299f * accent.redF() + 0.587f * accent.greenF() + 0.114f * accent.blueF() > 0.42f ? QColor("#17120f") : QColor(Qt::white);
    danger = pale ? QColor("#b3261e") : QColor("#ff8a80"); warning = pale ? QColor("#a85f00") : QColor("#f5b85a"); success = pale ? QColor("#1f7a43") : QColor("#7bd88f");
    const qreal c = std::clamp(opt("bars.shape.corners", 100).toDouble(), 0.0, 150.0) / 100;
    small = qRound(8 * c); medium = qRound(12 * c); large = qRound(18 * c);
    const QString motion = opt("bars.motion", "liquid").toString();
    pace = motion == "off" ? 0 : motion == "quick" ? 0.55 : 1;
    scale = std::clamp(opt("bars.shape.text", 100).toDouble(), 80.0, 125.0) / 100;
    static const QStringList have = QFontDatabase::families();
    font = have.contains("Google Sans Flex") ? "Google Sans Flex" : have.contains("Google Sans") ? "Google Sans" : "sans-serif";
    emit changed();
}
