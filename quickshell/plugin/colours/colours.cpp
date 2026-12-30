// One palette for everything: what scripts/colors/palette.py does, step for step and to the same digit (tests/colours.py
// compares the two), only faster. The words there explain it.
//   umbra-colours make [--image P] [--theme F] [--accent #RRGGBB]
//   umbra-colours fill
//   umbra-colours terminal [--image P] [--tall N] [--plain]
//   umbra-colours border CONFIG        niri's focus line gets the accent (niri/scripts/sync-colors.sh)
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QTemporaryDir>
#include <algorithm>
#include <array>
#include <cmath>
#include <csetjmp>
#include <cstdio>
#include <jpeglib.h>
#include <map>
#include <vector>

using C3 = std::array<double, 3>;
static QString env(const char *name, const QString &otherwise) { const QString v = qEnvironmentVariable(name); return v.isNull() ? otherwise : v; }
static const QString Home = QDir::homePath();
static QString Cache, State, Conf, Now;

static C3 rgb(QString h) { while (h.startsWith(u'#')) h.remove(0, 1); return { h.mid(0, 2).toInt(nullptr, 16) / 255.0, h.mid(2, 2).toInt(nullptr, 16) / 255.0, h.mid(4, 2).toInt(nullptr, 16) / 255.0 }; }
static QString hexa(const C3 &c) { QString s = QStringLiteral("#"); for (double v : c) s += QStringLiteral("%1").arg(int(std::nearbyint(std::max(0.0, std::min(1.0, v)) * 255)), 2, 16, QLatin1Char('0')).toUpper(); return s; }
static double straight(double v) { return v <= .04045 ? v / 12.92 : std::pow((v + .055) / 1.055, 2.4); }
static double light(const QString &h) { const C3 c = rgb(h); return .2126 * straight(c[0]) + .7152 * straight(c[1]) + .0722 * straight(c[2]); }
static double contrast(const QString &a, const QString &b) { const double x = light(a), y = light(b); return (std::max(x, y) + .05) / (std::min(x, y) + .05); }
static double mod(double a, double b) { double m = std::fmod(a, b); if (m != 0 && (b < 0) != (m < 0)) m += b; return m; }

struct Hls { double h, l, s; };
static Hls hls(const C3 &c) {
    const double r = c[0], g = c[1], b = c[2], hi = std::max({ r, g, b }), lo = std::min({ r, g, b }), sum = hi + lo, range = hi - lo, l = sum / 2;
    if (lo == hi) return { 0, l, 0 };
    const double s = l <= .5 ? range / sum : range / (2 - hi - lo), rc = (hi - r) / range, gc = (hi - g) / range, bc = (hi - b) / range;
    const double h = r == hi ? bc - gc : g == hi ? 2 + rc - bc : 4 + gc - rc;
    return { mod(h / 6, 1), l, s };
}
static C3 unhls(double h, double l, double s) {
    if (s == 0) return { l, l, l };
    const double m2 = l <= .5 ? l * (1 + s) : l + s - (l * s), m1 = 2 * l - m2;
    auto v = [&](double hue) { hue = mod(hue, 1); return hue < 1.0 / 6 ? m1 + (m2 - m1) * hue * 6 : hue < .5 ? m2 : hue < 2.0 / 3 ? m1 + (m2 - m1) * (2.0 / 3 - hue) * 6 : m1; };
    return { v(h + 1.0 / 3), v(h), v(h - 1.0 / 3) };
}
static QString readable(QString c, const QString &bg, double need) {
    const bool up = light(bg) < .18; auto [h, l, s] = hls(rgb(c));
    while (contrast(c, bg) < need && 0 < l && l < 1) { l = std::max(0.0, std::min(1.0, l + (up ? .01 : -.01))); c = hexa(unhls(h, l, s)); }
    return c;
}

struct Palette { QString bg, fg, cursor; std::array<QString, 16> col; };
static bool load(const QString &path, Palette &p) {
    QFile f(path); if (!f.open(QIODevice::ReadOnly)) return false;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(), s = o["special"].toObject(), c = o["colors"].toObject();
    p.bg = s["background"].toString(); p.fg = s["foreground"].toString();
    for (int i = 0; i < 16; i++) { p.col[i] = c[QStringLiteral("color%1").arg(i)].toString(); if (p.col[i].isEmpty()) return false; }
    return !p.bg.isEmpty() && !p.fg.isEmpty();
}
static QString text(const QString &path) { QFile f(path); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); }
static void put(const QString &path, const QString &s) { QSaveFile f(path); if (f.open(QIODevice::WriteOnly)) { f.write(s.toUtf8()); f.commit(); } }
[[noreturn]] static void die(const QString &why) { fprintf(stderr, "[umbra-colours] %s\n", qPrintable(why)); exit(1); }

