#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>
#include <QtWebEngineQuick>

#include "backend.h"
#include "filepicker.h"
#include "sicsrclient.h"
#include "theme.h"
#include "translator.h"



#include "sapphire_tests.h"

int main(int argc, char **argv)
{
    QStandardPaths::setTestModeEnabled(true);
    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    SapphireTests tc;
    return QTest::qExec(&tc, argc, argv);
}
