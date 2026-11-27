#include "cli.h"

#include "backend.h"

#include <QCoreApplication>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QTimer>
#include <cstdio>

namespace {
void writeStdout(const QString &text) {
    std::fprintf(stdout, "%s\n", text.toUtf8().constData());
}

void writeStderr(const QString &text) {
    std::fprintf(stderr, "%s\n", text.toUtf8().constData());
}

QString argValue(const QStringList &args, const QString &flag) {
    const int idx = args.indexOf(flag);
    if (idx >= 0 && idx + 1 < args.size())
        return args.at(idx + 1);
    return {};
}

int printJsonResult(const QJsonObject &obj, int code) {
    writeStdout(QString::fromUtf8(QJsonDocument(obj).toJson(QJsonDocument::Indented)).trimmed());
    return code;
}

void printHelp() {
    writeStdout(
        "sapphire — keyboard-first college cockpit\n\n"
        "Usage:\n"
        "  sapphire [open] [calendar.ics]      Launch the desktop app\n"
        "  sapphire today [--json]             Show today's classes and pending tasks\n"
        "  sapphire attendance [--json]        Show attendance margins per course\n"
        "  sapphire study-stats [--json]       Show daily goal, streak, syllabus & flashcard stats\n"
        "  sapphire alarms [--json]            Show configured study/class alarms\n"
        "  sapphire check [--json]             Check data file, overdue tasks, and attendance\n"
        "  sapphire add-task --title T [--course C] [--due YYYY-MM-DD] [--kind K] [--json]\n"
        "  sapphire sync-sicsr [--batch CODE] [--json]  Sync weekly schedule from time-table.sicsr.ac.in\n"
        "  sapphire import-ics <file.ics> [--json]\n"
        "  sapphire export <out.json> [--json]\n"
        "  sapphire notify [--minutes N] [--json]\n"
        "  sapphire skill install [--json]     Install the Sapphire agent skill\n");
}
}  // namespace

bool Cli::isHeadlessCommand(const QStringList &args) {
    if (args.size() < 2)
        return false;
    const QString cmd = args.at(1);
    static const QStringList headless = {
        "today", "attendance", "study-stats", "alarms", "check", "add-task",
        "sync-sicsr", "import-ics", "export", "notify", "skill",
        "--help", "-h", "--version", "-v"
    };
    return headless.contains(cmd);
}

