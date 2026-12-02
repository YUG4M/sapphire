#pragma once

#include <QtTest>
#include <QtCore>
#include <QtQml>
#include <QtQuick>

#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>

#include "backend.h"
#include "attendanceparser.h"
#include <QTcpServer>
#include <QTcpSocket>
#include "filepicker.h"
#include "sicsrclient.h"
#include "theme.h"
#include "translator.h"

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

class MemoryCredentialStore : public CredentialStore {
public:
    QHash<QString, QString> values;
    QString read(const QString &key) override { return values.value(key); }
    bool write(const QString &key, const QString &secret, QString *) override { values[key] = secret; return true; }
    bool remove(const QString &key, QString *) override { values.remove(key); return true; }
};

class SapphireTests : public QObject {
    Q_OBJECT

    MemoryCredentialStore credentials;
private slots:
    void init() { credentials.values.clear(); }
    void attendanceMathAndMargins()
    {
        QTemporaryDir dir;
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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
        const QString html = QStringLiteral("\n            <select id=\"typematch\" name=\"typematch[]\" multiple size=\"5\">\n                <option value=\"G\">BCA (V) - Div. A</option>\n                <option value=\"K\">BCA (V) - Major Courses</option>\n                <option value=\"q\">type.q</option>\n            </select>\n        ");
        const auto opts = SicsrClient::parseBatchOptionsFromHtml(html);
        QCOMPARE(opts.size(), 2);
        QCOMPARE(opts.at(0).code, QString("G"));
        QCOMPARE(opts.at(0).label, QString("BCA (V) - Div. A"));

        const QString csv =
            "\"Brief description\",\"Area\",\"Room\",\"Start time\",\"End time\",\"Duration\",\"Full Description\",\"Type\",\"Created by\",\"Confirmation status\",\"Last updated\"\n"
            "\"BCA Sem V Div A - Lean Startup - Ms. Sayali Bedre\",\"SICSR\",\"203\",\"11:30:00 - Tuesday 13 October 2026\",\"12:30:00 - Tuesday 13 October 2026\",\"1 hours\",\"BCA Sem V Div A - Lean Startup - Ms. Sayali Bedre\",\"BCA (V) - Div. A\",\"coordinator\",\"Confirmed\",\"17:26:36 - Friday 09 October 2026\"\n"
            "\"BCA Sem V - Data Structures Practical Exam\",\"SICSR\",\"Lab 305\",\"09:30:00 - Wednesday 02 December 2026\",\"11:30:00 - Wednesday 02 December 2026\",\"2 hours\",\"Practical Exam\",\"EXAM\",\"coordinator\",\"Confirmed\",\"17:26:36 - Friday 09 October 2026\"\n";

        QTemporaryDir dir;
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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

        Backend backend(dir.path(), &picker, fakeNotify, nullptr, fakePlay, &credentials);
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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

        Backend reloaded(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        const QString csId = backend.addCourse("CS 301", "Algorithms", "Dr. Rao", "", "304", "#38BDF8", 4.0, 75);
        backend.setAttendance(csId, 2, 10); // local stale check-in

        // Moodle attendance must overwrite local numbers as source of truth and auto-create unmatched courses
        const QString json = QString::fromUtf8(
            "{\"needsLogin\":false,\"rows\":["
            "{\"courseName\":\"CS 301 Algorithms\",\"attended\":18,\"total\":22,\"percent\":81.82},"
            "{\"courseName\":\"SE 402 Software Testing\",\"attended\":12,\"total\":20,\"percent\":60.0}"
            "]}");
        backend.setMoodleUrl("https://moodle.test");
        QString typedJson = json;
        typedJson.replace("\"attended\"", "\"measure\":\"sessions\",\"attended\"");
        const int synced = backend.importMoodleAttendanceJson(typedJson);
        QCOMPARE(synced, 2);
        QCOMPARE(backend.courses().size(), 1); // Preview must not create courses.
        backend.setAttendancePreviewTarget(1, "__new__");
        QVERIFY(backend.applyAttendancePreview());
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
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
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

        Backend reloaded(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QCOMPARE(reloaded.bluCavemanMode(), true);
        QCOMPARE(reloaded.bluContext7Enabled(), false);
    }

    void courseSelectionAndSemesterSorting()
    {
        QCOMPARE(SicsrClient::extractSemesterTag("BCA Sem V Div A - Lean Startup"), QString("Sem V"));
        QCOMPARE(SicsrClient::extractSemesterTag("Extra Lecture : BCA Semester 3 : DSA"), QString("Sem III"));
        QVERIFY(SicsrClient::semesterSortRank("Sem III") < SicsrClient::semesterSortRank("Sem V"));
        QVERIFY(SicsrClient::semesterSortRank("Sem V") < SicsrClient::semesterSortRank(""));

        QTemporaryDir dir;
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        const QString c1 = backend.addCourse("ML", "Machine Learning", "", "", "207", "", 3.0, 75, "", -1.0, "Sem V");
        const QString c2 = backend.addCourse("DSA", "Data Structures", "", "", "303", "", 4.0, 75, "", -1.0, "Sem III");
        QCOMPARE(backend.courses().size(), 2);
        QCOMPARE(backend.courses().at(0).toMap().value("semester").toString(), QString("Sem V"));
        QCOMPARE(backend.courses().at(0).toMap().value("selected").toBool(), true);

        QVERIFY(backend.toggleCourseSelected(c1));
        QCOMPARE(backend.courses().at(0).toMap().value("selected").toBool(), false);
        QVERIFY(backend.setCourseSemester(c2, "Sem IV"));

        Backend reloaded(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QCOMPARE(reloaded.courses().at(0).toMap().value("selected").toBool(), false);
        QCOMPARE(reloaded.courses().at(1).toMap().value("semester").toString(), QString("Sem IV"));
        QCOMPARE(reloaded.courses().at(1).toMap().value("semesterRank").toInt(), 4);
    }

    void councilUpgradesSm2GradesSimulatorFocusAndBackup()
    {
        QTemporaryDir dir;
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        backend.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 23), QTime(10, 0)));

        const QString cid = backend.addCourse("CS 401", "Compilers", "", "", "301", "", 4.0, 75, "", -1.0, "Sem V");
        QVERIFY(!cid.isEmpty());
        QVERIFY(backend.setAttendance(cid, 15, 20)); // 75%

        // Non-destructive Attendance Simulator does not mutate real course counts
        const QVariantMap simMiss = backend.simulateAttendance(cid, 0, 2);
        QCOMPARE(simMiss.value("attended").toInt(), 15);
        QCOMPARE(simMiss.value("totalClasses").toInt(), 22);
        QCOMPARE(simMiss.value("meetsTarget").toBool(), false);
        QCOMPARE(backend.courses().at(0).toMap().value("totalClasses").toInt(), 20);

        // Weighted Assessments & Target Grade Calculator
        const QString a1 = backend.addAssessment(cid, "Midterm", 32.0, 40.0, 40.0);
        QVERIFY(!a1.isEmpty());
        QCOMPARE(backend.assessments().size(), 1);
        QCOMPARE(backend.courses().at(0).toMap().value("effectiveGradePercent").toDouble(), 80.0);
        const QVariantMap calc = backend.requiredScoreForTarget(cid, 86.0);
        QCOMPARE(calc.value("coveredWeightPercent").toDouble(), 40.0);
        QCOMPARE(calc.value("remainingWeightPercent").toDouble(), 60.0);
        QCOMPARE(qRound(calc.value("neededPercent").toDouble()), 90);
        QVERIFY(calc.value("achievable").toBool());
        QVERIFY(backend.deleteAssessment(a1));
        QCOMPARE(backend.assessments().size(), 0);

        // SM-2 Flashcard Scheduling
        const QString noteId = backend.saveNote({}, cid, "Parser Notes", "LL(1) :: Left-to-right leftmost derivation");
        QVERIFY(!noteId.isEmpty());
        QCOMPARE(backend.flashcards().size(), 1);
        QCOMPARE(backend.countDraftFlashcards("Q: A?\nA: B\n\nC :: D"), 2);
        const QString cardId = backend.flashcards().at(0).toMap().value("id").toString();
        QVERIFY(backend.reviewFlashcard(cardId, 3)); // Easy -> 4d interval
        QCOMPARE(backend.flashcards().at(0).toMap().value("intervalDays").toInt(), 4);
        QVERIFY(backend.reviewFlashcard(cardId, 0)); // Again -> reset to 0d & increment lapse
        QCOMPARE(backend.flashcards().at(0).toMap().value("intervalDays").toInt(), 0);
        QCOMPARE(backend.flashcards().at(0).toMap().value("lapses").toInt(), 1);

        // Dated Study Slot & slotsForWeek filtering
        const QString sFixed = backend.addSlot(cid, 2, "15:00", "16:00", "Study", "Study", "2026-12-01");
        const QString sWeekly = backend.addSlot(cid, 1, "09:00", "10:00", "301", "Lecture");
        QVERIFY(!sFixed.isEmpty() && !sWeekly.isEmpty());
        QCOMPARE(backend.slotsForWeek("2026-11-23").size(), 1);
        QCOMPARE(backend.slotsForWeek("2026-11-30").size(), 2);

        // Pomodoro work/break phase controls
        backend.startFocusForCourse(cid, 25);
        QCOMPARE(backend.focusPhase(), QString("work"));
        QVERIFY(backend.focusRunning());
        backend.startBreakPhase();
        QCOMPARE(backend.focusPhase(), QString("break"));
        backend.skipBreakPhase();
        QCOMPARE(backend.focusPhase(), QString("work"));
        QVERIFY(!backend.focusRunning());

        // Redacted Backup Export + Import Preserves Live API Key
        backend.setAiApiKey("super-secret-key-123");
        const QString exportPath = dir.filePath("backup.json");
        QVERIFY(backend.exportDataToFile(exportPath));
        QFile expFile(exportPath);
        QVERIFY(expFile.open(QIODevice::ReadOnly));
        const QByteArray expBytes = expFile.readAll();
        QVERIFY(!expBytes.contains("super-secret-key-123"));

        backend.clearAllData();
        QCOMPARE(backend.courses().size(), 0);
        QVERIFY(backend.importDataFromFile(exportPath));
        QCOMPARE(backend.courses().size(), 1);
        QCOMPARE(backend.aiApiKey(), QString("super-secret-key-123"));
    }

