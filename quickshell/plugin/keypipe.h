// Keys that niri hands on (key/key.cpp) arrive through a FIFO, one word a line. It stays open, so no press is missed and
// nothing has to be started again after each one.
#pragma once
#include <QObject>
#include <QSocketNotifier>
#include <QtQml/qqmlregistration.h>

class KeyPipe : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString name MEMBER m_name WRITE setName NOTIFY nameChanged)       // the file's name in XDG_RUNTIME_DIR
public:
    using QObject::QObject;
    ~KeyPipe() override;
    void setName(const QString &name);
signals:
    void nameChanged();
    void pressed(const QString &word);
private:
    void close();
    void read();
    QString m_name;
    QByteArray m_path, m_rest;
    int m_fd = -1;
    QSocketNotifier *m_watch = nullptr;
};
