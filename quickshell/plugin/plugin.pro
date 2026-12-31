# Live pictures of the open windows, keys, the most used apps and pictures from the web, recordings, how busy the computer is, for Quickshell. `qmake6 && make` puts the module into ./Umbra/Windows.
TEMPLATE = lib
CONFIG += plugin c++20 release link_pkgconfig qmltypes
QT = core gui qml quick dbus network
PKGCONFIG += libpipewire-0.3 egl glesv2 libdrm sqlite3
QML_IMPORT_NAME = Umbra.Windows
QML_IMPORT_MAJOR_VERSION = 1
TARGET = umbrawindows
DESTDIR = Umbra/Windows
OBJECTS_DIR = build
MOC_DIR = build
RCC_DIR = build
SOURCES += plugin.cpp caster.cpp grabber.cpp windowview.cpp flipview.cpp keypipe.cpp appuse.cpp webpictures.cpp cliplist.cpp vitals.cpp
HEADERS += caster.h grabber.h picture.h windowview.h flipview.h keypipe.h appuse.h webpictures.h cliplist.h vitals.h
RESOURCES += shaders.qrc
QMAKE_POST_LINK = cp $$PWD/qmldir Umbra/Windows/qmldir
