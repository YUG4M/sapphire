// sapphire — keyboard-first college cockpit for Omarchy.

#include <QCoreApplication>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QStringList>
#include <QUrl>
#include <QtWebEngineQuick>

#include "backend.h"
#include "cli.h"
#include "portalfilepicker.h"
#include "theme.h"
#include "translator.h"

int main(int argc, char *argv[]) {
    QStringList rawArgs;
    rawArgs.reserve(argc);
    for (int i = 0; i < argc; ++i)
        rawArgs.append(QString::fromLocal8Bit(argv[i]));

    if (Cli::isHeadlessCommand(rawArgs))
        return Cli::run(argc, argv);

    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    app.setApplicationName("sapphire");
    app.setApplicationVersion("0.2.0");

    // Matches the window to sapphire.desktop, so Hyprland and the launcher pick
    // up the installed icon and window rules.
    app.setDesktopFileName("sapphire");
    app.setWindowIcon(QIcon(":/sapphire.png"));

    QQuickStyle::setStyle("Material");

    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    PortalFilePicker picker;
    Backend backend({}, &picker);

    // Support `sapphire open <file.ics>` or `sapphire <file.ics>` from the launcher.
    for (int i = 1; i < rawArgs.size(); ++i) {
        const QString &arg = rawArgs.at(i);
        if (arg == "open" || arg.startsWith('-'))
            continue;
        if (QFileInfo::exists(arg)) {
            backend.importIcsFromFile(arg);
            break;
        }
    }

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &backend, &Backend::refreshTranslations);
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first())) {
        auto wasFullscreen = std::make_shared<bool>(false);
        auto inTakeover = std::make_shared<bool>(false);
        QObject::connect(&backend, &Backend::alarmTakeoverRequested, win,
                         [win, &backend, wasFullscreen, inTakeover](bool active) {
            if (active) {
                if (!backend.alarmTakeoverEnabled())
                    return;
                if (!*inTakeover) {
                    *wasFullscreen = (win->windowState() & Qt::WindowFullScreen) != 0;
                    *inTakeover = true;
                }
                win->show();
                win->showFullScreen();
                win->raise();
                win->requestActivate();
                if (!qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) {
                    const QString hyprctl = QStandardPaths::findExecutable("hyprctl");
                    if (!hyprctl.isEmpty()) {
                        QProcess::startDetached(
                            hyprctl,
                            {"dispatch", "focuswindow", "pid:" + QString::number(QCoreApplication::applicationPid())});
                    }
                }
            } else if (*inTakeover) {
                *inTakeover = false;
                if (!*wasFullscreen && (win->windowState() & Qt::WindowFullScreen))
                    win->showNormal();
            }
        });
    }

    return app.exec();
}
