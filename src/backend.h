#pragma once

#include "alarmplayer.h"
#include "credentialstore.h"
#include <memory>
#include "sicsrclient.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QSet>
#include <QTcpServer>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <functional>

class FilePicker;

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap connectionStates READ connectionStates NOTIFY settingsChanged)
    Q_PROPERTY(double bluPaneRatio READ bluPaneRatio WRITE setBluPaneRatio NOTIFY settingsChanged)
    Q_PROPERTY(QString buildVersion READ buildVersion CONSTANT)
    Q_PROPERTY(QString webEngineProfilePath READ webEngineProfilePath CONSTANT)
    Q_PROPERTY(QString moodleAttendanceUrl READ moodleAttendanceUrl CONSTANT)
    Q_PROPERTY(QString attendanceExtractionScript READ attendanceExtractionScript CONSTANT)
    Q_PROPERTY(QVariantList attendancePreview READ attendancePreview NOTIFY attendancePreviewChanged)
    Q_PROPERTY(QString attendancePreviewSource READ attendancePreviewSource NOTIFY attendancePreviewChanged)
    Q_PROPERTY(QString attendanceImportStatus READ attendanceImportStatus NOTIFY attendancePreviewChanged)
    Q_PROPERTY(QString bluActiveCourseId READ bluActiveCourseId WRITE setBluActiveCourseId NOTIFY bluChanged)
    Q_PROPERTY(QString bluConnectionStatus READ bluConnectionStatus NOTIFY bluChanged)
    Q_PROPERTY(QVariantList bluDrafts READ bluDrafts NOTIFY bluChanged)
    Q_PROPERTY(QVariantList courses READ courses NOTIFY dataChanged)
    Q_PROPERTY(QVariantList timetableSlots READ timetableSlots NOTIFY dataChanged)
    Q_PROPERTY(QVariantList todaySlots READ todaySlots NOTIFY dataChanged)
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY dataChanged)
    Q_PROPERTY(QVariantList documents READ documents NOTIFY dataChanged)
    Q_PROPERTY(QVariantList notes READ notes NOTIFY dataChanged)
    Q_PROPERTY(QVariantList syllabusUnits READ syllabusUnits NOTIFY dataChanged)
    Q_PROPERTY(QVariantList flashcards READ flashcards NOTIFY dataChanged)
    Q_PROPERTY(QVariantList alarms READ alarms NOTIFY dataChanged)
    Q_PROPERTY(QVariantList assessments READ assessments NOTIFY dataChanged)
    Q_PROPERTY(QVariantList weeklyStudyStats READ weeklyStudyStats NOTIFY dataChanged)
    Q_PROPERTY(QVariantList courseStudyStats READ courseStudyStats NOTIFY dataChanged)
    Q_PROPERTY(QVariantList sicsrAvailableBatches READ sicsrAvailableBatches NOTIFY settingsChanged)
    Q_PROPERTY(QVariantList mailItems READ mailItems NOTIFY dataChanged)
    Q_PROPERTY(QString currentDateIso READ currentDateIso NOTIFY dataChanged)
    Q_PROPERTY(int currentMinuteOfDay READ currentMinuteOfDay NOTIFY dataChanged)

    Q_PROPERTY(QString moodleUrl READ moodleUrl WRITE setMoodleUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString moodleSiteUrl READ moodleSiteUrl WRITE setMoodleSiteUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString moodleToken READ moodleToken WRITE setMoodleToken NOTIFY settingsChanged)
    Q_PROPERTY(bool moodleTokenConfigured READ moodleTokenConfigured NOTIFY settingsChanged)
    Q_PROPERTY(QString moodleAuthStatus READ moodleAuthStatus NOTIFY settingsChanged)
    Q_PROPERTY(QString googleClientId READ googleClientId WRITE setGoogleClientId NOTIFY settingsChanged)
    Q_PROPERTY(QString googleClientSecret READ googleClientSecret WRITE setGoogleClientSecret NOTIFY settingsChanged)
    Q_PROPERTY(bool googleConnected READ googleConnected NOTIFY settingsChanged)
    Q_PROPERTY(QString googleAuthStatus READ googleAuthStatus NOTIFY settingsChanged)
    Q_PROPERTY(QString moodleFeedUrl READ moodleFeedUrl WRITE setMoodleFeedUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString mailUrl READ mailUrl WRITE setMailUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString classroomUrl READ classroomUrl WRITE setClassroomUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString driveUrl READ driveUrl WRITE setDriveUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString docsUrl READ docsUrl WRITE setDocsUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString semesterName READ semesterName WRITE setSemesterName NOTIFY settingsChanged)
    Q_PROPERTY(int notifyLeadMinutes READ notifyLeadMinutes WRITE setNotifyLeadMinutes NOTIFY settingsChanged)
    Q_PROPERTY(bool notificationsEnabled READ notificationsEnabled WRITE setNotificationsEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool alarmSoundEnabled READ alarmSoundEnabled WRITE setAlarmSoundEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool alarmTakeoverEnabled READ alarmTakeoverEnabled WRITE setAlarmTakeoverEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool monochromeMode READ monochromeMode WRITE setMonochromeMode NOTIFY settingsChanged)
    Q_PROPERTY(int dailyStudyGoalMinutes READ dailyStudyGoalMinutes WRITE setDailyStudyGoalMinutes NOTIFY settingsChanged)
    Q_PROPERTY(QString goalReminderTime READ goalReminderTime WRITE setGoalReminderTime NOTIFY settingsChanged)
    Q_PROPERTY(QStringList sicsrBatches READ sicsrBatches WRITE setSicsrBatches NOTIFY settingsChanged)
    Q_PROPERTY(QString sicsrSyncRange READ sicsrSyncRange WRITE setSicsrSyncRange NOTIFY settingsChanged)
    Q_PROPERTY(QString aiProvider READ aiProvider WRITE setAiProvider NOTIFY settingsChanged)
    Q_PROPERTY(QString aiApiKey READ aiApiKey WRITE setAiApiKey NOTIFY settingsChanged)
    Q_PROPERTY(QString aiEndpoint READ aiEndpoint WRITE setAiEndpoint NOTIFY settingsChanged)
    Q_PROPERTY(QString aiModel READ aiModel WRITE setAiModel NOTIFY settingsChanged)
    Q_PROPERTY(QString aiSummaryStyle READ aiSummaryStyle WRITE setAiSummaryStyle NOTIFY settingsChanged)
    Q_PROPERTY(QString uiDensity READ uiDensity WRITE setUiDensity NOTIFY settingsChanged)
    Q_PROPERTY(bool use24HourClock READ use24HourClock WRITE setUse24HourClock NOTIFY settingsChanged)
    Q_PROPERTY(int defaultMinAttendance READ defaultMinAttendance WRITE setDefaultMinAttendance NOTIFY settingsChanged)
    Q_PROPERTY(int defaultFocusMinutes READ defaultFocusMinutes WRITE setDefaultFocusMinutes NOTIFY settingsChanged)
    Q_PROPERTY(int alarmLoopMs READ alarmLoopMs WRITE setAlarmLoopMs NOTIFY settingsChanged)
    Q_PROPERTY(bool quietHoursEnabled READ quietHoursEnabled WRITE setQuietHoursEnabled NOTIFY settingsChanged)
    Q_PROPERTY(QString quietHoursStart READ quietHoursStart WRITE setQuietHoursStart NOTIFY settingsChanged)
    Q_PROPERTY(QString quietHoursEnd READ quietHoursEnd WRITE setQuietHoursEnd NOTIFY settingsChanged)
    Q_PROPERTY(QString alarmSoundProfile READ alarmSoundProfile WRITE setAlarmSoundProfile NOTIFY settingsChanged)
    Q_PROPERTY(int alarmVolumePercent READ alarmVolumePercent WRITE setAlarmVolumePercent NOTIFY settingsChanged)
    Q_PROPERTY(QString windowPreset READ windowPreset WRITE setWindowPreset NOTIFY settingsChanged)
    Q_PROPERTY(bool compactSidebar READ compactSidebar WRITE setCompactSidebar NOTIFY settingsChanged)
    Q_PROPERTY(bool showShortcutHints READ showShortcutHints WRITE setShowShortcutHints NOTIFY settingsChanged)
    Q_PROPERTY(int attendanceWarnMargin READ attendanceWarnMargin WRITE setAttendanceWarnMargin NOTIFY settingsChanged)
    Q_PROPERTY(int focusBreakMinutes READ focusBreakMinutes WRITE setFocusBreakMinutes NOTIFY settingsChanged)
    Q_PROPERTY(QString bluPersonality READ bluPersonality WRITE setBluPersonality NOTIFY settingsChanged)
    Q_PROPERTY(bool bluCavemanMode READ bluCavemanMode WRITE setBluCavemanMode NOTIFY settingsChanged)
    Q_PROPERTY(bool bluContext7Enabled READ bluContext7Enabled WRITE setBluContext7Enabled NOTIFY settingsChanged)
    Q_PROPERTY(double aiTemperature READ aiTemperature WRITE setAiTemperature NOTIFY settingsChanged)
    Q_PROPERTY(int bluMaxPdfPages READ bluMaxPdfPages WRITE setBluMaxPdfPages NOTIFY settingsChanged)
    Q_PROPERTY(int defaultSnoozeMinutes READ defaultSnoozeMinutes WRITE setDefaultSnoozeMinutes NOTIFY settingsChanged)
    Q_PROPERTY(QString bluStudyExportDir READ bluStudyExportDir WRITE setBluStudyExportDir NOTIFY settingsChanged)
    Q_PROPERTY(bool bluAutoGuideToStudy READ bluAutoGuideToStudy WRITE setBluAutoGuideToStudy NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap studentProfile READ studentProfile NOTIFY settingsChanged)
    Q_PROPERTY(int totalStudyMinutes READ totalStudyMinutes NOTIFY dataChanged)
    Q_PROPERTY(double totalCredits READ totalCredits NOTIFY dataChanged)

    Q_PROPERTY(QString nextClassSummary READ nextClassSummary NOTIFY dataChanged)
    Q_PROPERTY(QString nextClassCountdown READ nextClassCountdown NOTIFY dataChanged)
    Q_PROPERTY(QString nextSlotId READ nextSlotId NOTIFY dataChanged)
    Q_PROPERTY(QString nextAlarmSummary READ nextAlarmSummary NOTIFY dataChanged)
    Q_PROPERTY(QString mailDigest READ mailDigest NOTIFY dataChanged)
    Q_PROPERTY(QString mailLastSynced READ mailLastSynced NOTIFY dataChanged)
    Q_PROPERTY(int unreadMailCount READ unreadMailCount NOTIFY dataChanged)
    Q_PROPERTY(double overallAttendance READ overallAttendance NOTIFY dataChanged)
    Q_PROPERTY(double overallSyllabusPercent READ overallSyllabusPercent NOTIFY dataChanged)
    Q_PROPERTY(int pendingTaskCount READ pendingTaskCount NOTIFY dataChanged)
    Q_PROPERTY(int overdueCount READ overdueCount NOTIFY dataChanged)
    Q_PROPERTY(double weightedAverage READ weightedAverage NOTIFY dataChanged)
    Q_PROPERTY(int dueFlashcardCount READ dueFlashcardCount NOTIFY dataChanged)
    Q_PROPERTY(int masteredFlashcardCount READ masteredFlashcardCount NOTIFY dataChanged)
    Q_PROPERTY(double dailyGoalProgress READ dailyGoalProgress NOTIFY dataChanged)
    Q_PROPERTY(int studyStreakDays READ studyStreakDays NOTIFY dataChanged)
    Q_PROPERTY(bool isEmpty READ isEmpty NOTIFY dataChanged)

    Q_PROPERTY(bool focusRunning READ focusRunning NOTIFY focusChanged)
    Q_PROPERTY(int focusSecondsLeft READ focusSecondsLeft NOTIFY focusChanged)
    Q_PROPERTY(int focusDurationMinutes READ focusDurationMinutes NOTIFY focusChanged)
    Q_PROPERTY(QString focusCourseId READ focusCourseId NOTIFY focusChanged)
    Q_PROPERTY(QString focusCourseCode READ focusCourseCode NOTIFY focusChanged)
    Q_PROPERTY(int focusMinutesToday READ focusMinutesToday NOTIFY focusChanged)
    Q_PROPERTY(QString focusPhase READ focusPhase NOTIFY focusChanged)
    Q_PROPERTY(int focusCyclesToday READ focusCyclesToday NOTIFY focusChanged)
    Q_PROPERTY(QString focusTaskId READ focusTaskId NOTIFY focusChanged)

    Q_PROPERTY(bool hasActiveAlarm READ hasActiveAlarm NOTIFY alarmChanged)
    Q_PROPERTY(QVariantMap activeAlarm READ activeAlarm NOTIFY alarmChanged)

    Q_PROPERTY(bool canUndo READ canUndo NOTIFY historyChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY historyChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool syllabusBusy READ syllabusBusy NOTIFY busyChanged)
    Q_PROPERTY(bool aiBusy READ aiBusy NOTIFY busyChanged)
    Q_PROPERTY(bool bluBusy READ bluBusy NOTIFY bluChanged)
    Q_PROPERTY(QString bluStatusMood READ bluStatusMood NOTIFY bluChanged)
    Q_PROPERTY(QString bluSummary READ bluSummary NOTIFY bluChanged)
    Q_PROPERTY(QString bluLastOptimized READ bluLastOptimized NOTIFY bluChanged)
    Q_PROPERTY(QString lmsAttendanceLastSynced READ lmsAttendanceLastSynced NOTIFY dataChanged)
    Q_PROPERTY(QVariantList bluMessages READ bluMessages NOTIFY bluChanged)
    Q_PROPERTY(QVariantList bluAttachments READ bluAttachments NOTIFY bluChanged)
    Q_PROPERTY(QString bluLastContext7Lib READ bluLastContext7Lib NOTIFY bluChanged)
    Q_PROPERTY(QVariantList bluSchedulePlan READ bluSchedulePlan NOTIFY bluChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY feedbackChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY feedbackChanged)

