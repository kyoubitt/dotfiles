// How busy the computer is, read straight from /proc and /sys: a fraction of a millisecond, where a shell script with its cat, grep
// and df takes tens. services/ResourceUsage.qml asks, and has the script for when there is no plugin.
#pragma once
#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class Vitals : public QObject {
    Q_OBJECT
    QML_ELEMENT
public:
    explicit Vitals(QObject *parent = nullptr);
    // idle, total (ticks), memTotal, memFree (kB), diskUsed, diskTotal (kB), diskPart (0 to 1), gpu (percent, -1: none), temp (thousandths, -1: none)
    Q_INVOKABLE QVariantMap read() const;
private:
    QByteArray m_gpu, m_temp;
};
