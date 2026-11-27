#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTemporaryDir>
#include <QtTest>
#include <QtWebEngineQuick>

#include "backend.h"
#include "filepicker.h"
#include "sicsrclient.h"
#include "theme.h"
#include "translator.h"

namespace {
class FakeFilePicker : public FilePicker {
public:
    QString nextOpenPath;
    QString nextFolderPath;
    QString nextSavePath;

    void openFile(const QString &, const QString &, const QString &, Callback callback) override {
        callback(nextOpenPath, {});
    }
    void openFolder(const QString &, Callback callback) override {
        callback(nextFolderPath, {});
    }
    void saveFile(const QString &, const QString &, const QString &, const QString &, Callback callback) override {
        callback(nextSavePath, {});
    }
};
}  // namespace

class SapphireTests : public QObject {
    Q_OBJECT

private slots:
    void attendanceMathAndMargins()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        const QString id = backend.addCourse("CS 301", "Algorithms", "Dr. Lin", "lin@uni.edu",
                                             "B-204", "#60A5FA", 4.0, 75, "", 90.0);
        QVERIFY(!id.isEmpty());
        QVERIFY(backend.setAttendance(id, 7, 8)); // 87.5%, safe to skip 1
        QCOMPARE(backend.courses().size(), 1);
        auto c = backend.courses().first().toMap();
        QCOMPARE(c.value("safeToSkip").toInt(), 1);
        QCOMPARE(c.value("mustAttend").toInt(), 0);
        QCOMPARE(c.value("status").toString(), QString("safe"));