int Cli::run(int argc, char *argv[], const QString &dataDir) {
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QCoreApplication app(argc, argv);
    app.setApplicationName("sapphire");
    app.setApplicationVersion("0.2.0");

    const QStringList args = app.arguments();
    if (args.size() < 2)
        return 0;

    const QString cmd = args.at(1);
    const bool json = args.contains("--json");

    if (cmd == "--help" || cmd == "-h") {
        printHelp();
        return 0;
    }
    if (cmd == "--version" || cmd == "-v") {
        writeStdout("sapphire 0.2.0");
        return 0;
    }

    if (cmd == "skill") {
        if (args.size() < 3 || args.at(2) != "install") {
            writeStderr("Usage: sapphire skill install [--json]");
            return 1;
        }
        QFile res(":/skill.md");
        if (!res.open(QIODevice::ReadOnly)) {
            writeStderr("Bundled skill.md resource missing.");
            return 1;
        }
        const QByteArray content = res.readAll();
        QStringList targets;
        const QString home = QDir::homePath();
        targets << home + "/.gemini/config/skills/sapphire/SKILL.md";
        if (QFileInfo::exists(home + "/.claude"))
            targets << home + "/.claude/skills/sapphire/SKILL.md";

        QJsonArray installed;
        for (const QString &path : targets) {
            QDir().mkpath(QFileInfo(path).absolutePath());
            QSaveFile out(path);
            if (!out.open(QIODevice::WriteOnly)) {
                writeStderr(QStringLiteral("Failed to write %1: %2").arg(path, out.errorString()));
                return 1;
            }
            out.write(content);
            if (!out.commit()) {
                writeStderr(QStringLiteral("Failed to commit %1: %2").arg(path, out.errorString()));
                return 1;
            }
            installed.append(path);
        }
        if (json)
            return printJsonResult({{"ok", true}, {"installed", installed}}, 0);
        for (const auto &p : installed)
            writeStdout("Installed " + p.toString());
        return 0;
    }

    Backend backend(dataDir);

    if (cmd == "today") {
        const QVariantList slotsList = backend.todaySlots();
        const QVariantList tasksList = backend.tasks();
        if (json) {
            QJsonArray pendingTasks;
            for (const auto &v : tasksList) {
                const QVariantMap m = v.toMap();
                if (!m.value("completed").toBool())
                    pendingTasks.append(QJsonObject::fromVariantMap(m));
            }
            return printJsonResult({
                {"ok", true},
                {"nextClass", backend.nextClassSummary()},
                {"countdown", backend.nextClassCountdown()},
                {"focusMinutesToday", backend.focusMinutesToday()},
                {"dailyStudyGoalMinutes", backend.dailyStudyGoalMinutes()},
                {"classes", QJsonArray::fromVariantList(slotsList)},
                {"pendingTasks", pendingTasks}
            }, 0);
        }
        writeStdout("Next: " + backend.nextClassSummary());
        for (const auto &v : slotsList) {
            const QVariantMap m = v.toMap();
            writeStdout(QStringLiteral("  %1-%2  %3 (%4)")
                            .arg(m.value("startTime").toString(), m.value("endTime").toString(),
                                 m.value("courseCode").toString(), m.value("room").toString()));
        }
        writeStdout(QStringLiteral("Pending tasks: %1 (overdue: %2) · Focus: %3/%4m")
                        .arg(backend.pendingTaskCount())
                        .arg(backend.overdueCount())
                        .arg(backend.focusMinutesToday())
                        .arg(backend.dailyStudyGoalMinutes()));
        return 0;
    }

    if (cmd == "attendance") {
        const QVariantList courses = backend.courses();
        if (json) {
            return printJsonResult({
                {"ok", true},
                {"overallAttendance", backend.overallAttendance()},
                {"courses", QJsonArray::fromVariantList(courses)}
            }, 0);
        }
        writeStdout(QStringLiteral("Overall attendance: %1%").arg(backend.overallAttendance(), 0, 'f', 1));
        for (const auto &v : courses) {
            const QVariantMap m = v.toMap();
            writeStdout(QStringLiteral("  %1  %2/%3 (%4%)")
                            .arg(m.value("code").toString())
                            .arg(m.value("attended").toInt())
                            .arg(m.value("totalClasses").toInt())
                            .arg(m.value("attendancePercent").toDouble(), 0, 'f', 1));
        }
        return 0;
    }

    if (cmd == "study-stats") {
        if (json) {
            return printJsonResult({
                {"ok", true},
                {"focusMinutesToday", backend.focusMinutesToday()},
                {"dailyStudyGoalMinutes", backend.dailyStudyGoalMinutes()},
                {"dailyGoalProgress", backend.dailyGoalProgress()},
                {"studyStreakDays", backend.studyStreakDays()},
                {"overallSyllabusPercent", backend.overallSyllabusPercent()},
                {"dueFlashcardCount", backend.dueFlashcardCount()},
                {"masteredFlashcardCount", backend.masteredFlashcardCount()},
                {"weeklyStudyStats", QJsonArray::fromVariantList(backend.weeklyStudyStats())},
                {"courseStudyStats", QJsonArray::fromVariantList(backend.courseStudyStats())}
            }, 0);
        }
        writeStdout(QStringLiteral("Today: %1 / %2 min (%3 day streak)")
                        .arg(backend.focusMinutesToday())
                        .arg(backend.dailyStudyGoalMinutes())
                        .arg(backend.studyStreakDays()));
        writeStdout(QStringLiteral("Syllabus: %1% · Flashcards due: %2 · Mastered: %3")
                        .arg(backend.overallSyllabusPercent(), 0, 'f', 1)
                        .arg(backend.dueFlashcardCount())
                        .arg(backend.masteredFlashcardCount()));
        return 0;
    }

    if (cmd == "alarms") {
        if (json) {
            return printJsonResult({
                {"ok", true},
                {"alarms", QJsonArray::fromVariantList(backend.alarms())}
            }, 0);
        }
        for (const auto &v : backend.alarms()) {
            const QVariantMap m = v.toMap();
            writeStdout(QStringLiteral("  [%1] %2  %3 (%4)")
                            .arg(m.value("enabled").toBool() ? "ON" : "OFF",
                                 m.value("timeHHMM").toString(),
                                 m.value("title").toString(),
                                 m.value("repeat").toString()));
        }
        return 0;
    }

    if (cmd == "sync-sicsr") {
        const QString batchArg = argValue(args, "--batch");
        if (!batchArg.isEmpty())
            backend.setSicsrBatches(batchArg.split(',', Qt::SkipEmptyParts));
        if (backend.sicsrBatches().isEmpty()) {
            writeStderr("No SICSR batch configured. Pass --batch <CODE> or select one in Portals.");
            return 1;
        }
        QEventLoop loop;
        QObject::connect(&backend, &Backend::busyChanged, &loop, [&]() {
            if (!backend.busy())
                loop.quit();
        });
        QTimer::singleShot(20000, &loop, &QEventLoop::quit);
        backend.syncSicsrTimetable();
        if (backend.busy())
            loop.exec();
        if (!backend.errorMessage().isEmpty()) {
            writeStderr(backend.errorMessage());
            if (json)
                return printJsonResult({{"ok", false}, {"error", backend.errorMessage()}}, 1);
            return 1;
        }
        if (json)
            return printJsonResult({{"ok", true}, {"status", backend.statusMessage()}}, 0);
        writeStdout(backend.statusMessage());
        return 0;
    }

    if (cmd == "check") {
        QStringList warnings;
        QString error;
        const bool ok = backend.validateDataFile(&warnings, &error);
        const int exitCode = (!ok || !warnings.isEmpty()) ? 1 : 0;
        if (!ok)
            writeStderr(error);
        if (json) {
            return printJsonResult({
                {"ok", ok && warnings.isEmpty()},
                {"dataFile", backend.dataFilePath()},
                {"warnings", QJsonArray::fromStringList(warnings)},
                {"error", error}
            }, exitCode);
        }
        if (ok && warnings.isEmpty())
            writeStdout("OK");
        for (const QString &w : warnings)
            writeStderr("Warning: " + w);
        return exitCode;
    }

    if (cmd == "add-task") {
        const QString title = argValue(args, "--title");
        if (title.isEmpty()) {
            writeStderr("Missing --title");
            return 1;
        }
        const QString courseArg = argValue(args, "--course");
        QString courseId;
        for (const auto &v : backend.courses()) {
            const QVariantMap m = v.toMap();
            if (m.value("id").toString() == courseArg
                || m.value("code").toString().compare(courseArg, Qt::CaseInsensitive) == 0) {
                courseId = m.value("id").toString();
                break;
            }
        }
        const QString due = argValue(args, "--due");
        const QString kind = argValue(args, "--kind");
        const QString id = backend.addTask(courseId, title, kind, due);
        if (id.isEmpty()) {
            writeStderr(backend.errorMessage());
            return 1;
        }
        if (json)
            return printJsonResult({{"ok", true}, {"id", id}, {"title", title}}, 0);
        writeStdout("Added task " + id);
        return 0;
    }

    if (cmd == "import-ics") {
        if (args.size() < 3) {
            writeStderr("Usage: sapphire import-ics <file.ics> [--json]");
            return 1;
        }
        const QString file = args.at(2);
        if (!backend.importIcsFromFile(file)) {
            writeStderr(backend.errorMessage());
            return 1;
        }
        if (json)
            return printJsonResult({{"ok", true}, {"status", backend.statusMessage()}}, 0);
        writeStdout(backend.statusMessage());
        return 0;
    }

    if (cmd == "export") {
        if (args.size() < 3) {
            writeStderr("Usage: sapphire export <out.json> [--json]");
            return 1;
        }
        const QString out = args.at(2);
        if (!backend.exportDataToFile(out)) {
            writeStderr(backend.errorMessage());
            return 1;
        }
        if (json)
            return printJsonResult({{"ok", true}, {"path", out}}, 0);
        writeStdout("Exported to " + out);
        return 0;
    }

    if (cmd == "notify") {
        const QString minStr = argValue(args, "--minutes");
        const int mins = minStr.isEmpty() ? -1 : minStr.toInt();
        const int sent = backend.checkAndNotify(mins);
        if (!backend.errorMessage().isEmpty()) {
            writeStderr(backend.errorMessage());
            if (json)
                return printJsonResult({{"ok", false}, {"sent", sent}, {"error", backend.errorMessage()}}, 1);
            return 1;
        }
        if (json)
            return printJsonResult({{"ok", true}, {"sent", sent}}, 0);
        writeStdout(QStringLiteral("Sent %1 notifications.").arg(sent));
        return 0;
    }

    writeStderr("Unknown command: " + cmd);
    return 1;
}
