// umbra-files [FOLDER or FILE]: Umbra's file manager. A file opens its folder with the file chosen.
#include "desk.h"
#include "folder.h"
#include "look.h"
#include "ops.h"
#include "places.h"
#include "thumbs.h"
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QUrl>

int main(int argc, char **argv)
{
    // started from a session that lists only extra program folders, "Open with" would be empty
    if (QByteArray dirs = qgetenv("XDG_DATA_DIRS"); !dirs.isEmpty() && !dirs.split(':').contains("/usr/share")) qputenv("XDG_DATA_DIRS", dirs + ":/usr/local/share:/usr/share");
    qunsetenv("QT_STYLE_OVERRIDE");                         // no widgets here, and it only warns
    qputenv("QT_QPA_PLATFORMTHEME", "");
    QGuiApplication app(argc, argv);
    app.setApplicationName("Umbra Files");
    app.setDesktopFileName("umbra-files");
    QImageReader::setAllocationLimit(512);
    QString dir = QDir::homePath(), pick;
    if (app.arguments().size() > 1) {
        const QString a = app.arguments().at(1);
        if (a == "trash:" || a.startsWith("trash:/")) dir = "trash:";
        else {
            const QFileInfo f(a.startsWith("file:") ? QUrl(a).toLocalFile() : a);
            if (f.isDir()) dir = f.absoluteFilePath();
            else if (f.exists()) { dir = f.absolutePath(); pick = f.absoluteFilePath(); }
        }
    }
    qmlRegisterType<Folder>("Umbra", 1, 0, "Folder");
    Look look; Ops ops; Places places; Desk desk;
    QQmlApplicationEngine e;
    e.addImageProvider("thumb", new Thumbs);
    e.rootContext()->setContextProperties({{"Look", QVariant::fromValue(&look)}, {"Ops", QVariant::fromValue(&ops)}, {"Places", QVariant::fromValue(&places)}, {"Desk", QVariant::fromValue(&desk)}, {"startDir", dir}, {"startPick", pick}});
    e.load(QUrl("qrc:/Main.qml"));
    return e.rootObjects().isEmpty() ? 1 : app.exec();
}
