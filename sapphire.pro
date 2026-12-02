QT += core gui qml quick quickcontrols2 dbus network webenginequick pdf pdfquick

CONFIG += c++17 release
TARGET = sapphire
TEMPLATE = app

HEADERS += \
    src/credentialstore.h \
    src/attendanceparser.h \
    src/alarmplayer.h \
    src/backend.h \
    src/cli.h \
    src/filepicker.h \
    src/portalfilepicker.h \
    src/sicsrclient.h \
    src/theme.h \
    src/translator.h

SOURCES += \
    src/credentialstore.cpp \
    src/attendanceparser.cpp \
    src/backendattendance.cpp \
    src/backendblu.cpp \
    src/alarmplayer.cpp \
    src/backend.cpp \
    src/cli.cpp \
    src/main.cpp \
    src/portalfilepicker.cpp \
    src/sicsrclient.cpp \
    src/theme.cpp \
    src/translator.cpp

RESOURCES += src/resources.qrc
