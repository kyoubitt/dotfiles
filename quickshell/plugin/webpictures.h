// Pictures from the web for the wallpaper picker's Online side. The same files as scripts/wallpaper-online.py makes, which does
// it when there is no plugin: ~/.cache/umbra/online/<id>.jpg (small), <id>-sharp.jpg and <id>.full.
// One open connection per site for all of them, shrunk on spare cores, and what was only passed by is dropped.
#pragma once
#include <QHash>
#include <QList>
#include <QNetworkAccessManager>
#include <QObject>
#include <QSet>
#include <QThreadPool>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

class WebPictures : public QObject {
    Q_OBJECT
    QML_ELEMENT
public:
    explicit WebPictures(QObject *parent = nullptr);
    ~WebPictures() override;
    Q_INVOKABLE void warm();                                 // connect before anything is asked for
    Q_INVOKABLE void small(const QVariantList &items);       // [{ id, small }]
    Q_INVOKABLE void look(const QVariantList &items);        // [{ id, url }], nearest first; these and no others
    Q_INVOKABLE void stop();
signals:
    void smallReady(const QString &id, const QString &file, int light);
    void sharpReady(const QString &id, const QString &file);
private:
    struct Job { QString id; QUrl url; bool sharp; };
    struct Running { QNetworkReply *reply; double part = 0; };
    void next();
    void fetch(const Job &job);
    void make(const Job &job, const QByteArray &data);
    QNetworkAccessManager net;
    QThreadPool pool;
    QList<Job> wanted, previews;
    QHash<QString, Running> sharp, little;                   // under way
    QSet<QString> busy, failed;                              // being shrunk; not asked for over and over
};
