// After app_rank.py from ilyamiro/serpantinum (AGPL-3.0)
#include "appuse.h"
#include <QDate>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSet>
#include <QTime>
#include <cmath>
#include <fcntl.h>
#include <sqlite3.h>
#include <sys/file.h>
#include <unistd.h>

static constexpr double HALF_LIFE_DAYS = 7, SECONDS_PER_START = 90, A_DAY_COUNTS = 300;
static constexpr int KEPT_DAYS = 60;

static QString folder(const char *env, const char *otherwise) { const QString d = qEnvironmentVariable(env); return d.isEmpty() ? QDir::homePath() + otherwise : d; }
static QString statsFile() { const QString d = folder("QS_STATE_APPLAUNCHER", "/.local/state/quickshell/applauncher"); QDir().mkpath(d); return d + "/launch_stats.json"; }
static double weight(const QString &day, const QDate &today, bool &ok)
{
    const QDate d = QDate::fromString(day, Qt::ISODate); ok = d.isValid();
    return ok ? std::pow(0.5, double(std::max<qint64>(0, d.daysTo(today))) / HALF_LIFE_DAYS) : 0;
}
// name to days; `broken` when there is a file that can't be read as that
static QJsonObject starts(bool *broken = nullptr)
{
    QFile f(statsFile()); if (!f.exists()) return {};
    QJsonParseError e; const bool open = f.open(QIODevice::ReadOnly);
    const QJsonDocument d = open ? QJsonDocument::fromJson(f.readAll(), &e) : QJsonDocument();
    if (!d.isObject()) { if (broken) *broken = true; return {}; }
    QJsonObject o = d.object();
    // from before the days were counted apart: as if it had been three days ago
    for (auto it = o.begin(); it != o.end();) { if (it->isDouble()) *it = QJsonObject{{QDate::currentDate().addDays(-3).toString(Qt::ISODate), std::trunc(it->toDouble())}}; if (it->isObject()) ++it; else it = o.erase(it); }
    return o;
}

struct Base {
    sqlite3 *db = nullptr; sqlite3_stmt *ask = nullptr;
    Base()
    {
        QString p = folder("QS_STATE_FOCUSTIME", "/.local/state/quickshell/focustime") + "/focustime.db";
        if (!QFile::exists(p)) p = QDir::homePath() + "/.local/share/focustime/focustime.db";
        if (QFile::exists(p) && sqlite3_open_v2(QFile::encodeName(p).constData(), &db, SQLITE_OPEN_READONLY, nullptr) != SQLITE_OK) { sqlite3_close(db); db = nullptr; }
        if (db) sqlite3_busy_timeout(db, 200);
    }
    ~Base() { sqlite3_finalize(ask); sqlite3_close(db); }
    bool prepare(const char *sql) { sqlite3_finalize(ask); ask = nullptr; return db && sqlite3_prepare_v2(db, sql, -1, &ask, nullptr) == SQLITE_OK; }
    void bind(int i, const QString &s) { sqlite3_bind_text(ask, i, s.toUtf8().constData(), -1, SQLITE_TRANSIENT); }
    QString text(int i) const { return QString::fromUtf8(reinterpret_cast<const char *>(sqlite3_column_text(ask, i))); }
    double number(int i) const { return sqlite3_column_double(ask, i); }
};

QVariantMap AppUse::scores() const
{
    const QDate today = QDate::currentDate(); QVariantMap focus, launch, context; bool ok;
    const QJsonObject all = starts();
    for (auto a = all.begin(); a != all.end(); ++a) {
        double sum = 0; const QJsonObject days = a->toObject();
        for (auto d = days.begin(); d != days.end(); ++d) { const double w = weight(d.key(), today, ok); if (ok) sum += d->toDouble() * w; }
        launch[a.key()] = sum * SECONDS_PER_START;
    }
    Base b;
    if (b.prepare("SELECT app_class, log_date, SUM(seconds) FROM focus_log WHERE log_date >= ? GROUP BY app_class, log_date")) {
        b.bind(1, today.addDays(-KEPT_DAYS).toString(Qt::ISODate));
        struct App { QSet<QString> days; double seconds = 0; }; QHash<QString, App> apps;
        while (sqlite3_step(b.ask) == SQLITE_ROW) {
            const QString app = b.text(0).toLower(), day = b.text(1); if (app.isEmpty()) continue;
            App &x = apps[app]; const double w = weight(day, today, ok); if (!ok) continue;
            x.seconds += b.number(2) * w; x.days << day;
        }
        for (auto [app, x] : apps.asKeyValueRange()) focus[app] = x.seconds + double(x.days.size()) * A_DAY_COUNTS;
    }
    if (b.prepare("SELECT app_class, SUM(seconds) FROM focus_hourly WHERE log_date >= ? AND hour IN (?, ?, ?) GROUP BY app_class")) {
        const int h = QTime::currentTime().hour(); b.bind(1, today.addDays(-14).toString(Qt::ISODate));
        sqlite3_bind_int(b.ask, 2, (h + 23) % 24); sqlite3_bind_int(b.ask, 3, h); sqlite3_bind_int(b.ask, 4, (h + 1) % 24);
        while (sqlite3_step(b.ask) == SQLITE_ROW) { const QString app = b.text(0).toLower(); if (!app.isEmpty()) context[app] = b.number(1); }
    }
    return {{"focus", focus}, {"launch", launch}, {"context", context}};
}
void AppUse::started(const QString &name)
{
    if (name.isEmpty()) return;
    const QString file = statsFile(); const QDate today = QDate::currentDate(); const QString key = today.toString(Qt::ISODate);
    const int lock = open(QFile::encodeName(file + ".lock").constData(), O_WRONLY | O_CREAT | O_CLOEXEC, 0644);
    if (lock >= 0) for (int i = 0; flock(lock, LOCK_EX | LOCK_NB) && i < 20; i++) usleep(2000);       // whoever has it is done in a moment
    bool broken = false; QJsonObject all = starts(&broken);
    // a file that can't be read is kept beside the new one
    if (broken) QFile::copy(file, file + ".broken");
    QJsonObject days = all[name].toObject(); days[key] = days[key].toDouble() + 1;
    for (auto d = days.begin(); d != days.end();) { const QDate at = QDate::fromString(d.key(), Qt::ISODate); if (!at.isValid() || at < today.addDays(-KEPT_DAYS)) d = days.erase(d); else ++d; }
    all[name] = days;
    QSaveFile f(file); if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(all).toJson(QJsonDocument::Compact)); f.commit(); }
    if (lock >= 0) ::close(lock);
}