    void bluStudyGuideExternalFileAndAutoSyllabus()
    {
        QTemporaryDir dir;
        const QString exportDir = dir.filePath("guides");
        Backend backend(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        backend.setBluStudyExportDir(exportDir);
        const QString cid = backend.addCourse("CS 301", "Data Structures and Algorithms", "", "", "303", "", 4.0, 75, "", -1.0, "Sem V");
        QVERIFY(!cid.isEmpty());

        // 1. Auto-syllabus detection & deterministic extraction
        QVERIFY(Backend::looksLikeSyllabusText("CS 301 Course Outline", "Topics for semester"));
        QVERIFY(!Backend::looksLikeSyllabusText("Lunch break", "Meet at 1pm in cafeteria"));
        const auto parsed = Backend::parseSyllabusUnitsDeterministic(
            "Unit 1: Asymptotic Analysis\n- Big-O, Theta, Omega\n- Recurrences\n"
            "Module II - Trees and Graphs\n• AVL Trees\n• Dijkstra Shortest Path\n");
        QCOMPARE(parsed.size(), 2);
        QVERIFY(parsed.at(0).title.contains("Asymptotic Analysis"));
        QVERIFY(parsed.at(0).topics.contains("Big-O"));
        QCOMPARE(parsed.at(1).unitNumber, 2);

        // 2. Gmail openThread + Inbox auto-syllabus extraction & dedup
        QSignalSpy sylSpy(&backend, &Backend::syllabusImported);
        const QString gmailJson = QStringLiteral("{\n            \"emails\": [\n                { \"sender\": \"Prof Lin\", \"subject\": \"CS 301 Syllabus Updated\", \"snippet\": \"See outline\", \"unread\": true, \"threadUrl\": \"https://mail.google.com/mail/u/0/#inbox/t1\" }\n            ],\n            \"openThread\": {\n                \"sender\": \"Prof Lin\",\n                \"subject\": \"CS 301 Syllabus Updated\",\n                \"body\": \"Unit 1: Graphs\\nBFS, DFS\\nUnit 2: Dynamic Programming\\nKnapsack, LCS\",\n                \"threadUrl\": \"https://mail.google.com/mail/u/0/#inbox/t1\"\n            }\n        }");
        QCOMPARE(backend.importGmailScrapedJson(gmailJson), 1);
        QCOMPARE(sylSpy.count(), 1);
        QCOMPARE(backend.syllabusUnits().size(), 2);
        // Re-importing identical email must not duplicate units
        QCOMPARE(backend.importGmailScrapedJson(gmailJson), 1);
        QCOMPARE(backend.syllabusUnits().size(), 2);

        // 3. Google Classroom / Docs portal syllabus extraction + enrichment
        const QString classroomJson = QStringLiteral("{\n            \"needsLogin\": false,\n            \"source\": \"classroom\",\n            \"url\": \"https://classroom.google.com/c/123\",\n            \"title\": \"DSA Sem V\",\n            \"courseHint\": \"DSA\",\n            \"sections\": [\n                { \"title\": \"Unit 2: Dynamic Programming\", \"items\": [\"Matrix Chain\"] },\n                { \"title\": \"Unit 3: Greedy Algorithms\", \"items\": [\"Huffman Coding\", \"Kruskal MST\"] }\n            ],\n            \"rawText\": \"\"\n        }");
        QCOMPARE(backend.importPortalSyllabusJson(classroomJson, {}, true), 1);
        QCOMPARE(backend.syllabusUnits().size(), 3); // Added Unit 3, deduped Unit 2 (already had topics)

        // 4. Blu subject help via acronym ("DSA") -> auto note + flashcards + external .md file + openStudyNoteRequested signal
        QSignalSpy noteReqSpy(&backend, &Backend::openStudyNoteRequested);
        backend.askBlu("Help me with DSA and save a study guide file to disk", "");
        QCOMPARE(noteReqSpy.count(), 0);
        QCOMPARE(backend.notes().size(), 0);
        QCOMPARE(backend.flashcards().size(), 0);
        QCOMPARE(backend.bluDrafts().size(), 1);
        QVERIFY(!QDir(exportDir).exists());
        QVERIFY(backend.applyBluDraft(backend.bluDrafts().first().toMap().value("id").toString()));
        QCOMPARE(noteReqSpy.count(), 1);
        const QList<QVariant> sigArgs = noteReqSpy.takeFirst();
        const QString noteId = sigArgs.at(0).toString();
        const QString extPath = sigArgs.at(3).toString();
        QVERIFY(!noteId.isEmpty());
        QVERIFY(!extPath.isEmpty());
        QVERIFY(extPath.startsWith(exportDir));
        QVERIFY(QFileInfo::exists(extPath));
        QVERIFY(!backend.notes().isEmpty());
        QVERIFY(backend.flashcards().size() >= 2);
        QVERIFY(backend.bluDrafts().isEmpty());
    }

    void attendancePreviewPreservesLocalDataAndUndo()
    {
        QTemporaryDir dir;
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        b.setMoodleUrl("https://moodle.test/my/");
        const QString id = b.addCourse("CS 301", "Algorithms", "", "", "", "", 3, 75);
        b.setAttendance(id, 7, 10);
        const QString points = R"({"rows":[{"courseName":"CS 301 Algorithms","measure":"points","pointsEarned":14,"pointsPossible":20,"percent":70}]})";
        QVERIFY(b.previewMoodleAttendanceJson(points, b.moodleAttendanceUrl()));
        QCOMPARE(b.courses().first().toMap().value("attendancePercent").toDouble(), 70.0);
        QVERIFY(b.courses().first().toMap().value("attendanceCountsKnown").toBool());
        QVERIFY(b.applyAttendancePreview());
        auto c = b.courses().first().toMap();
        QCOMPARE(c.value("localAttended").toInt(), 7);
        QCOMPARE(c.value("localTotalClasses").toInt(), 10);
        QCOMPARE(c.value("attendancePercent").toDouble(), 70.0);
        QCOMPARE(c.value("safeToSkip").toInt(), -1);
        QVERIFY(!c.value("attendanceCountsKnown").toBool());
        QVERIFY(b.simulateAttendance(id, 2, 0).contains("unavailable"));
        QVERIFY(b.undo());
        QVERIFY(b.courses().first().toMap().value("attendanceCountsKnown").toBool());
        QVERIFY(!b.previewMoodleAttendanceJson(points, "https://evil.test/"));
        QVERIFY(!b.previewMoodleAttendanceJson(points, b.moodleAttendanceUrl().replace("id=10139", "id=123")));
        QVERIFY(b.attendancePreview().isEmpty());
        QVERIFY(!b.previewMoodleAttendanceJson("{\"needsLogin\":true}", "https://moodle.test/login/index.php"));
        QCOMPARE(b.courses().first().toMap().value("localAttended").toInt(), 7);
        const QString percentOnly = R"({"rows":[{"courseName":"Unknown Course","measure":"percentage","percent":81.5}]})";
        QVERIFY(b.previewMoodleAttendanceJson(percentOnly, b.moodleAttendanceUrl()));
        QVERIFY(!b.applyAttendancePreview()); // An unresolved name cannot silently create/overwrite a course.
        b.setAttendancePreviewTarget(0, "__new__");
        QVERIFY(b.applyAttendancePreview());
        QCOMPARE(b.courses().size(), 2);
        QVERIFY(b.previewMoodleAttendanceJson(percentOnly, b.moodleAttendanceUrl()));
        QVERIFY(b.applyAttendancePreview());
        QCOMPARE(b.courses().size(), 2); // Confirmed mappings survive repeat imports.
        Backend reloaded(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QVERIFY(reloaded.previewMoodleAttendanceJson(percentOnly, b.moodleAttendanceUrl()));
        QVERIFY(reloaded.applyAttendancePreview());
        QCOMPARE(reloaded.courses().size(), 2);
    }

    void attendanceParserRejectsInvalidCounts()
    {
        QString error;
        QVERIFY(AttendanceParser::parse(R"({"rows":[{"courseName":"CS","measure":"sessions","attended":12,"total":10,"percent":120}]})", &error).isEmpty());
        QVERIFY(!error.isEmpty());
        QVERIFY(AttendanceParser::parse(R"({"rows":[{"courseName":"CS","measure":"sessions","attended":8,"total":10,"percent":60}]})", &error).isEmpty());
        const auto percentage = AttendanceParser::parse(R"({"rows":[{"courseName":"CS","percent":75}]})", &error);
        QCOMPARE(percentage.size(), 1);
        QCOMPARE(percentage.first().toMap().value("measure").toString(), QString("percentage"));
        QCOMPARE(percentage.first().toMap().value("total").toInt(), -1);
    }

    void recoveryMigrationAndSecretRedaction()
    {
        QTemporaryDir dir;
        const QByteArray old = R"({"settings":{"moodleUrl":"https://lms.sicsr.ac.in/my/","moodleFeedUrl":"https://moodle.test/feed?private=secret"},"courses":[{"id":"legacy","name":"Legacy","code":"L","attended":75,"totalClasses":100,"lmsAttendancePercent":75}],"bluMessages":[{"role":"blu","text":"Old conversation","courseId":"legacy"}]})";
        write(dir.filePath("data.json"), old);
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QVERIFY(QFile::exists(dir.filePath("data.json.pre-recovery")));
        QCOMPARE(b.moodleUrl(), QString("https://lms.sicsr.ac.in/my/"));
        QVERIFY(!b.courses().first().toMap().value("attendanceCountsKnown").toBool());
        QCOMPARE(b.courses().first().toMap().value("attendancePercent").toDouble(), 75.0);
        QCOMPARE(b.bluMessages().size(), 1); // Old shared history is General.
        b.setBluActiveCourseId("legacy"); QCOMPARE(b.bluMessages().size(), 0);
        b.setBluPersonality("humble_sassy");
        QCOMPARE(b.bluPersonality(), QString("humble_sassy"));
        QVERIFY(b.exportDataToFile(dir.filePath("export.json")));
        for (const auto &name : {"data.json", "data.json.bak", "export.json"}) {
            QFile file(dir.filePath(name)); QVERIFY(file.open(QIODevice::ReadOnly));
            QVERIFY(!file.readAll().contains("private=secret"));
        }
        Backend reloaded(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QCOMPARE(reloaded.bluPersonality(), QString("humble_sassy"));
        QCOMPARE(reloaded.moodleFeedUrl(), QString("https://moodle.test/feed?private=secret"));
    }

    void bluThreadsDraftsAndDiscard()
    {
        QTemporaryDir dir;
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        const auto first = b.addCourse("CS 101", "Algorithms", "", "", "", "", 3, 75);
        const auto second = b.addCourse("MA 101", "Mathematics", "", "", "", "", 3, 75);
        b.askBlu("Hello", first);
        QCOMPARE(b.bluMessages().size(), 2);
        b.setBluActiveCourseId(second);
        QVERIFY(b.bluMessages().isEmpty());
        b.askBlu("Hi", second);
        QCOMPARE(b.bluMessages().size(), 2);
        b.clearBluChat(); QVERIFY(b.bluMessages().isEmpty());
        b.setBluActiveCourseId(first); QCOMPARE(b.bluMessages().size(), 2);
        b.generateFlashcardsWithBlu(first, "Stack :: Last in first out\nQueue :: First in first out");
        QCOMPARE(b.flashcards().size(), 0);
        QCOMPARE(b.bluDrafts().size(), 1);
        auto draftId = b.bluDrafts().first().toMap().value("id").toString();
        b.discardBluDraft(draftId);
        QCOMPARE(b.flashcards().size(), 0);
        QVERIFY(b.bluDrafts().isEmpty());
        b.generateFlashcardsWithBlu(first, "Stack :: Last in first out");
        draftId = b.bluDrafts().first().toMap().value("id").toString();
        b.updateBluDraft(draftId, "Reviewed deck", "Stack :: Last item added is removed first");
        QVERIFY(b.applyBluDraft(draftId));
        QCOMPARE(b.flashcards().size(), 1);
        QVERIFY(!b.applyBluDraft(draftId));
        QVERIFY(b.undo());
        QCOMPARE(b.flashcards().size(), 0);
        QCOMPARE(b.bluDrafts().size(), 1);
    }

    void bluLiveRequestCapturesCourseAndStyle()
    {
        QTemporaryDir dir;
        QTcpServer server;
        QVERIFY2(server.listen(QHostAddress::LocalHost), qPrintable(server.errorString()));
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        b.setAiProvider("openai");
        b.setAiEndpoint(QString("http://127.0.0.1:%1/v1/chat/completions").arg(server.serverPort()));
        b.setBluCavemanMode(true); b.setBluContext7Enabled(false);
        const QString first = b.addCourse("CS 101", "Algorithms", "", "", "", "", 3, 75);
        const QString second = b.addCourse("MA 101", "Mathematics", "", "", "", "", 3, 75);
        QByteArray request;
        QTcpSocket *socket = nullptr;
        connect(&server, &QTcpServer::newConnection, &server, [&] {
            socket = server.nextPendingConnection();
            connect(socket, &QTcpSocket::readyRead, &server, [&] { request += socket->readAll(); });
        });
        b.askBlu("Explain algorithms", first);
        b.setBluActiveCourseId(second);
        QTRY_VERIFY_WITH_TIMEOUT(request.contains("Caveman Mode Active"), 5000);
        QVERIFY(request.contains("humble sassy coach"));
        QVERIFY(!request.contains("CS 101"));
        QVERIFY(!request.contains("MA 101"));
        const QByteArray body = R"({"choices":[{"message":{"content":"A clear explanation."}}]})";
        socket->write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " + QByteArray::number(body.size()) + "\r\nConnection: close\r\n\r\n" + body);
        socket->disconnectFromHost();
        QTRY_VERIFY_WITH_TIMEOUT(!b.bluBusy(), 5000);
        QVERIFY(b.bluMessages().isEmpty());
        b.setBluActiveCourseId(first);
        QCOMPARE(b.bluMessages().size(), 2);
        QCOMPARE(b.bluMessages().last().toMap().value("courseId").toString(), first);
    }

    void profileWritesRejectAStaleProcessAndPreserveCorruptData()
    {
        QTemporaryDir dir;
        Backend writer(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        Backend stale(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QVERIFY(!writer.addCourse("CS 301", "Algorithms", "", "", "", "", 3, 75).isEmpty());
        QVERIFY(stale.saveNote({}, {}, "New draft", "Keep in editor on failure").isEmpty());
        QVERIFY(stale.addCourse("BAD", "Stale write", "", "", "", "", 3, 75).isEmpty());
        QCOMPARE(stale.courses().size(), 0);
        QVERIFY(!stale.errorMessage().isEmpty());
        Backend reopened(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QCOMPARE(reopened.courses().size(), 1);
        QCOMPARE(reopened.notes().size(), 0);

        QVERIFY(reopened.exportDataToFile(dir.filePath("restore.json")));
        QTemporaryDir damaged;
        const QByteArray corrupt = "{ incomplete";
        write(damaged.filePath("data.json"), corrupt);
        Backend recovering(damaged.path(), nullptr, {}, nullptr, {}, &credentials);
        QVERIFY(recovering.saveNote({}, {}, "Do not overwrite", "draft").isEmpty());
        QFile original(damaged.filePath("data.json"));
        QVERIFY(original.open(QIODevice::ReadOnly));
        QCOMPARE(original.readAll(), corrupt);
        original.close();
        QVERIFY(recovering.importDataFromFile(dir.filePath("restore.json")));
        QCOMPARE(recovering.courses().size(), 1);
        QFile archived(damaged.filePath("data.json.unreadable"));
        QVERIFY(archived.open(QIODevice::ReadOnly));
        QCOMPARE(archived.readAll(), corrupt);
    }

    void bluReminderFiresOnlyOnItsPlannedDate()
    {
        QTemporaryDir dir;
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        b.setNotificationsEnabled(false);
        b.setAlarmSoundEnabled(false);
        b.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 23), QTime(22, 0)));
        QVERIFY(!b.addCourse("CS 301", "Algorithms", "", "", "", "", 3, 75).isEmpty());
        b.optimizeScheduleWithBlu();
        const auto plan = b.bluSchedulePlan();
        QVERIFY(!plan.isEmpty());
        const auto block = plan.first().toMap();
        QCOMPARE(block.value("dateIso").toString(), QString("2026-11-24"));
        QVERIFY(b.applyBluScheduleBlock(0));
        const auto time = QTime::fromString(block.value("startTime").toString(), "HH:mm");
        b.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 23), time));
        b.checkAndNotify(-1, false);
        QVERIFY(b.alarms().first().toMap().value("enabled").toBool());
        b.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 24), time));
        b.checkAndNotify(-1, false);
        QVERIFY(!b.alarms().first().toMap().value("enabled").toBool());
        QVERIFY(b.undo());
        QVERIFY(b.alarms().isEmpty());
    }

    void portalServiceCardsFitAtNarrowAndWideWidths()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        Translator translator(dir.filePath("language"), ":/i18n");
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &b);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(window->setProperty("currentTab", 4));
        auto *grid = window->findChild<QQuickItem *>("portalServicesGrid");
        QVERIFY(grid);

        for (int width : {1440, 520}) {
            window->resize(width, 800);
            QTRY_COMPARE(grid->property("columns").toInt(), width == 1440 ? 2 : 1);
            QTest::qWait(100);
            QList<QRectF> cardBounds;
            for (auto *card : grid->childItems()) {
                if (card->objectName() != "portalServiceCard")
                    continue;
                const QRectF bounds(card->position(), card->size());
                QVERIFY(bounds.width() > 200);
                QVERIFY(bounds.right() <= grid->width() + 1);
                for (const QRectF &other : cardBounds)
                    QVERIFY(!other.intersects(bounds));
                cardBounds.append(bounds);

                auto *content = card->findChild<QQuickItem *>("portalServiceContent");
                QVERIFY(content);
                qreal previousBottom = 0;
                for (auto *item : content->childItems()) {
                    if (!item->isVisible())
                        continue;
                    QVERIFY(item->y() >= previousBottom - 1);
                    previousBottom = item->y() + item->height();
                }
                QVERIFY(previousBottom <= content->height() + 1);
            }
            QCOMPARE(cardBounds.size(), 6);
            const QString captures = qEnvironmentVariable("SAPPHIRE_TEST_CAPTURE_DIR");
            if (!captures.isEmpty())
                QVERIFY(window->grabWindow().save(captures + QString("/sapphire-portal-%1.png").arg(width)));
        }
    }

    void gistAndNotesStayAlignedWhenActionsChangeContent()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        Translator translator(dir.filePath("language"), ":/i18n");
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        b.setCurrentDateTimeForTesting(QDateTime(QDate(2026, 11, 27), QTime(8, 30)));
        const QString course = b.addCourse("CS 301", "Algorithms and Data Structures", "", "", "201", "", 3.0, 75);
        QVERIFY(!b.addSlot(course, 5, "09:00", "10:15", "201", "Lecture").isEmpty());
        QVERIFY(!b.addTask(course, "Read Chapter 3", "Assignment", "2026-11-26T23:59", {}, {}).isEmpty());
        const QString body = "## Core Concepts\n\nReview binary heaps.\n\n## Active Recall Flashcards\n\nHeap :: A priority queue.";
        QVERIFY(!b.saveNote({}, course, "Algorithm study guide", body).isEmpty());
        const QString html = b.notePreviewHtml(body, "sans-serif");
        QVERIFY(html.contains("line-height:160%"));
        QVERIFY(html.contains("margin-top:24px"));
        QVERIFY(html.contains("margin-bottom:12px"));

        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &b);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QCOMPARE(window->property("currentTab").toInt(), 0);
        auto *tabs = window->findChild<QQuickItem *>("workspaceSectionTabs");
        QVERIFY(tabs && tabs->isVisible());
        auto *hero = window->findChild<QQuickItem *>("gistHero");
        auto *checkIn = window->findChild<QQuickItem *>("gistCheckIn");
        auto *actions = window->findChild<QQuickItem *>("gistHeroActions");
        QVERIFY(hero && checkIn && actions);
        const QString captures = qEnvironmentVariable("SAPPHIRE_TEST_CAPTURE_DIR");
        for (int width : {1440, 520}) {
            window->resize(width, 860);
            QTest::qWait(100);
            const QSize windowSize = window->size();
            const qreal heroWidth = hero->width();
            QVERIFY(heroWidth > 250 && heroWidth < window->width());
            QVERIFY(checkIn->isVisible());
            QVERIFY(QMetaObject::invokeMethod(checkIn, "clicked"));
            QTest::qWait(100);
            QCOMPARE(window->size(), windowSize);
            QCOMPARE(hero->width(), heroWidth);
            QCOMPARE(b.todaySlots().first().toMap().value("todayStatus").toString(), QString("present"));
            for (auto *button : actions->childItems())
                if (button->isVisible()) {
                    QVERIFY(button->x() >= 0);
                    QVERIFY(button->x() + button->width() <= actions->width() + 1);
                }
            if (!captures.isEmpty())
                QVERIFY(window->grabWindow().save(captures + QString("/sapphire-gist-%1.png").arg(width)));
            QVERIFY(b.undo());
        }
        auto *continueStudying = window->findChild<QQuickItem *>("gistContinueStudying");
        QVERIFY(continueStudying);
        const QSize narrowSize = window->size();
        QVERIFY(QMetaObject::invokeMethod(continueStudying, "clicked"));
        QTRY_COMPARE(window->property("currentTab").toInt(), 3);
        QCOMPARE(window->size(), narrowSize);
        window->resize(1440, 900);
        auto *study = window->findChild<QQuickItem *>("studyPane");
        auto *editor = window->findChild<QQuickItem *>("studyNoteEditor");
        auto *rail = window->findChild<QQuickItem *>("studySourceRail");
        QVERIFY(study && editor && rail);
        QVERIFY(study->setProperty("studioMode", "notes"));
        QVERIFY(study->setProperty("previewMode", true));
        QVERIFY(window->setProperty("bluCompanionOpen", true));
        QTRY_VERIFY(editor->isVisible() && !rail->isVisible());
        QTRY_VERIFY(editor->width() > 500);
        if (!captures.isEmpty())
            QVERIFY(window->grabWindow().save(captures + "/sapphire-notes-with-blu.png"));
        QVERIFY(window->setProperty("bluCompanionOpen", false));
        QTRY_VERIFY(rail->isVisible());
        window->resize(520, 800);
        QTRY_VERIFY(editor->isVisible() && !rail->isVisible());
        QVERIFY(study->setProperty("noteLibraryOpen", true));
        QTRY_VERIFY(rail->isVisible() && !editor->isVisible());
        QVERIFY(window->setProperty("currentTab", 1));
        auto *timetableActions = window->findChild<QQuickItem *>("timetableToolbar");
        QVERIFY(timetableActions && timetableActions->isVisible());
        auto *dayHeader = window->findChild<QQuickItem *>("timetableDayHeader");
        auto *gridViewport = window->findChild<QQuickItem *>("timetableGridViewport");
        QVERIFY(dayHeader && gridViewport);
        for (int width : {520, 1440}) {
            window->resize(width, 860);
            QTest::qWait(100);
            QCOMPARE(dayHeader->height(), qreal(34));
            QVERIFY(gridViewport->height() > 300);
            for (auto *item : timetableActions->childItems())
                if (item->isVisible())
                    QVERIFY(item->x() >= 0 && item->x() + item->width() <= timetableActions->width() + 1);
        }
        if (!captures.isEmpty())
            QVERIFY(window->grabWindow().save(captures + "/sapphire-timetable-1440.png"));
    }

    void workspaceLayoutsAndMoodlePageFixture()
    {
        QTemporaryDir dir;
        Theme theme(dir.path());
        Translator translator(dir.filePath("language"), ":/i18n");
        Backend b(dir.path(), nullptr, {}, nullptr, {}, &credentials);
        b.loadSampleSemester(); b.setMoodleUrl("https://moodle.test");
        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &b);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        const QString course = b.courses().first().toMap().value("id").toString();
        window->setProperty("selectedCourseId", course);
        b.askBlu("Create a study guide", course);
        window->setProperty("currentTab", 3); window->setProperty("bluCompanionOpen", true);
        window->resize(1440, 900); window->show();
        QTest::qWait(250);
        auto *source = window->findChild<QQuickItem *>("studyPane");
        auto *companion = window->findChild<QQuickItem *>("bluCompanionPane");
        QVERIFY(source && companion);
        QVERIFY(source->isVisible()); QVERIFY(companion->isVisible());
        QVERIFY(source->width() >= 500); QVERIFY(companion->width() >= 350);
        const QString captures = qEnvironmentVariable("SAPPHIRE_TEST_CAPTURE_DIR");
        const auto wide = window->grabWindow();
        QVERIFY(!wide.isNull());
        if (!captures.isEmpty()) QVERIFY(wide.save(captures + "/sapphire-recovery-study-wide.png"));
        window->resize(760, 780); QTest::qWait(200);
        QVERIFY(!source->isVisible()); QVERIFY(companion->isVisible());
        QVERIFY(companion->width() > 400);
        QVERIFY(companion->setProperty("reviewingDrafts", true));
        QTest::qWait(100);
        const auto narrow = window->grabWindow();
        QVERIFY(!narrow.isNull());
        if (!captures.isEmpty()) QVERIFY(narrow.save(captures + "/sapphire-recovery-study-narrow.png"));
        window->setProperty("bluCompanionOpen", false);
        window->resize(520, 780);
        QTest::qWait(100);
        QVERIFY(source->isVisible());
        auto *footer = window->findChild<QQuickItem *>("flashcardFooter");
        QVERIFY(footer && footer->isVisible());
        QList<QRectF> actionBounds;
        QList<QQuickItem *> visualItems = footer->childItems();
        while (!visualItems.isEmpty()) {
            auto *action = visualItems.takeLast();
            visualItems.append(action->childItems());
            if (action->objectName() != "flashcardFooterAction")
                continue;
            const QRectF bounds = action->mapRectToItem(footer, action->boundingRect());
            QVERIFY(bounds.left() >= -1 && bounds.right() <= footer->width() + 1);
            for (const QRectF &other : actionBounds)
                QVERIFY(!other.intersects(bounds));
            actionBounds.append(bounds);
        }
        QCOMPARE(actionBounds.size(), 7);
        window->setProperty("currentTab", 4);
        auto *portal = window->findChild<QObject *>("portalPane"); QVERIFY(portal);
        portal->setProperty("moodleBrowserActive", true); portal->setProperty("moodleBrowserVisible", true);
        QTRY_VERIFY_WITH_TIMEOUT(window->findChild<QObject *>("moodleWebView"), 5000);
        auto *web = window->findChild<QObject *>("moodleWebView");
        const QString html = "<html><body><table><thead><tr><th>Course</th><th>Points</th><th>Percentage</th></tr></thead>"
            "<tbody><tr><td><a href='/course/view.php?id=1'>CS 301 Algorithms</a></td><td>15 / 20</td><td>75%</td></tr></tbody></table></body></html>";
        QVERIFY(QMetaObject::invokeMethod(web, "loadHtml", Q_ARG(QString, html), Q_ARG(QUrl, QUrl(b.moodleAttendanceUrl()))));
        auto *browser = window->findChild<QObject *>("moodleBrowser"); QVERIFY(browser);
        QTest::qWait(250);
        QTRY_VERIFY_WITH_TIMEOUT(([&] {
            if (!web->property("loading").toBool()) QMetaObject::invokeMethod(browser, "previewCurrentAttendancePage");
            return !b.attendancePreview().isEmpty();
        })(), 15000);
        QCOMPARE(b.attendancePreview().first().toMap().value("measure").toString(), QString("points"));
        QCOMPARE(b.attendancePreview().first().toMap().value("pointsPossible").toInt(), 20);
        QCOMPARE(b.attendancePreview().first().toMap().value("percent").toDouble(), 75.0);
        window->resize(1280, 840); QTest::qWait(200);
        if (!captures.isEmpty()) QVERIFY(window->grabWindow().save(captures + "/sapphire-recovery-attendance-preview.png"));
        // No Apply action occurred: importing a page only staged a preview.
        QVERIFY(b.courses().first().toMap().value("attendanceSnapshot").toMap().isEmpty());
    }

private:
    static void write(const QString &path, const QByteArray &contents)
    {
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        QCOMPARE(file.write(contents), contents.size());
    }
};