static void polish(Palette &p, const QString &accent) {
    const QString &bg = p.bg; auto &col = p.col;
    p.fg = readable(p.fg, bg, 7);
    if (!accent.isEmpty()) col[4] = col[12] = accent;
    for (int i : { 1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13, 14 }) col[i] = readable(col[i], bg, 4.5);
    const bool dark = light(bg) < .18;
    for (int i = 1; i < 7; i++) if (i != 4 && col[i].compare(col[i + 8], Qt::CaseInsensitive) == 0) { const auto [h, l, s] = hls(rgb(col[i])); col[i + 8] = hexa(unhls(h, dark ? std::min(.92, l + .1) : std::max(.08, l - .1), s)); }
    col[7] = readable(col[7], bg, 7); col[15] = readable(col[15], bg, 7); col[8] = readable(col[8], bg, 4);
    p.cursor = p.fg;
}
static QString run(const QStringList &args) {                       // empty: it went well
    QProcess q; q.start(QStringLiteral("wallust"), args); if (!q.waitForFinished(60000)) return QStringLiteral("wallust did not run");
    return q.exitCode() == 0 && q.exitStatus() == QProcess::NormalExit ? QString() : QString::fromUtf8(q.readAllStandardError()).trimmed().right(300) + u' ';
}
static void make(const QString &image, const QString &theme, QString accent) {
    QTemporaryDir dir; const QString t = dir.path(); Palette p;
    if (!theme.isEmpty()) { if (!load(theme, p)) die(QStringLiteral("this theme cannot be read: ") + theme); }
    else {
        QDir(t).mkdir(QStringLiteral("templates"));
        QString toml = text(Conf + "/wallust.toml"); static const QRegularExpression rest(QStringLiteral("(?ms)^\\[templates\\].*")); toml.remove(rest);
        put(t + "/wallust.toml", toml + QStringLiteral("\n[templates]\nj = { src = \"wallust-colors.json\", dst = \"%1/out.json\" }\n").arg(t));
        put(t + "/templates/wallust-colors.json", text(Conf + "/templates/wallust-colors.json"));
        const QString bad = run({ "-d", t, "-s", "-q", "run", image });
        if (!bad.isEmpty() || !load(t + "/out.json", p)) die(QStringLiteral("wallust could not read the picture, colours left alone: ") + bad);
    }
    while (accent.startsWith(u'#')) accent.remove(0, 1);
    polish(p, accent.isEmpty() ? QString() : u'#' + accent);
    QJsonObject c; for (int i = 0; i < 16; i++) c[QStringLiteral("color%1").arg(i)] = p.col[i];
    put(t + "/umbra.json", QString::fromUtf8(QJsonDocument(QJsonObject { { "wallpaper", image }, { "alpha", "100" }, { "special", QJsonObject { { "background", p.bg }, { "foreground", p.fg }, { "cursor", p.cursor } } }, { "colors", c } }).toJson()));
    QDir().mkpath(QFileInfo(Now).path()); QDir().mkpath(QFileInfo(Conf).path() + "/btop/themes");
    const QString bad = run({ "-q", "cs", "-f", "pywal", t + "/umbra.json" });
    if (!bad.isEmpty()) die(QStringLiteral("wallust could not write the colour files: ") + bad);
    printf("%s\n", qPrintable(p.col[4]));
}

static void swapLine(QString &s, const QString &key, const QString &value) { s.replace(QRegularExpression(QStringLiteral("(?m)^\\$%1: .*$").arg(key)), QStringLiteral("$%1: %2;").arg(key, value)); }
static void fill() {
    Palette p; if (!load(Now, p)) die(QStringLiteral("no palette yet"));
    const QString accent = p.col[4]; QString ink; std::array<double, 3> best { -1, -1, -1 };
    for (const QString &c : { p.bg, p.fg, QStringLiteral("#000000"), QStringLiteral("#FFFFFF") }) { const double k = contrast(c, accent); const std::array<double, 3> now { double(k >= 4.5), double(c == p.bg || c == p.fg), k }; if (now > best) { best = now; ink = c; } }
    QString f = State + "/material_colors.scss";
    if (QFile::exists(f)) {
        QString s = text(f);
        for (int i = 0; i < 16; i++) swapLine(s, QStringLiteral("term%1").arg(i), i == 0 ? p.bg : i == 7 ? p.fg : p.col[i]);
        for (const auto &[k, v] : std::initializer_list<std::pair<const char *, QString>> { { "background", p.bg }, { "onBackground", p.fg }, { "surface", p.bg }, { "surfaceDim", p.bg }, { "onSurface", p.fg }, { "primary", accent }, { "onPrimary", ink } }) swapLine(s, QString::fromLatin1(k), v);
        put(f, s);
    }
    f = State + "/colors.json";
    if (QFile::exists(f)) {
        QString s = text(f);
        for (const auto &[k, v] : { std::pair(QStringLiteral("primary"), accent), std::pair(QStringLiteral("on_primary"), ink) }) s.replace(QRegularExpression(QStringLiteral("(\"%1\"\\s*:\\s*)\"[^\"]*\"").arg(k)), QStringLiteral("\\1\"%1\"").arg(v));
        put(f, s);
    }
}

