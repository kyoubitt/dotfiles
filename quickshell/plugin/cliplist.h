// The newest recordings in a folder: file, length and small picture. It watches the folder, so the list is there before anybody
// looks. Lengths are read from the videos themselves; only a small picture that does not exist yet needs a program (clip.sh).
#pragma once
#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class ClipList : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString folder MEMBER m_folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(QString maker MEMBER m_maker NOTIFY makerChanged)      // clip.sh
    Q_PROPERTY(int most MEMBER m_most NOTIFY mostChanged)
    Q_PROPERTY(QVariantList files READ files NOTIFY filesChanged)     // { file, pic, len }
    Q_PROPERTY(bool looked READ looked NOTIFY filesChanged)
public:
    explicit ClipList(QObject *parent = nullptr);
    ~ClipList() override;
    void setFolder(const QString &folder);
    QVariantList files() const { return m_files; }
    bool looked() const { return m_looked; }
    Q_INVOKABLE void refresh();
signals:
    void folderChanged();
    void makerChanged();
    void mostChanged();
    void filesChanged();
private:
    void take(const QVariantList &files, const QString &folder);
    void next();
    QString m_folder, m_maker;
    int m_most = 4;
    QVariantList m_files;
    bool m_looked = false, m_busy = false, m_again = false;
    QStringList m_missing, m_tried;
    QFileSystemWatcher m_watch;
    QTimer m_soon;
    QProcess m_make;
};
