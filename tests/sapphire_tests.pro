QT += core gui qml quick quickcontrols2 testlib dbus network webenginequick pdf pdfquick
CONFIG += c++17 testcase
TARGET = sapphire_tests
TEMPLATE = app

INCLUDEPATH += ../src

HEADERS += \
    ../src/alarmplayer.h \
    ../src/backend.h \
    ../src/filepicker.h \
    ../src/sicsrclient.h \
    ../src/theme.h \
    ../src/translator.h

SOURCES += \
    sapphire_tests.cpp \
    ../src/alarmplayer.cpp \
    ../src/backend.cpp \
    ../src/sicsrclient.cpp \
    ../src/theme.cpp \
    ../src/translator.cpp

RESOURCES += ../src/resources.qrc