public:
    explicit Backend(const QString &dataDir = {}, FilePicker *picker = nullptr,
                     const QString &notifyBinary = {}, QObject *parent = nullptr,
                     const QString &playBinary = {}, CredentialStore *credentials = nullptr);

    double bluPaneRatio() const { return m_bluPaneRatio; }
    void setBluPaneRatio(double ratio);
    QVariantMap connectionStates() const { return m_connectionStates; }
    QString buildVersion() const;
    static QString version();
    QString webEngineProfilePath() const { return m_dataDir + "/webengine"; }
    QString moodleAttendanceUrl() const;
    Q_INVOKABLE bool isAttendanceReportUrl(const QString &url) const;
    Q_INVOKABLE void clearMoodleSession(QObject *profile);
    QString attendanceExtractionScript() const;
    QVariantList attendancePreview() const { return m_attendancePreview; }
    QString attendancePreviewSource() const { return m_attendancePreviewSource; }
    QString attendanceImportStatus() const { return m_attendanceImportStatus; }
    Q_INVOKABLE bool previewMoodleAttendanceJson(const QString &json, const QString &sourceUrl);
    Q_INVOKABLE void setAttendancePreviewTarget(int row, const QString &courseId);
    Q_INVOKABLE void setAttendancePreviewSelected(int row, bool selected);
    Q_INVOKABLE bool applyAttendancePreview();
    Q_INVOKABLE void discardAttendancePreview();
    QString bluActiveCourseId() const { return m_bluActiveCourseId; }
    void setBluActiveCourseId(const QString &courseId);
    QString bluConnectionStatus() const;
    QVariantList bluDrafts() const;
    Q_INVOKABLE void updateBluDraft(const QString &id, const QString &title, const QString &body);
    Q_INVOKABLE bool applyBluDraft(const QString &id);
    Q_INVOKABLE void discardBluDraft(const QString &id);

    QVariantList courses() const { return m_coursesList; }
    QVariantList timetableSlots() const { return m_slotsList; }
    QVariantList todaySlots() const { return m_todaySlotsList; }
    QVariantList tasks() const { return m_tasksList; }
    QVariantList documents() const { return m_documentsList; }
    QVariantList notes() const { return m_notesList; }
    QVariantList syllabusUnits() const { return m_syllabusList; }
    QVariantList flashcards() const { return m_flashcardsList; }
    QVariantList alarms() const { return m_alarmsList; }
    QVariantList assessments() const { return m_assessmentsList; }
    QVariantList weeklyStudyStats() const { return m_weeklyStudyStats; }
    QVariantList courseStudyStats() const { return m_courseStudyStats; }
    QVariantList sicsrAvailableBatches() const { return m_sicsrAvailableBatches; }
    QVariantList mailItems() const { return m_mailItemsList; }
    QString currentDateIso() const;
    int currentMinuteOfDay() const;

    QString moodleUrl() const { return m_moodleUrl; }
    void setMoodleUrl(const QString &url);
    QString moodleSiteUrl() const { return m_moodleSiteUrl; }
    void setMoodleSiteUrl(const QString &url);
    QString moodleToken() const { return m_moodleToken; }
    void setMoodleToken(const QString &token);
    bool moodleTokenConfigured() const { return !m_moodleToken.isEmpty(); }
    QString moodleAuthStatus() const { return m_moodleAuthStatus; }
    QString googleClientId() const { return m_googleClientId; }
    void setGoogleClientId(const QString &clientId);
    QString googleClientSecret() const { return m_googleClientSecret; }
    void setGoogleClientSecret(const QString &secret);
    bool googleConnected() const { return !m_googleRefreshToken.isEmpty(); }
    QString googleAuthStatus() const { return m_googleAuthStatus; }
    QString moodleFeedUrl() const { return m_moodleFeedUrl; }
    void setMoodleFeedUrl(const QString &url);
    QString mailUrl() const { return m_mailUrl; }
    void setMailUrl(const QString &url);
    QString classroomUrl() const { return m_classroomUrl; }
    void setClassroomUrl(const QString &url);
    QString driveUrl() const { return m_driveUrl; }
    void setDriveUrl(const QString &url);
    QString docsUrl() const { return m_docsUrl; }
    void setDocsUrl(const QString &url);
    QString semesterName() const { return m_semesterName; }
    void setSemesterName(const QString &name);
    int notifyLeadMinutes() const { return m_notifyLeadMinutes; }
    void setNotifyLeadMinutes(int minutes);
    bool notificationsEnabled() const { return m_notificationsEnabled; }
    void setNotificationsEnabled(bool enabled);
    bool alarmSoundEnabled() const { return m_alarmSoundEnabled; }
    void setAlarmSoundEnabled(bool enabled);
    bool alarmTakeoverEnabled() const { return m_alarmTakeoverEnabled; }
    void setAlarmTakeoverEnabled(bool enabled);
    bool monochromeMode() const { return m_monochromeMode; }
    void setMonochromeMode(bool mono);
    int dailyStudyGoalMinutes() const { return m_dailyStudyGoalMinutes; }
    void setDailyStudyGoalMinutes(int minutes);
    QString goalReminderTime() const { return m_goalReminderTime; }
    void setGoalReminderTime(const QString &hhmm);
    QStringList sicsrBatches() const { return m_sicsrBatches; }
    void setSicsrBatches(const QStringList &batches);
    QString sicsrSyncRange() const { return m_sicsrSyncRange; }
    void setSicsrSyncRange(const QString &range);
    QString aiProvider() const { return m_aiProvider; }
    void setAiProvider(const QString &provider);
    QString aiApiKey() const { return m_aiApiKey; }
    void setAiApiKey(const QString &key);
    QString aiEndpoint() const { return m_aiEndpoint; }
    void setAiEndpoint(const QString &endpoint);
    QString aiModel() const { return m_aiModel; }
    void setAiModel(const QString &model);
    QString aiSummaryStyle() const { return m_aiSummaryStyle; }
    void setAiSummaryStyle(const QString &style);
    QString uiDensity() const { return m_uiDensity; }
    void setUiDensity(const QString &density);
    bool use24HourClock() const { return m_use24HourClock; }
    void setUse24HourClock(bool use24);
    int defaultMinAttendance() const { return m_defaultMinAttendance; }
    void setDefaultMinAttendance(int pct);
    int defaultFocusMinutes() const { return m_defaultFocusMinutes; }
    void setDefaultFocusMinutes(int mins);
    int alarmLoopMs() const { return m_alarmLoopMs; }
    void setAlarmLoopMs(int ms);
    bool quietHoursEnabled() const { return m_quietHoursEnabled; }
    void setQuietHoursEnabled(bool enabled);
    QString quietHoursStart() const { return m_quietHoursStart; }
    void setQuietHoursStart(const QString &hhmm);
    QString quietHoursEnd() const { return m_quietHoursEnd; }
    void setQuietHoursEnd(const QString &hhmm);
    QString alarmSoundProfile() const { return m_alarmSoundProfile; }
    void setAlarmSoundProfile(const QString &profile);
    int alarmVolumePercent() const { return m_alarmVolumePercent; }
    void setAlarmVolumePercent(int pct);
    QString windowPreset() const { return m_windowPreset; }
    void setWindowPreset(const QString &preset);
    bool compactSidebar() const { return m_compactSidebar; }
    void setCompactSidebar(bool compact);
    bool showShortcutHints() const { return m_showShortcutHints; }
    void setShowShortcutHints(bool show);
    int attendanceWarnMargin() const { return m_attendanceWarnMargin; }
    void setAttendanceWarnMargin(int pct);
    int focusBreakMinutes() const { return m_focusBreakMinutes; }
    void setFocusBreakMinutes(int mins);
    QString bluPersonality() const { return m_bluPersonality; }
    void setBluPersonality(const QString &tone);
    bool bluCavemanMode() const { return m_bluCavemanMode; }
    void setBluCavemanMode(bool on);
    bool bluContext7Enabled() const { return m_bluContext7Enabled; }
    void setBluContext7Enabled(bool on);
    double aiTemperature() const { return m_aiTemperature; }
    void setAiTemperature(double temp);
    int bluMaxPdfPages() const { return m_bluMaxPdfPages; }
    void setBluMaxPdfPages(int pages);
    int defaultSnoozeMinutes() const { return m_defaultSnoozeMinutes; }
    void setDefaultSnoozeMinutes(int mins);
    QString bluStudyExportDir() const;
    void setBluStudyExportDir(const QString &dir);
    bool bluAutoGuideToStudy() const { return m_bluAutoGuideToStudy; }
    void setBluAutoGuideToStudy(bool on);
    bool syllabusBusy() const { return m_syllabusBusy; }
    QVariantMap studentProfile() const { return m_studentProfile; }
    int totalStudyMinutes() const;
    double totalCredits() const;

    QString nextClassSummary() const { return m_nextClassSummary; }
    QString nextClassCountdown() const { return m_nextClassCountdown; }
    QString nextSlotId() const { return m_nextSlotId; }
    QString nextAlarmSummary() const { return m_nextAlarmSummary; }
    QString mailDigest() const { return m_mailDigest; }
    QString mailLastSynced() const { return m_mailLastSyncedLabel; }
    int unreadMailCount() const { return m_unreadMailCount; }
    double overallAttendance() const { return m_overallAttendance; }
    double overallSyllabusPercent() const { return m_overallSyllabusPercent; }
    int pendingTaskCount() const { return m_pendingTaskCount; }
    int overdueCount() const { return m_overdueCount; }
    double weightedAverage() const { return m_weightedAverage; }
    int dueFlashcardCount() const { return m_dueFlashcardCount; }
    int masteredFlashcardCount() const { return m_masteredFlashcardCount; }
    double dailyGoalProgress() const;
    int studyStreakDays() const { return m_studyStreakDays; }
    bool isEmpty() const { return m_courses.isEmpty() && m_tasks.isEmpty() && m_notes.isEmpty(); }

    bool focusRunning() const { return m_focusRunning; }
    int focusSecondsLeft() const { return m_focusSecondsLeft; }
    int focusDurationMinutes() const { return m_focusDurationMinutes; }
    QString focusCourseId() const { return m_focusCourseId; }
    QString focusCourseCode() const;
    int focusMinutesToday() const;
    QString focusPhase() const { return m_focusPhase; }
    int focusCyclesToday() const { return m_focusCyclesToday; }
    QString focusTaskId() const { return m_focusTaskId; }

    bool hasActiveAlarm() const { return !m_activeAlarm.isEmpty(); }
    QVariantMap activeAlarm() const { return m_activeAlarm; }

    bool canUndo() const { return !m_undoStack.isEmpty(); }
    bool canRedo() const { return !m_redoStack.isEmpty(); }
    bool busy() const { return m_busy; }
    bool aiBusy() const { return m_aiBusy; }
    bool bluBusy() const { return m_bluBusy; }
    QString bluStatusMood() const;
    QString bluSummary() const { return m_bluSummary; }
    QString bluLastOptimized() const { return m_bluLastOptimizedIso; }
    QString lmsAttendanceLastSynced() const { return m_lmsAttendanceLastSyncedIso; }
    QVariantList bluMessages() const;
    QVariantList bluAttachments() const { return m_bluAttachments; }
    QString bluLastContext7Lib() const { return m_bluLastContext7Lib; }
    QVariantList bluSchedulePlan() const { return m_bluSchedulePlan; }
    QString statusMessage() const { return m_statusMessage; }
    QString errorMessage() const { return m_persistenceError.isEmpty() ? m_errorMessage : m_persistenceError; }

    QString dataFilePath() const;
    void setCurrentDateTimeForTesting(const QDateTime &dt);
    QDateTime now() const;

    // Actions exposed to QML and CLI
    Q_INVOKABLE void primaryAction();
    Q_INVOKABLE bool undo();
    Q_INVOKABLE bool redo();
    Q_INVOKABLE void clearFeedback();

    Q_INVOKABLE QString addCourse(const QString &code, const QString &name, const QString &instructor,
                                  const QString &instructorEmail, const QString &room, const QString &color,
                                  double credits, int minAttendance = 75, const QString &moodleCourseUrl = {},
                                  double gradePercent = -1.0, const QString &semester = {});
    Q_INVOKABLE bool updateCourse(const QString &id, const QString &code, const QString &name,
                                  const QString &instructor, const QString &instructorEmail,
                                  const QString &room, const QString &color, double credits,
                                  int minAttendance, const QString &moodleCourseUrl,
                                  double gradePercent = -1.0, const QString &semester = {});
    Q_INVOKABLE bool toggleCourseSelected(const QString &id);
    Q_INVOKABLE bool setCourseSemester(const QString &id, const QString &semester);
    Q_INVOKABLE void setAllCoursesSelected(bool selected, const QString &semesterFilter = {});
    Q_INVOKABLE bool deleteCourse(const QString &id);

    Q_INVOKABLE bool markAttendance(const QString &courseId, bool present);
    Q_INVOKABLE bool setAttendance(const QString &courseId, int attended, int total);
    Q_INVOKABLE QVariantMap simulateAttendance(const QString &courseId, int deltaAttend, int deltaMiss) const;

    // Assessments & Target Grade Calculator
    Q_INVOKABLE QString addAssessment(const QString &courseId, const QString &title,
                                      double earned, double maxScore, double weight);
    Q_INVOKABLE bool deleteAssessment(const QString &assessmentId);
    Q_INVOKABLE QVariantMap requiredScoreForTarget(const QString &courseId, double targetPercent) const;

    Q_INVOKABLE QString addSlot(const QString &courseId, int dayOfWeek, const QString &startTime,
                                const QString &endTime, const QString &room, const QString &kind,
                                const QString &dateIso = {});
    Q_INVOKABLE bool deleteSlot(const QString &slotId);
    Q_INVOKABLE bool markSlotToday(const QString &slotId, const QString &status);
    Q_INVOKABLE QVariantList slotsForWeek(const QString &mondayIso) const;

    Q_INVOKABLE QString addTask(const QString &courseId, const QString &title, const QString &kind,
                                const QString &dueIso, const QString &url = {}, const QString &notes = {});
    Q_INVOKABLE bool toggleTask(const QString &taskId);
    Q_INVOKABLE bool deleteTask(const QString &taskId);

    Q_INVOKABLE QString addDocument(const QString &courseId, const QString &title,
                                    const QString &pathOrUrl, const QString &kind,
                                    const QString &folder = {}, const QString &examTerm = {});
    Q_INVOKABLE void pickAndAddDocument(const QString &courseId, const QString &kind,
                                        const QString &folder = {}, const QString &examTerm = {});
    Q_INVOKABLE void pickAndAddFolder(const QString &courseId, const QString &folder = "Past Papers");
    Q_INVOKABLE int scanFolderIntoDocuments(const QString &courseId, const QString &dirPath,
                                            const QString &folder = "Past Papers");
    Q_INVOKABLE void pickAndOpenPdf(const QString &courseId = {});
    Q_INVOKABLE bool openDocument(const QString &docId);
    Q_INVOKABLE bool deleteDocument(const QString &docId);

    Q_INVOKABLE QString saveNote(const QString &noteId, const QString &courseId,
                                 const QString &title, const QString &body);
    Q_INVOKABLE void appendToNoteOrCreate(const QString &courseId, const QString &title, const QString &snippet);
    Q_INVOKABLE QString notePreviewHtml(const QString &markdown, const QString &fontFamily) const;
    Q_INVOKABLE int countDraftFlashcards(const QString &markdown) const;
    Q_INVOKABLE bool togglePinNote(const QString &noteId);
    Q_INVOKABLE bool deleteNote(const QString &noteId);
    Q_INVOKABLE void exportNoteMarkdown(const QString &noteId);

    // Syllabus Tracker
    Q_INVOKABLE QString addSyllabusUnit(const QString &courseId, const QString &title,
                                        const QString &topics = {});
    Q_INVOKABLE int bulkAddSyllabusUnits(const QString &courseId, const QString &multilineText);
    Q_INVOKABLE bool cycleSyllabusStatus(const QString &unitId);
    Q_INVOKABLE bool setSyllabusStatus(const QString &unitId, const QString &status);
    Q_INVOKABLE bool deleteSyllabusUnit(const QString &unitId);

    // Markdown Flashcards (Active Recall)
    Q_INVOKABLE QString addFlashcard(const QString &courseId, const QString &front,
                                     const QString &back, const QString &sourceNoteId = {});
    Q_INVOKABLE bool reviewFlashcard(const QString &cardId, int rating); // 1=Hard, 2=Good, 3=Easy
    Q_INVOKABLE bool deleteFlashcard(const QString &cardId);
    static QVector<QPair<QString, QString>> extractFlashcardsFromMarkdown(const QString &markdown);

    // Alarms & Reminders
    Q_INVOKABLE QString addAlarm(const QString &title, const QString &timeHHMM,
                                 const QString &repeat = "daily", const QString &courseId = {});
    Q_INVOKABLE bool toggleAlarm(const QString &alarmId);
    Q_INVOKABLE bool deleteAlarm(const QString &alarmId);
    Q_INVOKABLE void dismissActiveAlarm();
    Q_INVOKABLE void snoozeActiveAlarm(int minutes = 5);
    Q_INVOKABLE void triggerTestAlarm();
    Q_INVOKABLE void previewAlarmSound(const QString &profileOverride = {});
    Q_INVOKABLE void updateStudentProfile(const QVariantMap &profile);
    Q_INVOKABLE void exportProfileSummary();

    // Study Sessions & Goals
    Q_INVOKABLE void logStudySession(const QString &courseId, int minutes);

    // SICSR, Moodle & Gmail Live Sync + AI Gist
    Q_INVOKABLE void fetchSicsrBatches();
    Q_INVOKABLE void toggleSicsrBatch(const QString &code);
    Q_INVOKABLE void syncSicsrTimetable(const QString &rangeOverride = {});
    Q_INVOKABLE int importSicsrEntries(const QVector<SicsrClient::MrbsEntry> &entries);
    Q_INVOKABLE int importSicsrCsv(const QString &csvText);
    Q_INVOKABLE int importMoodleScrapedJson(const QString &jsonStr);
    Q_INVOKABLE int importMoodleAttendanceJson(const QString &jsonStr);
    Q_INVOKABLE void requestMoodleAttendanceSync();
    Q_INVOKABLE QString extractPdfSnippet(const QString &path, int maxChars = 1400) const;
    Q_INVOKABLE QString extractPdfPageRange(const QString &path, int startPage, int pageCount = 2, int maxChars = 4000) const;
    Q_INVOKABLE int importGmailScrapedJson(const QString &jsonStr);
    Q_INVOKABLE void summarizeMailWithAi();
    Q_INVOKABLE void testAiConnection();
    Q_INVOKABLE void askBlu(const QString &question, const QString &courseId = {});
    Q_INVOKABLE void askBluWithContext(const QString &question, const QString &courseId,
                                       const QString &pdfPath, int pdfPage, const QString &noteId, const QString &editorText = {});
    Q_INVOKABLE void generateFlashcardsWithBlu(const QString &courseId, const QString &sourceTextOrNoteId,
                                               const QString &pdfPath = {}, int pdfPage = -1);
    Q_INVOKABLE QString saveBluResponseAsNote(const QString &courseId, const QString &title, const QString &markdownBody);
    Q_INVOKABLE void pickBluAttachment();
    Q_INVOKABLE bool addBluAttachment(const QString &pathOrUrl);
    Q_INVOKABLE bool removeBluAttachment(int index);
    Q_INVOKABLE void clearBluAttachments();
    Q_INVOKABLE void fetchContext7Docs(const QString &libraryName, const QString &query = {});
    Q_INVOKABLE void summarizeCourseworkWithBlu(const QString &courseId = {});
    Q_INVOKABLE void optimizeScheduleWithBlu();
    Q_INVOKABLE bool applyBluScheduleBlock(int index);
    struct ParsedSyllabusUnit {
        int unitNumber = 0;
        QString title;
        QString topics;
    };

    Q_INVOKABLE void pickBluStudyExportDir();
    Q_INVOKABLE QString exportStudyGuideFile(const QString &courseId,
                                             const QString &title,
                                             const QString &markdownBody,
                                             bool registerAsDocument = true);
    Q_INVOKABLE bool openLocalPath(const QString &path);
    Q_INVOKABLE int importPortalSyllabusJson(const QString &jsonStr,
                                             const QString &fallbackCourseId = {},
                                             bool silent = false);
    Q_INVOKABLE void extractSyllabusFromText(const QString &courseId,
                                             const QString &sourceLabel,
                                             const QString &rawText,
                                             bool allowAi = true,
                                             bool silent = false);
    Q_INVOKABLE void extractSyllabusFromMail(const QString &mailId,
                                             const QString &fallbackCourseId = {});
    static bool looksLikeSyllabusText(const QString &subjectOrTitle, const QString &bodyText);
    static QVector<ParsedSyllabusUnit> parseSyllabusUnitsDeterministic(const QString &rawText);

    Q_INVOKABLE int applyAllBluScheduleBlocks();
    Q_INVOKABLE void clearBluChat();
    Q_INVOKABLE QString formatClockTime(const QString &hhmm) const;
    Q_INVOKABLE QString convertMailToTask(const QString &mailId);
    Q_INVOKABLE bool dismissMailItem(const QString &mailId);
    Q_INVOKABLE void clearMailGist();

    Q_INVOKABLE int importIcsContent(const QString &icsText, const QString &defaultCourseId = {});
    Q_INVOKABLE bool importIcsFromFile(const QString &path, const QString &defaultCourseId = {});
    Q_INVOKABLE void pickAndImportIcs();
    Q_INVOKABLE void syncMoodleFeed();
    Q_INVOKABLE void testMoodleToken();
    Q_INVOKABLE void startGoogleOAuth();
    Q_INVOKABLE void disconnectGoogle();
    Q_INVOKABLE void syncMoodleOfficial();
    Q_INVOKABLE void syncGoogleClassroom();
    Q_INVOKABLE void syncGoogleCalendar();
    Q_INVOKABLE void syncGoogleDrive();
    Q_INVOKABLE void syncGmail();

    Q_INVOKABLE bool exportDataToFile(const QString &path) const;
    Q_INVOKABLE void pickAndExportData();
    Q_INVOKABLE bool importDataFromFile(const QString &path);
    Q_INVOKABLE void pickAndImportData();

    Q_INVOKABLE bool openExternalUrl(const QString &url);
    Q_INVOKABLE bool mailInstructor(const QString &courseId);
    Q_INVOKABLE void loadSampleSemester();
    Q_INVOKABLE void clearAllData();

    Q_INVOKABLE void startPauseFocus();
    Q_INVOKABLE void resetFocus();
    Q_INVOKABLE void startBreakPhase();
    Q_INVOKABLE void skipBreakPhase();
    Q_INVOKABLE void setFocusMinutes(int minutes);
    Q_INVOKABLE void setFocusCourseId(const QString &courseId);
    Q_INVOKABLE void setFocusTaskId(const QString &taskId);
    Q_INVOKABLE void startFocusForCourse(const QString &courseId, int minutes = -1, const QString &taskId = {});
    Q_INVOKABLE void cycleFocusCourse();

    Q_INVOKABLE int checkAndNotify(int leadMinutesOverride = -1, bool headless = false);
    Q_INVOKABLE bool sendTestNotification();
    Q_INVOKABLE void refreshTranslations();

    QJsonObject exportSnapshot(bool includeSecrets = true) const;
    bool loadFromDisk();
    bool validateDataFile(QStringList *warnings, QString *error) const;