        QVERIFY(backend.setAttendance(id, 2, 4)); // 50%, need 4 consecutive to reach 6/8 = 75%
        c = backend.courses().first().toMap();
        QCOMPARE(c.value("safeToSkip").toInt(), 0);
        QCOMPARE(c.value("mustAttend").toInt(), 4);
        QCOMPARE(c.value("status").toString(), QString("danger"));
        QCOMPARE(backend.weightedAverage(), 90.0);
    }

    void todaySlotMarkingSwitchesCleanlyAndUndoes()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 27), QTime(8, 30)));

        const QString cid = backend.addCourse("MATH 214", "Linear Algebra", "", "", "Sci 112", "#34D399", 3.0, 75, "");
        const QString sid = backend.addSlot(cid, 5, "09:00", "10:15", "", "Lecture");
        QVERIFY(!sid.isEmpty());
        QCOMPARE(backend.todaySlots().size(), 1);
        QCOMPARE(backend.nextSlotId(), sid);

        backend.primaryAction();
        auto c = backend.courses().first().toMap();
        QCOMPARE(c.value("attended").toInt(), 1);
        QCOMPARE(c.value("totalClasses").toInt(), 1);

        QVERIFY(backend.markSlotToday(sid, "absent"));
        c = backend.courses().first().toMap();
        QCOMPARE(c.value("attended").toInt(), 0);
        QCOMPARE(c.value("totalClasses").toInt(), 1);

        QVERIFY(backend.markSlotToday(sid, "cancelled"));
        c = backend.courses().first().toMap();
        QCOMPARE(c.value("attended").toInt(), 0);
        QCOMPARE(c.value("totalClasses").toInt(), 0);

        QVERIFY(backend.canUndo());
        QVERIFY(backend.undo());
        c = backend.courses().first().toMap();
        QCOMPARE(c.value("totalClasses").toInt(), 1);
        QVERIFY(backend.redo());
        c = backend.courses().first().toMap();
        QCOMPARE(c.value("totalClasses").toInt(), 0);
    }

    void moodleIcsParserImportsAndDeduplicates()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        const QString cid = backend.addCourse("CS 301", "Algorithms", "", "", "", "#60A5FA", 4.0, 75, "");

        const QString ics =
            "BEGIN:VCALENDAR\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:moodle-assign-42\r\n"
            "SUMMARY:CS 301 Graph Lab 4 is due\r\n"
            "DESCRIPTION:Submit via Moodle \r\n"
            " as a tar.gz\r\n"
            "DTSTART:20261130T235900\r\n"
            "URL:https://moodle.example.edu/mod/assign/42\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "UID:weekly-cs301\r\n"
            "SUMMARY:CS 301 Lecture\r\n"
            "LOCATION:Hall B-204\r\n"
            "DTSTART:20261123T093000\r\n"
            "DTEND:20261123T104500\r\n"
            "RRULE:FREQ=WEEKLY\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n";

        QCOMPARE(backend.importIcsContent(ics), 2);
        QCOMPARE(backend.tasks().size(), 1);
        QCOMPARE(backend.tasks().first().toMap().value("courseId").toString(), cid);
        QCOMPARE(backend.tasks().first().toMap().value("notes").toString(), QString("Submit via Moodle as a tar.gz"));
        QCOMPARE(backend.timetableSlots().size(), 1);
        QCOMPARE(backend.timetableSlots().first().toMap().value("dayOfWeek").toInt(), 1);

        QCOMPARE(backend.importIcsContent(ics), 0);
    }

    void sicsrBatchAndCsvSyncParsesCoursesAndSlots()
    {
        const QString html = R"(
            <select id="typematch" name="typematch[]" multiple size="5">
                <option value="G">BCA (V) - Div. A</option>
                <option value="K">BCA (V) - Major Courses</option>
                <option value="q">type.q</option>
            </select>
        )";
        const auto opts = SicsrClient::parseBatchOptionsFromHtml(html);
        QCOMPARE(opts.size(), 2);
        QCOMPARE(opts.at(0).code, QString("G"));
        QCOMPARE(opts.at(0).label, QString("BCA (V) - Div. A"));

        const QString csv =
            "\"Brief description\",\"Area\",\"Room\",\"Start time\",\"End time\",\"Duration\",\"Full Description\",\"Type\",\"Created by\",\"Confirmation status\",\"Last updated\"\n"
            "\"BCA Sem V Div A - Lean Startup - Ms. Sayali Bedre\",\"SICSR\",\"203\",\"11:30:00 - Tuesday 13 October 2026\",\"12:30:00 - Tuesday 13 October 2026\",\"1 hours\",\"BCA Sem V Div A - Lean Startup - Ms. Sayali Bedre\",\"BCA (V) - Div. A\",\"coordinator\",\"Confirmed\",\"17:26:36 - Friday 09 October 2026\"\n"
            "\"BCA Sem V - Data Structures Practical Exam\",\"SICSR\",\"Lab 305\",\"09:30:00 - Wednesday 02 December 2026\",\"11:30:00 - Wednesday 02 December 2026\",\"2 hours\",\"Practical Exam\",\"EXAM\",\"coordinator\",\"Confirmed\",\"17:26:36 - Friday 09 October 2026\"\n";

        QTemporaryDir dir;
        Backend backend(dir.path());
        const int count = backend.importSicsrCsv(csv);
        QCOMPARE(count, 3); // 1 course + 1 slot + 1 EXAM task
        QCOMPARE(backend.courses().size(), 1);
        auto c = backend.courses().first().toMap();
        QCOMPARE(c.value("name").toString(), QString("Lean Startup"));
        QCOMPARE(c.value("instructor").toString(), QString("Ms. Sayali Bedre"));
        QCOMPARE(c.value("minAttendance").toInt(), 75);
        QCOMPARE(backend.timetableSlots().size(), 1);
        QCOMPARE(backend.timetableSlots().first().toMap().value("dayOfWeek").toInt(), 2);
        QCOMPARE(backend.tasks().size(), 1);
        QCOMPARE(backend.tasks().first().toMap().value("kind").toString(), QString("Exam"));
    }

    void gmailDomExtractionAndTaskConversionWork()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.addCourse("CS 301", "Algorithms", "", "", "", "#60A5FA", 4.0, 75, "");

        const QString mailJson =
            "{\"emails\":["
            "{\"sender\":\"Exam Cell\",\"subject\":\"CS 301 Endsem Hall Ticket Released\","
            "\"snippet\":\"Download hall ticket before Monday.\",\"dateLabel\":\"10:15\","
            "\"unread\":true,\"threadUrl\":\"https://mail.google.com/mail/u/0/#inbox/abc123\"},"
            "{\"sender\":\"Dr. Lin\",\"subject\":\"Lecture slides updated\","
            "\"snippet\":\"Uploaded Graph chapter slides.\",\"dateLabel\":\"Yesterday\","
            "\"unread\":false,\"threadUrl\":\"https://mail.google.com/mail/u/0/#inbox/def456\"}"
            "]}";

        QCOMPARE(backend.importGmailScrapedJson(mailJson), 2);
        QCOMPARE(backend.unreadMailCount(), 1);
        QCOMPARE(backend.mailItems().size(), 2);
        QVERIFY(!backend.mailDigest().isEmpty());

        auto firstMail = backend.mailItems().first().toMap();
        QCOMPARE(firstMail.value("category").toString(), QString("EXAM"));
        const QString tid = backend.convertMailToTask(firstMail.value("id").toString());
        QVERIFY(!tid.isEmpty());
        QCOMPARE(backend.tasks().size(), 1);
        QCOMPARE(backend.tasks().first().toMap().value("kind").toString(), QString("Exam"));
    }

    void syllabusFlashcardsAndStudyAnalyticsWork()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 27), QTime(14, 0)));
        const QString cid = backend.addCourse("CS 301", "Algorithms", "", "", "", "#60A5FA", 4.0, 75, "");

        QCOMPARE(backend.bulkAddSyllabusUnits(cid, "Unit 1: Trees\nUnit 2: Graphs"), 2);
        const QString uid1 = backend.syllabusUnits().first().toMap().value("id").toString();
        QVERIFY(backend.cycleSyllabusStatus(uid1)); // todo -> doing
        QVERIFY(backend.cycleSyllabusStatus(uid1)); // doing -> done
        QCOMPARE(backend.overallSyllabusPercent(), 50.0);

        const QString nid = backend.saveNote("", cid, "Graph Notes",
            "Q: What is BFS?\nA: Breadth-first search using a queue.\n\nDFS :: Uses recursion or a stack.");
        QVERIFY(!nid.isEmpty());
        QCOMPARE(backend.flashcards().size(), 2);
        QCOMPARE(backend.dueFlashcardCount(), 2);

        const QString fid = backend.flashcards().first().toMap().value("id").toString();
        QVERIFY(backend.reviewFlashcard(fid, 3)); // Easy -> mastered
        QCOMPARE(backend.masteredFlashcardCount(), 1);
        QCOMPARE(backend.dueFlashcardCount(), 1);

        backend.setDailyStudyGoalMinutes(100);
        backend.logStudySession(cid, 50);
        QCOMPARE(backend.focusMinutesToday(), 50);
        QCOMPARE(backend.dailyGoalProgress(), 0.5);
        QCOMPARE(backend.studyStreakDays(), 1);
    }

    void fakePickerFolderScanAndAlarmsFire()
    {
        QTemporaryDir dir;
        FakeFilePicker picker;
        const QString ppDir = dir.filePath("PastPapers");
        QDir().mkpath(ppDir);
        write(ppDir + "/endsem_2025.pdf", "%PDF-1.4\n");
        write(ppDir + "/midterm_2024.pdf", "%PDF-1.4\n");

        const QString logFile = dir.filePath("notify.log");
        const QString fakeNotify = dir.filePath("notify-send");
        write(fakeNotify, "#!/bin/sh\necho \"$@\" >> '" + logFile.toUtf8() + "'\n");
        QVERIFY(QFile::setPermissions(fakeNotify, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));

        const QString playLog = dir.filePath("play.log");
        const QString fakePlay = dir.filePath("pw-play");
        write(fakePlay, "#!/bin/sh\necho \"$@\" >> '" + playLog.toUtf8() + "'\n");
        QVERIFY(QFile::setPermissions(fakePlay, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner));

        Backend backend(dir.path(), &picker, fakeNotify, nullptr, fakePlay);
        backend.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 27), QTime(7, 30)));
        const QString cid = backend.addCourse("PHYS 202", "Electromagnetism", "", "", "", "#F472B6", 4.0, 75, "");

        picker.nextFolderPath = ppDir;
        backend.pickAndAddFolder(cid, "Past Papers");
        QCOMPARE(backend.documents().size(), 3); // 1 folder + 2 PDFs

        QSignalSpy takeoverSpy(&backend, &Backend::alarmTakeoverRequested);
        const QString aid = backend.addAlarm("Morning Recall", "07:30", "daily", cid);
        QVERIFY(!aid.isEmpty());
        QCOMPARE(backend.checkAndNotify(), 1);
        QVERIFY(backend.hasActiveAlarm());
        QCOMPARE(takeoverSpy.count(), 1);
        QCOMPARE(takeoverSpy.at(0).at(0).toBool(), true);
        backend.snoozeActiveAlarm(5);
        QVERIFY(!backend.hasActiveAlarm());
        QCOMPARE(takeoverSpy.count(), 2);
        QCOMPARE(takeoverSpy.at(1).at(0).toBool(), false);
    }

    void themeAndTranslatorAndQmlLoadOffscreen()
    {
        QTemporaryDir dir;
        Theme fallback(dir.path());
        QCOMPARE(fallback.accent(), QString("#FFD60A"));

        Translator translator(dir.path() + "/language", ":/i18n");
        QCOMPARE(translator.language(), QString("en"));

        QQuickStyle::setStyle("Material");
        Backend backend(dir.path());
        backend.loadSampleSemester();

        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &fallback);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(win != nullptr);

        // Verify expanded settings, alarm sound profiles, and student/college profile round-trip
        backend.setUiDensity("spacious");
        backend.setUse24HourClock(false);
        backend.setDefaultMinAttendance(80);
        backend.setQuietHoursEnabled(true);
        backend.setAlarmSoundProfile("klaxon");
        backend.setAlarmVolumePercent(65);
        backend.previewAlarmSound("pulse");
        QCOMPARE(backend.alarmSoundProfile(), QString("pulse"));
        QVERIFY(QFile::exists(dir.filePath("alarm-pulse.wav")));
        backend.updateStudentProfile({
            {"name", "Test Student"},
            {"rollNo", "2401001"},
            {"collegeName", "SICSR Pune"},
            {"program", "BCA (Hons.)"}
        });
        QCOMPARE(backend.formatClockTime("14:30"), QString("2:30 PM"));
        QCOMPARE(backend.monochromeMode(), true);
        backend.setWindowPreset("compact");
        backend.setCompactSidebar(true);
        backend.setShowShortcutHints(false);
        backend.setAttendanceWarnMargin(8);
        backend.setFocusBreakMinutes(10);
        backend.setBluPersonality("socratic");
        backend.setAiTemperature(0.6);
        backend.setBluMaxPdfPages(10);
        backend.setDefaultSnoozeMinutes(15);

        Backend reloaded(dir.path());
        QCOMPARE(reloaded.uiDensity(), QString("spacious"));
        QCOMPARE(reloaded.use24HourClock(), false);
        QCOMPARE(reloaded.defaultMinAttendance(), 80);
        QCOMPARE(reloaded.quietHoursEnabled(), true);
        QCOMPARE(reloaded.alarmSoundProfile(), QString("pulse"));
        QCOMPARE(reloaded.alarmVolumePercent(), 65);
        QCOMPARE(reloaded.windowPreset(), QString("compact"));
        QCOMPARE(reloaded.compactSidebar(), true);
        QCOMPARE(reloaded.showShortcutHints(), false);
        QCOMPARE(reloaded.attendanceWarnMargin(), 8);
        QCOMPARE(reloaded.focusBreakMinutes(), 10);
        QCOMPARE(reloaded.bluPersonality(), QString("socratic"));
        QCOMPARE(reloaded.bluMaxPdfPages(), 10);
        QCOMPARE(reloaded.defaultSnoozeMinutes(), 15);
        QCOMPARE(reloaded.studentProfile().value("collegeName").toString(), QString("SICSR Pune"));
    }

    void bluCourseworkOptimizerAndMoodleAttendanceSourceOfTruth()
    {
        QTemporaryDir dir;
        Backend backend(dir.path());
        const QString csId = backend.addCourse("CS 301", "Algorithms", "Dr. Rao", "", "304", "#38BDF8", 4.0, 75);
        backend.setAttendance(csId, 2, 10); // local stale check-in

        // Moodle attendance must overwrite local numbers as source of truth and auto-create unmatched courses
        const QString json = QString::fromUtf8(
            "{\"needsLogin\":false,\"rows\":["
            "{\"courseName\":\"CS 301 Algorithms\",\"attended\":18,\"total\":22,\"percent\":81.82},"
            "{\"courseName\":\"SE 402 Software Testing\",\"attended\":12,\"total\":20,\"percent\":60.0}"
            "]}");
        const int synced = backend.importMoodleAttendanceJson(json);
        QCOMPARE(synced, 2);
        QCOMPARE(backend.courses().size(), 2);

        const QVariantMap csMap = backend.courses().at(0).toMap();
        QCOMPARE(csMap.value("attended").toInt(), 18);
        QCOMPARE(csMap.value("totalClasses").toInt(), 22);
        QVERIFY(csMap.value("lmsAttendancePercent").toDouble() > 81.0);

        // Model sanitization should prevent spaces like "4 Hydrogen" from breaking Gemini calls
        backend.setAiModel("4 Hydrogen");
        QCOMPARE(backend.aiModel(), QString("gemini-2.5-flash"));

        // Offline Blu coursework brief & conflict-free optimizer
        backend.summarizeCourseworkWithBlu();
        QVERIFY(backend.bluSummary().contains("SE 402"));
        backend.optimizeScheduleWithBlu();
        QVERIFY(!backend.bluSchedulePlan().isEmpty());
        QVERIFY(backend.applyBluScheduleBlock(0));
        QVERIFY(!backend.alarms().isEmpty());
    }

    void bluAttachmentsCavemanAndSkillsLoaded()
    {
        QFile cavemanFile(QStringLiteral(":/skills/caveman.md"));
        QVERIFY(cavemanFile.open(QIODevice::ReadOnly));
        const QByteArray cavemanBytes = cavemanFile.readAll();
        QVERIFY(cavemanBytes.contains("Caveman"));

        QFile devtoolsFile(QStringLiteral(":/skills/devtools.md"));
        QVERIFY(devtoolsFile.open(QIODevice::ReadOnly));
        const QByteArray devtoolsBytes = devtoolsFile.readAll();
        QVERIFY(devtoolsBytes.contains("DevTools"));
        QVERIFY(devtoolsBytes.contains("Context7"));

        QTemporaryDir dir;
        Backend backend(dir.path());
        backend.setBluCavemanMode(true);
        backend.setBluContext7Enabled(false);

        const QString imgPath = dir.filePath("shot.png");
        write(imgPath, QByteArray::fromBase64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="));
        const QString logPath = dir.filePath("console.log");
        write(logPath, QByteArray("TypeError: Cannot read properties of undefined (reading 'map')\n"));

        QVERIFY(backend.addBluAttachment(QUrl::fromLocalFile(imgPath).toString()));
        QVERIFY(backend.addBluAttachment(logPath));
        QCOMPARE(backend.bluAttachments().size(), 2);
        QVERIFY(backend.bluAttachments().at(0).toMap().value("isImage").toBool());
        QVERIFY(!backend.bluAttachments().at(1).toMap().value("isImage").toBool());

        // Sending offline message should record attachment metadata on user message and clear staging list
        backend.askBlu("Check screenshot and error log");
        QCOMPARE(backend.bluAttachments().size(), 0);
        QVERIFY(backend.bluMessages().size() >= 2);
        const QVariantList sentAttachments = backend.bluMessages().at(0).toMap().value("attachments").toList();
        QCOMPARE(sentAttachments.size(), 2);

        QVERIFY(!backend.removeBluAttachment(99));

        Backend reloaded(dir.path());
        QCOMPARE(reloaded.bluCavemanMode(), true);
        QCOMPARE(reloaded.bluContext7Enabled(), false);
    }

private:
    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        QCOMPARE(file.write(contents), contents.size());
    }
};

int main(int argc, char **argv)
{
    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    SapphireTests tc;
    return QTest::qExec(&tc, argc, argv);
}

#include "sapphire_tests.moc"
