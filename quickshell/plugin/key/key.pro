# umbra-key: hands a key from niri to the shell. Without Qt, so it starts at once
TEMPLATE = app
CONFIG -= qt
CONFIG += c++20 release cmdline
TARGET = umbra-key
OBJECTS_DIR = build
SOURCES += key.cpp