// ---- the terminal
struct Lch { double L, c, h; };
static Lch lch(const QString &x) {
    const C3 v = rgb(x); const double r = straight(v[0]), g = straight(v[1]), b = straight(v[2]);
    auto root = [](double i) { return std::pow(std::abs(i), 1.0 / 3); };
    const double l = root(.4122215 * r + .5363325 * g + .0514460 * b), m = root(.2119035 * r + .6806995 * g + .1073970 * b), s = root(.0883025 * r + .2817188 * g + .6299787 * b);
    const double L = .2104543 * l + .7936178 * m - .0040720 * s, p = 1.9779985 * l - 2.4285922 * m + .4505937 * s, q = .0259040 * l + .7827718 * m - .8086758 * s;
    return { L, std::hypot(p, q), mod(std::atan2(q, p) * (180.0 / M_PI), 360) };
}
static QString unlch(double L, double c, double h) {
    for (;;) {
        const double x = c * std::cos(h * (M_PI / 180)), y = c * std::sin(h * (M_PI / 180));
        auto cube = [](double i) { return std::pow(i, 3.0); };
        const double l = cube(L + .3963378 * x + .2158038 * y), m = cube(L - .1055613 * x - .0638542 * y), s = cube(L - .0894842 * x - 1.2914855 * y);
        C3 v { 4.0767417 * l - 3.3077116 * m + .2309699 * s, -1.2684380 * l + 2.6097574 * m - .3413194 * s, -.0041961 * l - .7034186 * m + 1.7076147 * s };
        if (c <= 0 || std::all_of(v.begin(), v.end(), [](double i) { return -.001 <= i && i <= 1.001; })) { for (double &i : v) { i = std::max(0.0, std::min(1.0, i)); i = i <= .0031308 ? 12.92 * i : 1.055 * std::pow(i, 1 / 2.4) - .055; } return hexa(v); }
        c = std::max(0.0, c - .005);
    }
}
static const std::map<int, std::pair<double, double>> Means { { 1, { 25, 12 } }, { 2, { 145, 25 } }, { 3, { 85, 20 } } };
static QString stronger(const QString &c, int i, const QString &accent) {
    auto [L, strong, hue] = lch(c); const auto m = Means.find(i); const bool means = m != Means.end();
    if (strong < .02) hue = means ? m->second.first : lch(accent).h;
    if (means) { const auto [home, far] = m->second; const double off = mod(hue - home + 180, 360) - 180; hue = home + std::max(-far, std::min(far, off)); }
    return unlch(L, std::max(strong, means ? .11 : .06), hue);
}

