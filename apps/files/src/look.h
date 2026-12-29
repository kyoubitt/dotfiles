// Umbra's look for programs of their own: colours from the wallpaper, glass, corners and motion from the shell's settings.
// Both are read again when they change. The formulas are the ones in modules/bars/BarStyle.qml.
#pragma once
#include <QColor>
#include <QFileSystemWatcher>
#include <QJsonObject>
#include <QObject>
#include <QTimer>

class Look : public QObject {
    Q_OBJECT
#define P(type, name) Q_PROPERTY(type name MEMBER name NOTIFY changed) type name
public:
    P(QColor, surface); P(QColor, glass); P(QColor, solid); P(QColor, card); P(QColor, cardHigh); P(QColor, text); P(QColor, subtext); P(QColor, faint);
    P(QColor, accent); P(QColor, onAccent); P(QColor, danger); P(QColor, warning); P(QColor, success);
    P(int, small); P(int, medium); P(int, large);
    P(qreal, pace); P(qreal, scale); P(QString, font);
#undef P
    explicit Look(QObject *parent = nullptr);
    Q_INVOKABLE int ms(int n) const { return qRound(n * pace); }
    Q_INVOKABLE int px(qreal n) const { return qRound(n * scale); }
    // the page of our own settings: files.* in the shell's config, read only
    Q_INVOKABLE QVariant option(const QString &key, const QVariant &otherwise) const;
signals:
    void changed();
private:
    void read();
    QFileSystemWatcher m_watch; QTimer m_soon;
    QString m_config, m_colours;
    QJsonObject m_options;
};