signals:
    void attendancePreviewChanged();
    void bluStudyRequested(const QString &courseId);
    void bluDraftReady(const QString &courseId);
    void dataChanged();
    void settingsChanged();
    void focusChanged();
    void alarmChanged();
    void alarmTakeoverRequested(bool active);
    void historyChanged();
    void busyChanged();
    void bluChanged();
    void moodleAttendanceSyncRequested();
    void feedbackChanged();
    void openPdfRequested(const QString &filePath, const QString &title, const QString &courseId);
    void openPortalRequested(const QString &url, const QString &portalKey);
    void openStudyNoteRequested(const QString &noteId,
                                const QString &courseId,
                                const QString &title,
                                const QString &externalFilePath,
                                bool switchView);
    void syllabusImported(const QString &courseId, const QString &courseCode,
                          int addedCount, int updatedCount, const QString &sourceLabel);
    void syllabusExtractionSkipped(const QString &reason, const QString &sourceLabel);

private:
    struct Course {
        QString id;
        QString code;
        QString name;
        QString instructor;
        QString instructorEmail;
        QString room;
        QString color;
        double credits = 3.0;
        int attended = 0;
        int totalClasses = 0;
        int minAttendance = 75;
        double gradePercent = -1.0;
        QString moodleCourseUrl;
        double lmsAttendancePercent = -1.0;
        QString lmsSyncIso;
        QString semester;
        bool selected = false;
        QVariantMap attendanceSnapshot;
    };

    struct Slot {
        QString id;
        QString courseId;
        int dayOfWeek = 1;
        QString startTime;
        QString endTime;
        QString room;
        QString kind;
        QString lastMarkedDate;
        QString lastMarkedStatus;
        QString dateIso; // empty = recurring weekly; YYYY-MM-DD = dated study/one-off block
    };

    struct Task {
        QString id;
        QString courseId;
        QString title;
        QString kind;
        QString dueIso;
        bool completed = false;
        QString url;
        QString notes;
        QString uid;
    };

    struct Document {
        QString id;
        QString courseId;
        QString title;
        QString pathOrUrl;
        QString kind;
        QString folder;
        QString examTerm;
        QString addedIso;
    };

    struct Note {
        QString id;
        QString courseId;
        QString title;
        QString body;
        QString updatedIso;
        bool pinned = false;
    };

    struct SyllabusUnit {
        QString id;
        QString courseId;
        QString title;
        QString topics;
        QString status = "todo"; // "todo", "doing", "done"
        int order = 0;
    };

    struct Flashcard {
        QString id;
        QString courseId;
        QString front;
        QString back;
        QString sourceNoteId;
        int confidence = 0; // 0=new, 1=hard, 2=good, 3=mastered
        QString nextReviewDate;
        int reviewCount = 0;
        double easeFactor = 2.5;
        int intervalDays = 0;
        int lapses = 0;
    };

    struct StudySession {
        QString id;
        QString courseId;
        QString dateIso;
        int minutes = 0;
        QString completedAtIso;
        QString taskId;
    };

    struct AssessmentItem {
        QString id;
        QString courseId;
        QString title;
        double earned = 0.0;
        double maxScore = 100.0;
        double weight = 0.0;
        QString dateIso;
    };

    struct Alarm {
        QString id;
        QString title;
        QString timeHHMM;
        QString repeat = "daily"; // "daily", "weekdays", "once"
        QString courseId;
        bool enabled = true;
        bool sound = true;
        QString lastFiredDate;
        QString snoozedUntilIso;
        QString scheduledAtIso;
    };

    struct MailItem {
        QString id;
        QString sender;
        QString subject;
        QString snippet;
        QString body;
        QString dateLabel;
        QString threadUrl;
        QString category = "GENERAL"; // EXAM, DEADLINE, FACULTY, PLACEMENT, NOTICE, GENERAL
        QString summary;
        QString actionDateIso;
        bool unread = false;
        bool convertedToTask = false;
        bool dismissed = false;
        bool syllabusExtracted = false;
    };

    enum class BluIntent { Chat, StudyGuide, ExternalStudyFile };

    void askBluWithSelectedSources(const QString &question, const QString &courseId, const QString &sources);
    struct BluRequestAnalysis {
        QString selectedSources;
        BluIntent intent = BluIntent::Chat;
        QString resolvedCourseId;
        QString topicHint;
        bool wantsExternalFile = false;
    };

    static bool attendanceCountsKnown(const Course &c);
    static double attendancePercent(const Course &c);
    static int attendanceSkip(const Course &c);
    static int attendanceNeed(const Course &c);
    static int attendanceAttended(const Course &c);
    static int attendanceTotal(const Course &c);
    void createBluDraft(const QString &kind, const QString &courseId, const QString &title,
                        const QString &body, bool external = false);
    void pushUndoSnapshot();
    void restoreSnapshot(const QJsonObject &obj);
    QString saveNoteAndConsumeDraft(const QString &noteId, const QString &courseId, const QString &title,
                                    const QString &body, const QString &draftId);
    bool commitMutation();
    bool saveToDisk() const;
    bool failPersistence(const QString &message) const;
    void rebuildDerivedState();
    void syncNoteFlashcards(const Note &note);
    void triggerAlarmOverlay(const QString &id, const QString &title, const QString &subtitle,
                             const QString &kind, bool playSound);
    void stopAlarmLoop();
    void applyHeuristicMailGist();
    void postAiPrompt(const QString &systemPrompt,
                      const QString &userPrompt,
                      bool jsonMode,
                      double temperature,
                      int timeoutMs,
                      std::function<void(const QString &text, const QString &error)> callback,
                      const QVariantList &imageParts = {});
    void finishAskBlu(const QString &question,
                      const BluRequestAnalysis &analysis,
                      const QString &context7Snippet,
                      const QVariantList &attachmentsSnapshot);
    BluRequestAnalysis analyzeBluRequest(const QString &question, const QString &explicitCourseId) const;
    void deliverOfflineStudyGuide(const BluRequestAnalysis &analysis,
                                  const QString &question,
                                  const QVariantList &attachmentsSnapshot);
    QString resolveCourseIdForSyllabus(const QString &courseHint,
                                       const QString &pageUrl,
                                       const QString &text,
                                       const QString &fallbackCourseId,
                                       bool silent) const;
    void extractSyllabusWithAi(const QString &courseId,
                               const QString &sourceLabel,
                               const QString &rawText,
                               const QString &contentHash,
                               bool silent);
    int mergeExtractedSyllabusUnits(const QString &courseId,
                                    const QVector<ParsedSyllabusUnit> &units,
                                    const QString &sourceLabel,
                                    bool silent);
    void autoScanMailItemsForSyllabus();
    QJsonObject buildBluContextObject(const QString &courseIdFilter = {}) const;
    void applyOfflineCourseworkSummary(const QString &courseIdFilter = {});
    void applyOfflineScheduleOptimizer();
    void sanitizeAiModel();
    static QString extractAiErrorDetail(const QString &networkErr, const QByteArray &rawBody);
    QString effectiveAiApiKey() const;
    void setStatus(const QString &message);
    void setError(const QString &message);
    void googleApiGet(const QUrl &url, std::function<void(QJsonObject, QString)> callback);
    void googleApiGetAll(const QUrl &url, const QString &arrayKey,
                         std::function<void(QJsonObject, QString)> callback,
                         int maxItems = 0);
    bool dispatchNotification(const QString &title, const QString &body, const QString &urgency = "normal");
    QString matchCourseIdForText(const QString &text, const QString &fallbackId) const;
    const Course *findCourse(const QString &id) const;
    Course *findCourseMutable(const QString &id);
    static QString makeId();
    static int safeSkipCount(int attended, int total, int minPct);
    static int mustAttendCount(int attended, int total, int minPct);

    std::unique_ptr<CredentialStore> m_ownedCredentials;
    CredentialStore *m_credentials = nullptr;
    bool m_allowEnvironmentCredentials = true;
    QVariantMap m_connectionStates;
    QString m_activeSyncSource;
    int m_syncItemCount = -1;
    void beginConnectionSync(const QString &source);
    void finishConnectionSync(const QString &message, bool success);
    QString m_dataDir;
    mutable QByteArray m_savedDataDigest;
    mutable QJsonObject m_savedSnapshot;
    mutable QString m_persistenceError;
    bool m_profileReadOnly = false;
    QVariantList m_attendancePreview;
    QString m_attendancePreviewSource;
    QString m_attendanceImportStatus;
    QJsonObject m_attendanceMappings;
    double m_bluPaneRatio = 0.4;
    QString m_bluActiveCourseId;
    QVariantList m_bluDrafts;
    QString m_bluConnectionError;
    FilePicker *m_picker = nullptr;
    QString m_notifyBinary;
    AlarmPlayer m_alarmPlayer;
    QDateTime m_testNow;

    QVector<Course> m_courses;
    QVector<Slot> m_slots;
    QVector<Task> m_tasks;
    QVector<Document> m_documents;
    QVector<Note> m_notes;
    QVector<SyllabusUnit> m_syllabusUnits;
    QVector<Flashcard> m_flashcards;
    QVector<StudySession> m_studySessions;
    QVector<Alarm> m_alarms;
    QVector<MailItem> m_mailItems;
    QVector<AssessmentItem> m_assessments;

    QString m_moodleUrl;
    QString m_moodleSiteUrl;
    QString m_moodleToken;
    QString m_moodleAuthStatus = "Not connected";
    QString m_googleClientId;
    QString m_googleClientSecret;
    QString m_googleRefreshToken;
    QString m_googleAccessToken;
    QDateTime m_googleAccessTokenExpiry;
    QString m_googleAuthStatus = "Not connected";
    QString m_googleOAuthState;
    QString m_googleOAuthVerifier;
    QTcpServer m_googleOAuthServer;
    QTimer m_googleOAuthTimeout;
    QString m_moodleFeedUrl;
    QString m_mailUrl = "https://mail.google.com/mail/u/0/#inbox";
    QString m_classroomUrl = "https://classroom.google.com";
    QString m_driveUrl = "https://drive.google.com";
    QString m_docsUrl = "https://docs.google.com";
    QString m_semesterName;
    int m_notifyLeadMinutes = 10;
    bool m_notificationsEnabled = true;
    bool m_alarmSoundEnabled = true;
    bool m_alarmTakeoverEnabled = true;
    bool m_monochromeMode = true;
    int m_dailyStudyGoalMinutes = 120;
    QString m_goalReminderTime = "20:00";
    QStringList m_sicsrBatches;
    QString m_sicsrSyncRange = "latest";
    QVariantList m_sicsrAvailableBatches;
    QString m_aiProvider = "gemini";
    QString m_aiApiKey;
    QJsonObject m_pendingLegacySecrets;
    QString m_aiEndpoint;
    QString m_aiModel;
    QString m_aiSummaryStyle = "action";
    QString m_uiDensity = "balanced";
    bool m_use24HourClock = true;
    int m_defaultMinAttendance = 75;
    int m_defaultFocusMinutes = 25;
    int m_alarmLoopMs = 2400;
    bool m_quietHoursEnabled = false;
    QString m_quietHoursStart = "23:00";
    QString m_quietHoursEnd = "07:00";
    QString m_alarmSoundProfile = "chime";
    int m_alarmVolumePercent = 85;
    QString m_windowPreset = "balanced";
    bool m_compactSidebar = false;
    bool m_showShortcutHints = true;
    int m_attendanceWarnMargin = 5;
    int m_focusBreakMinutes = 5;
    QString m_bluPersonality = "humble_sassy";
    bool m_bluCavemanMode = false;
    bool m_bluContext7Enabled = false;
    double m_aiTemperature = 0.3;
    int m_bluMaxPdfPages = 6;
    int m_defaultSnoozeMinutes = 5;
    QVariantMap m_studentProfile;
    QString m_mailDigest;
    QString m_mailLastSyncedIso;
    QString m_mailLastSyncedLabel;
    int m_unreadMailCount = 0;

    QVariantList m_coursesList;
    QVariantList m_slotsList;
    QVariantList m_todaySlotsList;
    QVariantList m_tasksList;
    QVariantList m_documentsList;
    QVariantList m_notesList;
    QVariantList m_syllabusList;
    QVariantList m_flashcardsList;
    QVariantList m_alarmsList;
    QVariantList m_assessmentsList;
    QVariantList m_mailItemsList;
    QVariantList m_weeklyStudyStats;
    QVariantList m_courseStudyStats;

    QString m_nextClassSummary;
    QString m_nextClassCountdown;
    QString m_nextSlotId;
    QString m_nextAlarmSummary;
    double m_overallAttendance = 100.0;
    double m_overallSyllabusPercent = 0.0;
    int m_pendingTaskCount = 0;
    int m_overdueCount = 0;
    double m_weightedAverage = -1.0;
    int m_dueFlashcardCount = 0;
    int m_masteredFlashcardCount = 0;
    int m_studyStreakDays = 0;

    bool m_focusRunning = false;
    int m_focusDurationMinutes = 25;
    int m_focusSecondsLeft = 25 * 60;
    QString m_focusCourseId;
    QString m_focusDate;
    int m_focusMinutesToday = 0;
    QString m_focusPhase = "work";
    int m_focusCyclesToday = 0;
    QString m_focusTaskId;
    QTimer m_focusTimer;

    QVariantMap m_activeAlarm;
    QTimer m_refreshTimer;
    QTimer m_alarmChimeTimer;
    QSet<QString> m_notifiedKeys;
    QString m_notifiedKeysDate;

    QVector<QJsonObject> m_undoStack;
    QVector<QJsonObject> m_redoStack;
    bool m_busy = false;
    bool m_syllabusBusy = false;
    bool m_aiBusy = false;
    bool m_bluBusy = false;
    QString m_bluStudyExportDir;
    bool m_bluAutoGuideToStudy = true;
    QSet<QString> m_syllabusProcessedHashes;
    QString m_bluMood = "idle";
    QString m_bluSummary;
    QString m_bluLastOptimizedIso;
    QString m_lmsAttendanceLastSyncedIso;
    QVariantList m_bluMessages;
    QVariantList m_bluAttachments;
    QString m_bluLastContext7Lib;
    QString m_bluLastContext7LibraryName;
    QString m_bluLastContext7Query;
    QString m_bluContext7Snippet;
    QVariantList m_bluSchedulePlan;
    QString m_statusMessage;
    QString m_errorMessage;
    QNetworkAccessManager m_network;
};