struct Pixels { int w = 0, h = 0; std::vector<unsigned char> at; };      // red, green, blue
struct JpegStop { jpeg_error_mgr m; jmp_buf back; };
// a JPEG is taken an eighth, a quarter or half as large where that is enough, as the Python version does
static bool jpeg(const QString &path, Pixels &p) {
    FILE *f = fopen(QFile::encodeName(path).constData(), "rb"); if (!f) return false;
    jpeg_decompress_struct c; JpegStop e; c.err = jpeg_std_error(&e.m); e.m.error_exit = [](j_common_ptr x) { longjmp(reinterpret_cast<JpegStop *>(x->err)->back, 1); }; e.m.output_message = [](j_common_ptr) {};
    if (setjmp(e.back)) { jpeg_destroy_decompress(&c); fclose(f); return false; }
    jpeg_create_decompress(&c); jpeg_stdio_src(&c, f); jpeg_read_header(&c, TRUE);
    if (c.jpeg_color_space == JCS_CMYK || c.jpeg_color_space == JCS_YCCK) { jpeg_destroy_decompress(&c); fclose(f); return false; }
    const int most = int(std::min(c.image_width / 480, c.image_height / 270)); int by = 1; for (int s : { 8, 4, 2, 1 }) if (most >= s) { by = s; break; }
    c.scale_num = 1; c.scale_denom = by; c.out_color_space = JCS_RGB; jpeg_start_decompress(&c);
    p.w = int(c.output_width); p.h = int(c.output_height); p.at.resize(size_t(p.w) * p.h * 3);
    while (c.output_scanline < c.output_height) { JSAMPROW row = p.at.data() + size_t(c.output_scanline) * p.w * 3; jpeg_read_scanlines(&c, &row, 1); }
    jpeg_finish_decompress(&c); jpeg_destroy_decompress(&c); fclose(f); return true;
}
static bool picture(const QString &path, Pixels &p) {
    QImageReader r(path); r.setDecideFormatFromContent(true); const bool isJpeg = r.format() == "jpeg"; if (isJpeg && jpeg(path, p)) return true;
    r.setAutoTransform(false); QImageReader::setAllocationLimit(0); QImage i = r.read(); if (i.isNull()) return false;
    i = i.convertToFormat(QImage::Format_ARGB32); p.w = i.width(); p.h = i.height(); p.at.resize(size_t(p.w) * p.h * 3); auto *o = p.at.data();
    for (int y = 0; y < p.h; y++) { auto *l = reinterpret_cast<const QRgb *>(i.constScanLine(y)); for (int x = 0; x < p.w; x++) { *o++ = uchar(qRed(l[x])); *o++ = uchar(qGreen(l[x])); *o++ = uchar(qBlue(l[x])); } }
    return true;
}
// the mean of what lies under each new pixel, first across, then down, in whole numbers (Pillow's Image.BOX)
static Pixels box(const Pixels &p, int w, int h) {
    constexpr int Bits = 32 - 8 - 2; struct Part { int from; std::vector<int> k; };
    auto parts = [](int in, int out) {
        std::vector<Part> all; const double scale = double(in) / out, wide = std::max(1.0, scale), support = .5 * wide;
        for (int i = 0; i < out; i++) {
            const double centre = (i + .5) * scale; const int a = std::max(0, int(centre - support + .5)), b = std::min(in, int(centre + support + .5)) - a;
            std::vector<double> k; double sum = 0; for (int x = 0; x < b; x++) { const double at = (x + a - centre + .5) * (1 / wide), v = at > -.5 && at <= .5 ? 1 : 0; k.push_back(v); sum += v; }
            Part q { a, {} }; for (double v : k) { if (sum != 0) v /= sum; q.k.push_back(int(.5 + v * (1 << Bits))); } all.push_back(std::move(q));
        }
        return all;
    };
    auto clip = [](int v) { return uchar(std::clamp(v >> Bits, 0, 255)); };
    Pixels a { w, p.h, std::vector<uchar>(size_t(w) * p.h * 3) }, b { w, h, std::vector<uchar>(size_t(w) * h * 3) };
    const auto across = parts(p.w, w), down = parts(p.h, h);
    for (int y = 0; y < p.h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 3; c++) { int s = 1 << (Bits - 1); const Part &q = across[x]; for (size_t i = 0; i < q.k.size(); i++) s += p.at[(size_t(y) * p.w + q.from + i) * 3 + c] * q.k[i]; a.at[(size_t(y) * w + x) * 3 + c] = clip(s); }
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 3; c++) { int s = 1 << (Bits - 1); const Part &q = down[y]; for (size_t i = 0; i < q.k.size(); i++) s += a.at[((q.from + i) * w + x) * 3 + c] * q.k[i]; b.at[(size_t(y) * w + x) * 3 + c] = clip(s); }
    return b;
}
static std::pair<double, QString> shines(const QString &image, const QString &bg) {
    const bool dark = light(bg) < .18; Pixels p; if (!picture(image, p)) return { .85, bg };
    p = box(p, 48, 27);
    std::vector<std::pair<double, QString>> px; for (size_t i = 0; i < p.at.size(); i += 3) { const QString c = hexa({ p.at[i] / 255.0, p.at[i + 1] / 255.0, p.at[i + 2] / 255.0 }); px.emplace_back(light(c), c); }
    std::stable_sort(px.begin(), px.end(), [dark](const auto &a, const auto &b) { return dark ? a.first > b.first : a.first < b.first; });
    const QString worst = px[px.size() / 20].second;
    double sum = 0; for (const auto &c : px) sum += c.first; const double mean = sum / double(px.size()); double off = 0; for (const auto &c : px) off += std::pow(c.first - mean, 2);
    const double busy = std::min(1.0, std::pow(off / double(px.size()), .5) / .25);
    const C3 x = rgb(bg), y = rgb(worst); auto through = [&](double a) { return hexa({ a * x[0] + (1 - a) * y[0], a * x[1] + (1 - a) * y[1], a * x[2] + (1 - a) * y[2] }); };
    double a = .78 + .06 * busy; while (a < .96 && contrast(through(a), bg) > 1.3) a += .01;
    return { a, through(a) };
}
static void terminal(const QString &image, int tall, bool plain) {
    Palette p; if (!load(Now, p)) die(QStringLiteral("no palette yet"));
    const QString bg = p.bg; QString fg = p.fg; auto c = p.col; c[0] = bg; c[7] = fg; QStringList extra;
    if (!plain) {
        const auto [solid, behind] = shines(image, bg);
        for (int i : { 1, 2, 3, 5, 6 }) { c[i] = stronger(c[i], i, c[4]); c[i + 8] = stronger(c[i + 8], i, c[4]); }
        for (int i = 1; i < 16; i++) c[i] = readable(c[i], behind, i == 7 || i == 15 ? 7 : 4.5);
        fg = c[7];
        char s[16]; snprintf(s, sizeof s, "%.2f", solid); QString n = QString::fromLatin1(s); if (n.endsWith(u'0') && !n.endsWith(QStringLiteral(".0"))) n.chop(1);
        extra << QStringLiteral("background-opacity = ") + n << QStringLiteral("minimum-contrast = 1.5");
        if (tall) extra << QStringLiteral("font-size = %1").arg(tall <= 800 ? 11 : tall <= 1200 ? 12 : tall <= 1500 ? 13 : 14);
    }
    const QString f = State + "/material_colors.scss";
    if (QFile::exists(f)) { QString s = text(f); for (int i = 0; i < 16; i++) swapLine(s, QStringLiteral("term%1").arg(i), c[i]); put(f, s); }
    QStringList o { "background = " + bg.mid(1), "foreground = " + fg.mid(1), "cursor-color = " + fg.mid(1), "selection-background = " + c[8].mid(1), "selection-foreground = " + (contrast(c[15], c[8]) >= 4.5 ? c[15] : bg).mid(1) };
    for (int i = 0; i < 16; i++) o << QStringLiteral("palette = %1=%2").arg(i).arg(c[i].mid(1));
    printf("%s\n", qPrintable((o + extra).join(u'\n')));
}
static void border(const QString &config) {
    Palette p; static const QRegularExpression real(QStringLiteral("^#[0-9a-fA-F]{6}$"));
    if (!load(Now, p) || !real.match(p.col[4]).hasMatch()) die(QStringLiteral("no usable palette, niri's settings left alone"));
    QString line = QStringLiteral("#"); for (int i : { 1, 3, 5 }) line += QStringLiteral("%1").arg(std::min(255, int(p.col[4].mid(i, 2).toInt(nullptr, 16) * 1.3)), 2, 16, QLatin1Char('0')).toUpper();
    const QString old = text(config); QString s = old; s.replace(QRegularExpression(QStringLiteral("(?<!in)(active-color) \"[^\"]*\"")), QStringLiteral("\\1 \"%1bb\"").arg(line));
    // written into the file itself: it may be a link
    if (s != old && !old.isEmpty()) { QFile f(config); if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(s.toUtf8()); }
}

int main(int n, char **v) {
    QCoreApplication app(n, v);
    Cache = env("XDG_CACHE_HOME", Home + "/.cache"); State = env("XDG_STATE_HOME", Home + "/.local/state") + "/quickshell/user/generated"; Conf = env("XDG_CONFIG_HOME", Home + "/.config") + "/wallust"; Now = Cache + "/wallust/colors.json";
    QStringList a = app.arguments().mid(1); const QString what = a.isEmpty() ? QString() : a.takeFirst(); QMap<QString, QString> o; QString first; bool plain = false;
    while (!a.isEmpty()) { const QString k = a.takeFirst(); if (k == "--plain") plain = true; else if (k.startsWith("--") && !a.isEmpty()) o[k.mid(2)] = a.takeFirst(); else first = k; }
    if (what == "make") make(o["image"], o["theme"], o["accent"]);
    else if (what == "fill") fill();
    else if (what == "terminal") terminal(o["image"], o["tall"].toInt(), plain);
    else if (what == "border") border(first);
    else { fprintf(stderr, "umbra-colours make | fill | terminal | border\n"); return 2; }
    return 0;
}
