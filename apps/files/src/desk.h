// The rest of the desktop: opening things, which program opens what, the clipboard, the wallpaper, and small facts.
#pragma once
#include <QObject>
#include <QVariantList>
#include <QStringList>
#include <QUrl>

class Desk : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList cut READ cut NOTIFY clipChanged)             // what waits to be moved, shown faint
    Q_PROPERTY(bool canPaste READ canPaste NOTIFY clipChanged)
    Q_PROPERTY(QString home READ home CONSTANT)
public:
    explicit Desk(QObject *parent = nullptr);
    QString home() const;
    QStringList cut() const { return m_cut; }
    bool canPaste() const;
    Q_INVOKABLE QString open(const QString &path);                      // empty, or why it is not opened
    Q_INVOKABLE QVariantList apps(const QString &path) const;
    Q_INVOKABLE void openWith(const QString &app, const QStringList &paths, bool always);
    Q_INVOKABLE void copy(const QStringList &paths, bool cut);
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE QVariantMap clip() const;                               // paths, cut
    Q_INVOKABLE void forgetCut();
    Q_INVOKABLE void wallpaper(const QString &path);
    Q_INVOKABLE void terminal(const QString &dir);
    Q_INVOKABLE QStringList paths(const QList<QUrl> &urls) const;
    Q_INVOKABLE QStringList uris(const QStringList &paths) const;
    Q_INVOKABLE QString url(const QString &path) const { return QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded); }
    Q_INVOKABLE QString thumb(const QString &path, double time) const;
    Q_INVOKABLE bool sameDrive(const QString &a, const QString &b) const;
    Q_INVOKABLE int keys() const;                                       // held right now, also while dragging
    Q_INVOKABLE bool isDir(const QString &path) const;
    Q_INVOKABLE QVariantMap entry(const QString &path) const;           // there, kind, size, time
    Q_INVOKABLE QString parentOf(const QString &path) const;
    Q_INVOKABLE QString typed(const QString &text, const QString &dir) const;
    Q_INVOKABLE QStringList complete(const QString &text, const QString &dir) const;
    Q_INVOKABLE QVariantList crumbs(const QString &path) const;
    Q_INVOKABLE QString bytes(double n) const;
    Q_INVOKABLE QString when(double ms) const;
    Q_INVOKABLE QString head(const QString &path) const;                // the start of a text file, for the preview
    Q_INVOKABLE QVariantMap facts(const QString &path) const;
    Q_INVOKABLE void weigh(const QString &path);                        // answers with weighed()
signals:
    void clipChanged();
    void weighed(const QString &path, double bytes);
private:
    QStringList m_cut;
};
