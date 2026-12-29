// The sidebar: your own folders and the drives, which come and go by themselves (UDisks2).
#pragma once
#include <QObject>
#include <QTimer>
#include <QVariantList>

class Places : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList folders READ folders NOTIFY changed)
    Q_PROPERTY(QVariantList drives READ drives NOTIFY changed)
public:
    explicit Places(QObject *parent = nullptr);
    QVariantList folders() const { return m_folders; }
    QVariantList drives() const { return m_drives; }
    Q_INVOKABLE void mount(const QString &id);
    Q_INVOKABLE void eject(const QString &id);
public slots:
    void look();
signals:
    void changed();
    void ready(const QString &id, const QString &path);     // a drive that was asked for can be opened
    void said(const QString &text, bool bad);
private:
    QVariantList m_folders, m_drives;
    QTimer m_soon, m_slow;
};
