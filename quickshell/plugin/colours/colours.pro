# umbra-colours: the same as scripts/colors/palette.py and niri/scripts/sync-colors.sh, without starting Python for it
TEMPLATE = app
CONFIG += c++20 release cmdline link_pkgconfig
QT = core gui
PKGCONFIG += libjpeg
TARGET = umbra-colours
OBJECTS_DIR = build
SOURCES += colours.cpp
