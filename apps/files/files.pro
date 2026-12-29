QT = core gui quick dbus concurrent
CONFIG += c++20 warn_on release
TARGET = umbra-files
HEADERS = src/fsx.h src/folder.h src/ops.h src/places.h src/look.h src/thumbs.h src/desk.h
SOURCES = src/main.cpp src/fsx.cpp src/folder.cpp src/ops.cpp src/places.cpp src/look.cpp src/thumbs.cpp src/desk.cpp
RESOURCES = qml/qml.qrc
