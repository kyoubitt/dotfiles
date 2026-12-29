// What is in a folder, as the views see it: sorted, filtered, searched, with what is chosen. Reading happens on another
// thread, and a change on the drive only touches the rows that changed, so the view keeps its place.
#pragma once
#include <QAbstractListModel>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QSet>
#include <QTimer>
#include <atomic>
#include <memory>

struct Entry {
    QString path, name, kind, where;            // where: the folder below this one, for things a search found; for the trash, where it was
    qint64 size = 0;
    qint64 time = 0;
    bool dir = false, link = false, hidden = false;
    bool operator==(const Entry &) const = default;
};
QString kindOf(const QString &name, bool dir);
QList<Entry> readFolder(const QString &path, bool hidden, const QString &query, const std::atomic<bool> &stop, QString &error, bool &more);

class Folder : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(bool isTrash READ isTrash NOTIFY pathChanged)
    Q_PROPERTY(bool writable READ writable NOTIFY loaded)
    Q_PROPERTY(bool hidden MEMBER m_hidden WRITE setHidden NOTIFY viewChanged)
    Q_PROPERTY(QString sortBy MEMBER m_sort WRITE setSort NOTIFY viewChanged)
    Q_PROPERTY(bool backwards MEMBER m_back WRITE setBack NOTIFY viewChanged)
    Q_PROPERTY(QString query MEMBER m_query WRITE setQuery NOTIFY viewChanged)
    Q_PROPERTY(int count READ rowCountQml NOTIFY countChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool more READ more NOTIFY loaded)
    Q_PROPERTY(QString error READ error NOTIFY loaded)
    Q_PROPERTY(int chosenCount READ chosenCount NOTIFY chosenChanged)
    Q_PROPERTY(qint64 chosenSize READ chosenSize NOTIFY chosenChanged)
    Q_PROPERTY(int current READ current NOTIFY chosenChanged)
public:
    enum Role { Path = Qt::UserRole + 1, Name, Dir, Size, Time, Kind, Link, Hidden, Where, Chosen };
    explicit Folder(QObject *parent = nullptr);
    ~Folder() override;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : int(m_rows.size()); }
    int rowCountQml() const { return int(m_rows.size()); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    void setPath(const QString &p);
    bool isTrash() const { return m_path == "trash:"; }
    bool writable() const;
    void setHidden(bool v) { if (v != m_hidden) { m_hidden = v; emit viewChanged(); reload(); } }
    void setSort(const QString &v) { if (v != m_sort) { m_sort = v; emit viewChanged(); reload(); } }
    void setBack(bool v) { if (v != m_back) { m_back = v; emit viewChanged(); reload(); } }
    void setQuery(const QString &v) { if (v != m_query) { m_query = v; emit viewChanged(); m_wait.start(v.isEmpty() ? 0 : 160); } }
    bool busy() const { return m_busy; }
    bool more() const { return m_more; }
    QString error() const { return m_error; }
    int chosenCount() const { return int(m_chosen.size()); }
    qint64 chosenSize() const;
    int current() const;

    Q_INVOKABLE void reload();
    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE int rowOf(const QString &path) const;
    Q_INVOKABLE int rowStarting(const QString &letters, int after) const;
    Q_INVOKABLE void choose(int row, const QString &how = "one");      // one, flip, range
    Q_INVOKABLE void chooseRows(const QList<int> &rows, bool add);
    Q_INVOKABLE void chooseAll();
    Q_INVOKABLE void chooseNone();
    Q_INVOKABLE QStringList chosen() const;                             // in the order they are shown
    Q_INVOKABLE void chooseWhenThere(const QStringList &paths);         // new things get chosen as soon as they show up
signals:
    void pathChanged();
    void viewChanged();
    void countChanged();
    void busyChanged();
    void loaded();
    void chosenChanged();
    void arrived(int row);                                              // something from chooseWhenThere is here
private:
    void take(QList<Entry> rows);
    void arrange(QList<Entry> &rows) const;
    void setChosen(const QSet<QString> &now);
    QString m_path, m_sort = "name", m_query, m_error, m_current, m_anchor;
    bool m_hidden = false, m_back = false, m_busy = false, m_more = false;
    QList<Entry> m_rows;
    QSet<QString> m_chosen;
    QStringList m_wanted;
    QFileSystemWatcher m_watch;
    QTimer m_wait;
    std::shared_ptr<std::atomic<bool>> m_stop;
};
