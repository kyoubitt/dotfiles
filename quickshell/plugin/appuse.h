// Which apps are used most, for the launcher. The same numbers from the same files as modules/launcher/app_rank.py, which
// does it when there is no plugin; both can be used in turn.
#pragma once
#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class AppUse : public QObject {
    Q_OBJECT
    QML_ELEMENT
public:
    using QObject::QObject;
    Q_INVOKABLE QVariantMap scores() const;                  // focus, launch, context: name to score
    Q_INVOKABLE void started(const QString &name);           // one more start today
};
