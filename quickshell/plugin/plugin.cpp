#include <QQmlEngineExtensionPlugin>
extern void qml_register_types_Umbra_Windows();
class UmbraWindowsPlugin : public QQmlEngineExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlEngineExtensionInterface_iid)
public:
    explicit UmbraWindowsPlugin(QObject *parent = nullptr) : QQmlEngineExtensionPlugin(parent) { volatile auto keep = &qml_register_types_Umbra_Windows; Q_UNUSED(keep) }
};
#include "plugin.moc"
