#include "backend.h"

#include "filepicker.h"

#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QCryptographicHash>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPdfDocument>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QLockFile>
#include <QStandardPaths>
#include <QTcpSocket>
#include <QTime>
#include <QUrl>
#include <QUrlQuery>
#include <QUuid>
#include <QRandomGenerator>
#include <algorithm>
#include <cmath>

namespace {
constexpr int kMaxUndoSnapshots = 50;
constexpr int kProfileSchemaVersion = 3;

QByteArray profileDigest(const QByteArray &bytes) {
    return QCryptographicHash::hash(bytes, QCryptographicHash::Sha256);
}

bool writeAtomicJson(const QString &path, const QJsonObject &obj, QString *error) {
    QFileInfo info(path);
    QDir().mkpath(info.absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        if (error)
            *error = file.errorString();
        return false;
    }
    const QByteArray bytes = QJsonDocument(obj).toJson(QJsonDocument::Indented);
    if (file.write(bytes) != bytes.size() || !file.commit()) {
        if (error)
            *error = file.errorString();
        return false;
    }
    return true;
}

QDateTime parseDueIso(const QString &iso) {
    if (iso.isEmpty())
        return {};
    if (iso.size() == 10) {
        const QDate d = QDate::fromString(iso, Qt::ISODate);
        return d.isValid() ? QDateTime(d, QTime(23, 59)) : QDateTime();
    }
    return QDateTime::fromString(iso, Qt::ISODate);
}

QDateTime parseIcsDateTime(const QString &raw) {
    QString clean = raw.trimmed();
    const bool utc = clean.endsWith('Z');
    if (utc)
        clean.chop(1);
    if (clean.size() == 8) {
        const QDate d = QDate::fromString(clean, "yyyyMMdd");
        return d.isValid() ? QDateTime(d, QTime(23, 59)) : QDateTime();
    }
    QDateTime dt = QDateTime::fromString(clean, "yyyyMMdd'T'HHmmss");
    if (!dt.isValid())
        dt = QDateTime::fromString(clean, "yyyyMMdd'T'HHmm");
    if (!dt.isValid())
        return {};
    if (utc) {
        dt.setTimeZone(QTimeZone::utc());
        return dt.toLocalTime();
    }
    return dt;
}

QString unescapeIcsText(QString text) {
    text.replace("\\n", "\n");
    text.replace("\\,", ",");
    text.replace("\\;", ";");
    text.replace("\\\\", "\\");
    return text.trimmed();
}

bool isAllowedExternalScheme(const QUrl &url) {
    const QString scheme = url.scheme().toLower();
    return scheme == "http" || scheme == "https" || scheme == "mailto";
}

QString randomUrlSafe(int size) {
    QByteArray bytes(size, Qt::Uninitialized);
    for (char &byte : bytes)
        byte = static_cast<char>(QRandomGenerator::system()->generate() & 0xff);
    return QString::fromLatin1(bytes.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
}

QString pickCoursePaletteColor(int index) {
    static const QStringList palette = {
        "#60A5FA", "#34D399", "#F472B6", "#FBBF24", "#A78BFA", "#38BDF8", "#FB7185", "#4ADE80"
    };
    return palette.at(index % palette.size());
}

QString defaultFolderForKind(const QString &kind) {
    const QString k = kind.trimmed().toLower();
    if (k.contains("paper") || k.contains("pyq") || k.contains("exam"))
        return "Past Papers";
    if (k.contains("syllabus"))
        return "Syllabus";
    if (k.contains("slide") || k.contains("lecture"))
        return "Slides";
    if (k.contains("link"))
        return "Links";
    return "General";
}

int parseUnitNumberToken(const QString &tok) {
    bool ok = false;
    const int n = tok.toInt(&ok);
    if (ok)
        return n;
    static const QHash<QString, int> roman = {
        {"I", 1}, {"II", 2}, {"III", 3}, {"IV", 4}, {"V", 5}, {"VI", 6},
        {"VII", 7}, {"VIII", 8}, {"IX", 9}, {"X", 10}, {"XI", 11}, {"XII", 12}
    };
    return roman.value(tok.trimmed().toUpper(), 0);
}

QString normalizeSyllabusFull(QString s) {
    s = s.toLower().replace(QRegularExpression("[^a-z0-9]+"), " ");
    return s.trimmed();
}

QString normalizeSyllabusCore(QString s) {
    s = s.toLower();
    s.remove(QRegularExpression(
        R"(^\s*(?:unit|module|mod|chapter|ch|week|section)?\s*[-–:.#]?\s*(?:\d{1,2}|[ivx]{1,4})\s*[:\-–.)]*\s*)"));
    s.replace(QRegularExpression("[^a-z0-9]+"), " ");
    return s.trimmed();
}

QString slugifyFileName(QString s) {
    s = s.trimmed().toLower();
    s.replace(QRegularExpression("[^a-z0-9]+"), "-");
    s.remove(QRegularExpression("^-+|-+$"));
    return s.isEmpty() ? QStringLiteral("study-guide") : s.left(56);
}

void computeSm2Step(double ease, int intervalDays, int reviewCount, int lapses,
                    int rating, const QDate &today,
                    double *outEase, int *outInterval, int *outConf,
                    int *outLapses, QDate *outDue) {
    // Ratings: 0=Again, 1=Hard, 2=Good, 3=Easy (with backward-compatible clamp)
    const int r = std::clamp(rating, 0, 3);
    double ef = std::max(1.3, ease > 0.0 ? ease : 2.5);
    int nextInt = 1;
    int nextConf = 2;
    int nextLapses = lapses;

    if (r == 0) {
        ef = std::max(1.3, ef - 0.2);
        nextInt = 0; // due again today
        nextConf = 1;
        ++nextLapses;
    } else if (r == 1) {
        ef = std::max(1.3, ef - 0.15);
        nextInt = intervalDays <= 0 ? 1 : std::max(1, static_cast<int>(std::round(intervalDays * 1.2)));
        nextConf = 2;
    } else if (r == 2) {
        if (reviewCount <= 0 || intervalDays <= 0)
            nextInt = 1;
        else if (intervalDays == 1)
            nextInt = 4;
        else
            nextInt = std::max(2, static_cast<int>(std::round(intervalDays * ef)));
        nextConf = nextInt >= 4 ? 3 : 2;
    } else {
        ef = std::min(3.2, ef + 0.15);
        if (reviewCount <= 0 || intervalDays <= 0)
            nextInt = 4;
        else
            nextInt = std::max(4, static_cast<int>(std::round(intervalDays * ef * 1.3)));
        nextConf = 3;
    }

    nextInt = std::min(180, nextInt);
    if (outEase) *outEase = ef;
    if (outInterval) *outInterval = nextInt;
    if (outConf) *outConf = nextConf;
    if (outLapses) *outLapses = nextLapses;
    if (outDue) *outDue = today.addDays(nextInt);
}
}  // namespace

Backend::Backend(const QString &dataDir, FilePicker *picker, const QString &notifyBinary,
                 QObject *parent, const QString &playBinary, CredentialStore *credentials)
    : QObject(parent),
      m_ownedCredentials(credentials ? nullptr : std::make_unique<SystemCredentialStore>()),
      m_credentials(credentials ? credentials : m_ownedCredentials.get()),
      m_allowEnvironmentCredentials(credentials == nullptr),
      m_dataDir(dataDir.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/sapphire" : dataDir),
      m_picker(picker),
      m_notifyBinary(notifyBinary.isEmpty() ? QStandardPaths::findExecutable("notify-send") : notifyBinary),
      m_alarmPlayer(m_dataDir, playBinary) {
    m_semesterName = tr("Current Semester");
    m_focusTimer.setInterval(1000);
    connect(&m_focusTimer, &QTimer::timeout, this, [this] {
        if (!m_focusRunning)
            return;
        if (m_focusSecondsLeft > 0) {
            --m_focusSecondsLeft;
            emit focusChanged();
        }
        if (m_focusSecondsLeft == 0) {
            m_focusRunning = false;
            m_focusTimer.stop();
            if (m_focusPhase == "break") {
                m_focusPhase = "work";
                m_focusSecondsLeft = m_focusDurationMinutes * 60;
                emit focusChanged();
                triggerAlarmOverlay("break-done",
                                    tr("Break complete"),
                                    tr("Ready for your next %1 min focus block.").arg(m_focusDurationMinutes),
                                    "focus",
                                    m_alarmSoundEnabled);
                setStatus(tr("Break finished."));
            } else {
                logStudySession(m_focusCourseId, m_focusDurationMinutes);
                ++m_focusCyclesToday;
                const Course *c = findCourse(m_focusCourseId);
                const QString label = c ? c->code : tr("Study block");
                if (m_focusBreakMinutes > 0) {
                    m_focusPhase = "break";
                    m_focusSecondsLeft = m_focusBreakMinutes * 60;
                } else {
                    m_focusPhase = "work";
                    m_focusSecondsLeft = m_focusDurationMinutes * 60;
                }
                emit focusChanged();
                triggerAlarmOverlay("focus-done",
                                    tr("Focus complete"),
                                    tr("%1 (%2 min) finished. Take a %3 min break.").arg(label).arg(m_focusDurationMinutes).arg(m_focusBreakMinutes),
                                    "focus",
                                    m_alarmSoundEnabled);
                setStatus(tr("Focus session complete."));
            }
        }
    });

    m_refreshTimer.setInterval(10 * 1000);
    connect(&m_refreshTimer, &QTimer::timeout, this, [this] {
        rebuildDerivedState();
        if (m_notificationsEnabled)
            checkAndNotify();
    });
    m_refreshTimer.start();

    m_alarmChimeTimer.setInterval(2400);
    connect(&m_alarmChimeTimer, &QTimer::timeout, this, [this] {
        const bool isTest = m_activeAlarm.value("id").toString() == "test-alarm";
        if (!hasActiveAlarm() || (!m_alarmSoundEnabled && !isTest)) {
            m_alarmChimeTimer.stop();
            return;
        }
        m_alarmPlayer.playChime();
    });

    m_googleOAuthTimeout.setSingleShot(true);
    connect(&m_googleOAuthTimeout, &QTimer::timeout, this, [this] {
        m_googleOAuthServer.close();
        m_googleOAuthState.clear();
        m_googleOAuthVerifier.clear();
        m_googleAuthStatus = tr("Google sign-in timed out. Try again.");
        emit settingsChanged();
    });

    m_aiApiKey = m_credentials->read(QStringLiteral("ai_api_key"));
    m_moodleToken = m_credentials->read(QStringLiteral("moodle_token"));
    m_googleClientSecret = m_credentials->read(QStringLiteral("google_client_secret"));
    m_googleRefreshToken = m_credentials->read(QStringLiteral("google_refresh_token"));
    m_moodleAuthStatus = m_moodleToken.isEmpty() ? tr("Not connected") : tr("Token saved in OS keyring; not tested");
    m_googleAuthStatus = googleConnected() ? tr("Connected") : tr("Not connected");
    m_moodleFeedUrl = m_credentials->read(QStringLiteral("moodle_feed_url"));
    loadFromDisk();
    m_savedSnapshot = exportSnapshot(false);
}

QString Backend::version() {
    return QStringLiteral("0.3.0");
}

QString Backend::buildVersion() const {
    return version() + QStringLiteral(" · " __DATE__ " " __TIME__);
}

QString Backend::dataFilePath() const {
    return m_dataDir + "/data.json";
}

void Backend::setCurrentDateTimeForTesting(const QDateTime &dt) {
    m_testNow = dt;
    rebuildDerivedState();
}

QDateTime Backend::now() const {
    return m_testNow.isValid() ? m_testNow : QDateTime::currentDateTime();
}

QString Backend::makeId() {
    return QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
}

int Backend::safeSkipCount(int attended, int total, int minPct) {
    if (total <= 0 || minPct <= 0)
        return 0;
    const double threshold = std::clamp(minPct, 1, 100) / 100.0;
    const double current = static_cast<double>(attended) / total;
    if (current + 1e-9 < threshold)
        return 0;
    return std::max(0, static_cast<int>(std::floor(attended / threshold - total + 1e-9)));
}

int Backend::mustAttendCount(int attended, int total, int minPct) {
    if (total <= 0 || minPct <= 0)
        return 0;
    const double threshold = std::clamp(minPct, 1, 100) / 100.0;
    const double current = static_cast<double>(attended) / total;
    if (current + 1e-9 >= threshold)
        return 0;
    if (minPct >= 100)
        return -1;
    return std::max(0, static_cast<int>(std::ceil((threshold * total - attended) / (1.0 - threshold) - 1e-9)));
}

const Backend::Course *Backend::findCourse(const QString &id) const {
    for (const auto &c : m_courses)
        if (c.id == id)
            return &c;
    return nullptr;
}

Backend::Course *Backend::findCourseMutable(const QString &id) {
    for (auto &c : m_courses)
        if (c.id == id)
            return &c;
    return nullptr;
}

void Backend::setStatus(const QString &message) {
    if (!m_persistenceError.isEmpty()) return;
    if (!m_busy && !m_activeSyncSource.isEmpty()) finishConnectionSync(message, true);
    m_errorMessage.clear();
    m_statusMessage = message;
    emit feedbackChanged();
}

void Backend::setError(const QString &message) {
    if (!m_busy && !m_activeSyncSource.isEmpty()) finishConnectionSync(message, false);
    m_statusMessage.clear();
    m_errorMessage = message;
    emit feedbackChanged();
}

void Backend::clearFeedback() {
    if (m_statusMessage.isEmpty() && m_errorMessage.isEmpty())
        return;
    m_statusMessage.clear();
    m_errorMessage.clear();
    emit feedbackChanged();
}

void Backend::setMoodleUrl(const QString &url) {
    if (m_moodleUrl == url.trimmed())
        return;
    m_moodleUrl = url.trimmed();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setMoodleSiteUrl(const QString &url) {
    QString value = url.trimmed();
    while (value.endsWith('/')) value.chop(1);
    const QUrl parsed(value);
    if (!value.isEmpty() && (!parsed.isValid() || parsed.scheme() != QStringLiteral("https") || parsed.host().isEmpty())) {
        m_moodleAuthStatus = tr("Use a valid HTTPS Moodle site URL.");
        emit settingsChanged();
        return;
    }
    if (m_moodleSiteUrl == value) return;
    m_moodleSiteUrl = value;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setMoodleToken(const QString &token) {
    const QString value = token.trimmed();
    if (m_moodleToken == value) return;
    if (!value.isEmpty()) {
        QString error;
        if (!m_credentials->write(QStringLiteral("moodle_token"), value, &error)) {
            m_moodleAuthStatus = tr("Could not save token to the OS keyring: %1").arg(error);
            emit settingsChanged();
            return;
        }
    } else if (!m_moodleToken.isEmpty() && !m_credentials->remove(QStringLiteral("moodle_token"))) {
        m_moodleAuthStatus = tr("Could not remove the Moodle token from the OS keyring.");
        emit settingsChanged();
        return;
    }
    m_moodleToken = value;
    m_pendingLegacySecrets.remove(QStringLiteral("moodleToken"));
    m_moodleAuthStatus = value.isEmpty() ? tr("Not connected") : tr("Token saved in OS keyring; not tested");
    saveToDisk();
    emit settingsChanged();
}

void Backend::setGoogleClientId(const QString &clientId) {
    const QString value = clientId.trimmed();
    if (m_googleClientId == value) return;
    m_googleClientId = value;
    m_googleAccessToken.clear();
    m_googleAccessTokenExpiry = {};
    saveToDisk();
    emit settingsChanged();
}

void Backend::setGoogleClientSecret(const QString &secret) {
    const QString value = secret.trimmed();
    if (m_googleClientSecret == value) return;
    m_googleAccessToken.clear();
    m_googleAccessTokenExpiry = {};
    if (!value.isEmpty()) {
        QString error;
        if (!m_credentials->write(QStringLiteral("google_client_secret"), value, &error)) {
            m_googleAuthStatus = tr("Could not save OAuth secret to the OS keyring: %1").arg(error);
            emit settingsChanged();
            return;
        }
    } else if (!m_googleClientSecret.isEmpty() && !m_credentials->remove(QStringLiteral("google_client_secret"))) {
        m_googleAuthStatus = tr("Could not remove the Google client secret from the OS keyring.");
        emit settingsChanged();
        return;
    }
    m_googleClientSecret = value;
    m_pendingLegacySecrets.remove(QStringLiteral("googleClientSecret"));
    m_googleAuthStatus = googleConnected() ? tr("Connected") : tr("OAuth client saved; not connected");
    saveToDisk();
    emit settingsChanged();
}

void Backend::setMoodleFeedUrl(const QString &url) {
    const QString value = url.trimmed();
    if (value == m_moodleFeedUrl) return;
    const QUrl parsed(value);
    if (!value.isEmpty() && (parsed.scheme() != "https" || parsed.host().isEmpty())) {
        setError(tr("Use an HTTPS calendar feed URL.")); return;
    }
    QString error;
    if (!value.isEmpty() ? !m_credentials->write("moodle_feed_url", value, &error)
                        : (!m_moodleFeedUrl.isEmpty() && !m_credentials->remove("moodle_feed_url", &error))) {
        setError(tr("Calendar feed could not be saved in the keyring: %1").arg(error)); return;
    }
    m_moodleFeedUrl = value;
    m_pendingLegacySecrets.remove("moodleFeedUrl");
    saveToDisk(); emit settingsChanged();
}

void Backend::setMailUrl(const QString &url) {
    if (m_mailUrl == url.trimmed())
        return;
    m_mailUrl = url.trimmed();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setClassroomUrl(const QString &url) {
    if (m_classroomUrl == url.trimmed())
        return;
    m_classroomUrl = url.trimmed();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setDriveUrl(const QString &url) {
    if (m_driveUrl == url.trimmed())
        return;
    m_driveUrl = url.trimmed();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setDocsUrl(const QString &url) {
    if (m_docsUrl == url.trimmed())
        return;
    m_docsUrl = url.trimmed();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setSemesterName(const QString &name) {
    const QString cleaned = name.trimmed().isEmpty() ? tr("Current Semester") : name.trimmed();
    if (m_semesterName == cleaned)
        return;
    m_semesterName = cleaned;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setNotifyLeadMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 1, 120);
    if (m_notifyLeadMinutes == clamped)
        return;
    m_notifyLeadMinutes = clamped;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setNotificationsEnabled(bool enabled) {
    if (m_notificationsEnabled == enabled)
        return;
    m_notificationsEnabled = enabled;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAlarmSoundEnabled(bool enabled) {
    if (m_alarmSoundEnabled == enabled)
        return;
    m_alarmSoundEnabled = enabled;
    if (!enabled)
        m_alarmChimeTimer.stop();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAlarmTakeoverEnabled(bool enabled) {
    if (m_alarmTakeoverEnabled == enabled)
        return;
    m_alarmTakeoverEnabled = enabled;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setMonochromeMode(bool mono) {
    if (m_monochromeMode == mono)
        return;
    m_monochromeMode = mono;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setDailyStudyGoalMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 15, 720);
    if (m_dailyStudyGoalMinutes == clamped)
        return;
    m_dailyStudyGoalMinutes = clamped;
    saveToDisk();
    emit settingsChanged();
    emit dataChanged();
}

void Backend::setGoalReminderTime(const QString &hhmm) {
    const QString cleaned = hhmm.trimmed();
    if (m_goalReminderTime == cleaned)
        return;
    m_goalReminderTime = cleaned;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setSicsrBatches(const QStringList &batches) {
    if (m_sicsrBatches == batches)
        return;
    m_sicsrBatches = batches;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setSicsrSyncRange(const QString &range) {
    const QString r = (range == "week" || range == "semester" || range == "latest") ? range : "latest";
    if (m_sicsrSyncRange == r)
        return;
    m_sicsrSyncRange = r;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAiProvider(const QString &provider) {
    const QString p = (provider.trimmed().toLower() == "openai") ? "openai" : "gemini";
    if (m_aiProvider == p)
        return;
    m_aiProvider = p;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAiApiKey(const QString &key) {
    const QString k = key.trimmed();
    if (m_aiApiKey == k)
        return;
    if (!k.isEmpty()) {
        QString error;
        if (!m_credentials->write(QStringLiteral("ai_api_key"), k, &error)) {
            setError(tr("Could not save the AI key to the OS keyring: %1").arg(error));
            emit settingsChanged();
            return;
        }
    } else if (!m_aiApiKey.isEmpty() && !m_credentials->remove(QStringLiteral("ai_api_key"))) {
        setError(tr("Could not remove the AI key from the OS keyring."));
        return;
    }
    m_aiApiKey = k;
    m_bluConnectionError.clear(); emit bluChanged();
    m_pendingLegacySecrets.remove(QStringLiteral("aiApiKey"));
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAiEndpoint(const QString &endpoint) {
    const QString e = endpoint.trimmed();
    if (m_aiEndpoint == e)
        return;
    m_aiEndpoint = e;
    m_bluConnectionError.clear(); emit bluChanged();
    saveToDisk();
    emit settingsChanged();
}

void Backend::sanitizeAiModel() {
    if (m_aiModel.contains(' ') || m_aiModel.contains('\t'))
        m_aiModel.clear();
}

void Backend::setAiModel(const QString &model) {
    QString m = model.trimmed();
    if (m.contains(' '))
        m = (m_aiProvider == "openai") ? QStringLiteral("gpt-4o-mini") : QStringLiteral("gemini-2.5-flash");
    if (m_aiModel == m)
        return;
    m_aiModel = m;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAiSummaryStyle(const QString &style) {
    const QString s = (style == "terse" || style == "detailed") ? style : "action";
    if (m_aiSummaryStyle == s)
        return;
    m_aiSummaryStyle = s;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setUiDensity(const QString &density) {
    const QString d = (density == "compact" || density == "spacious") ? density : "balanced";
    if (m_uiDensity == d)
        return;
    m_uiDensity = d;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setUse24HourClock(bool use24) {
    if (m_use24HourClock == use24)
        return;
    m_use24HourClock = use24;
    saveToDisk();
    emit settingsChanged();
    rebuildDerivedState();
}

void Backend::setDefaultMinAttendance(int pct) {
    const int c = std::clamp(pct, 50, 95);
    if (m_defaultMinAttendance == c)
        return;
    m_defaultMinAttendance = c;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setDefaultFocusMinutes(int mins) {
    const int c = std::clamp(mins, 5, 120);
    if (m_defaultFocusMinutes == c)
        return;
    m_defaultFocusMinutes = c;
    if (!m_focusRunning) {
        m_focusDurationMinutes = c;
        m_focusSecondsLeft = c * 60;
        emit focusChanged();
    }
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAlarmLoopMs(int ms) {
    const int c = std::clamp(ms, 1500, 6000);
    if (m_alarmLoopMs == c)
        return;
    m_alarmLoopMs = c;
    m_alarmChimeTimer.setInterval(c);
    saveToDisk();
    emit settingsChanged();
}

void Backend::setQuietHoursEnabled(bool enabled) {
    if (m_quietHoursEnabled == enabled)
        return;
    m_quietHoursEnabled = enabled;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setQuietHoursStart(const QString &hhmm) {
    const QString cleaned = hhmm.trimmed();
    if (m_quietHoursStart == cleaned)
        return;
    m_quietHoursStart = cleaned;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setQuietHoursEnd(const QString &hhmm) {
    const QString cleaned = hhmm.trimmed();
    if (m_quietHoursEnd == cleaned)
        return;
    m_quietHoursEnd = cleaned;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAlarmSoundProfile(const QString &profile) {
    const QString p = AlarmPlayer::availableProfiles().contains(profile) ? profile : QStringLiteral("chime");
    if (m_alarmSoundProfile == p)
        return;
    m_alarmSoundProfile = p;
    m_alarmPlayer.setSoundProfile(p);
    m_alarmPlayer.ensureChimeFile(true);
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAlarmVolumePercent(int pct) {
    const int c = std::clamp(pct, 20, 100);
    if (m_alarmVolumePercent == c)
        return;
    m_alarmVolumePercent = c;
    m_alarmPlayer.setVolume(c / 100.0);
    m_alarmPlayer.ensureChimeFile(true);
    saveToDisk();
    emit settingsChanged();
}

int Backend::totalStudyMinutes() const {
    int sum = 0;
    for (const auto &ss : m_studySessions)
        sum += ss.minutes;
    return sum;
}

double Backend::totalCredits() const {
    double sum = 0.0;
    for (const auto &c : m_courses)
        sum += c.credits;
    return sum;
}

void Backend::previewAlarmSound(const QString &profileOverride) {
    if (!profileOverride.isEmpty())
        setAlarmSoundProfile(profileOverride);
    m_alarmPlayer.setSoundProfile(m_alarmSoundProfile);
    m_alarmPlayer.setVolume(m_alarmVolumePercent / 100.0);
    m_alarmPlayer.ensureChimeFile(true);
    if (!m_alarmPlayer.playChime())
        setStatus(tr("Audio player (pw-play / paplay) unavailable in this environment."));
    else
        setStatus(tr("Previewing %1 alarm sound.").arg(m_alarmSoundProfile.toUpper()));
}

void Backend::setWindowPreset(const QString &preset) {
    const QString p = (preset == "compact" || preset == "wide") ? preset : QStringLiteral("balanced");
    if (m_windowPreset == p)
        return;
    m_windowPreset = p;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setCompactSidebar(bool compact) {
    if (m_compactSidebar == compact)
        return;
    m_compactSidebar = compact;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setShowShortcutHints(bool show) {
    if (m_showShortcutHints == show)
        return;
    m_showShortcutHints = show;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAttendanceWarnMargin(int pct) {
    const int c = std::clamp(pct, 0, 15);
    if (m_attendanceWarnMargin == c)
        return;
    m_attendanceWarnMargin = c;
    rebuildDerivedState();
    saveToDisk();
    emit settingsChanged();
}

void Backend::setFocusBreakMinutes(int mins) {
    const int c = std::clamp(mins, 5, 30);
    if (m_focusBreakMinutes == c)
        return;
    m_focusBreakMinutes = c;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setBluPersonality(const QString &tone) {
    const QString t = (tone == "socratic" || tone == "strict" || tone == "coach") ? tone : QStringLiteral("humble_sassy");
    if (m_bluPersonality == t)
        return;
    m_bluPersonality = t;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setBluCavemanMode(bool on) {
    if (m_bluCavemanMode == on)
        return;
    m_bluCavemanMode = on;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setBluContext7Enabled(bool on) {
    if (m_bluContext7Enabled == on)
        return;
    m_bluContext7Enabled = on;
    if (!on) {
        m_bluLastContext7Lib.clear();
        m_bluLastContext7LibraryName.clear();
        m_bluLastContext7Query.clear();
        m_bluContext7Snippet.clear();
        emit bluChanged();
    }
    saveToDisk();
    emit settingsChanged();
}

void Backend::setAiTemperature(double temp) {
    const double t = std::clamp(temp, 0.0, 0.9);
    if (std::abs(m_aiTemperature - t) < 0.01)
        return;
    m_aiTemperature = t;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setBluMaxPdfPages(int pages) {
    const int p = std::clamp(pages, 2, 12);
    if (m_bluMaxPdfPages == p)
        return;
    m_bluMaxPdfPages = p;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setDefaultSnoozeMinutes(int mins) {
    const int m = (mins == 10 || mins == 15) ? mins : 5;
    if (m_defaultSnoozeMinutes == m)
        return;
    m_defaultSnoozeMinutes = m;
    saveToDisk();
    emit settingsChanged();
}

QString Backend::bluStudyExportDir() const {
    if (!m_bluStudyExportDir.trimmed().isEmpty())
        return m_bluStudyExportDir.trimmed();
    const QString docs = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    return (docs.isEmpty() ? (QDir::homePath() + QStringLiteral("/Documents")) : docs) + QStringLiteral("/Sapphire");
}

void Backend::setBluStudyExportDir(const QString &dir) {
    const QString cleaned = dir.trimmed();
    if (m_bluStudyExportDir == cleaned)
        return;
    m_bluStudyExportDir = cleaned;
    saveToDisk();
    emit settingsChanged();
}

void Backend::setBluAutoGuideToStudy(bool on) {
    if (m_bluAutoGuideToStudy == on)
        return;
    m_bluAutoGuideToStudy = on;
    saveToDisk();
    emit settingsChanged();
}

void Backend::pickBluStudyExportDir() {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFolder(tr("Choose Folder for Blu External Study Guides (.md)"),
                         [this](const QString &path, const QString &err) {
                             if (!err.isEmpty()) {
                                 setError(err);
                                 return;
                             }
                             if (!path.isEmpty()) {
                                 setBluStudyExportDir(path);
                                 setStatus(tr("Study guides folder set to %1.").arg(path));
                             }
                         });
}

bool Backend::openLocalPath(const QString &path) {
    const QString cleaned = path.trimmed();
    if (cleaned.isEmpty() || !QFileInfo::exists(cleaned)) {
        setError(tr("Path does not exist: %1").arg(cleaned));
        return false;
    }
    return QDesktopServices::openUrl(QUrl::fromLocalFile(cleaned));
}

QString Backend::exportStudyGuideFile(const QString &courseId,
                                      const QString &title,
                                      const QString &markdownBody,
                                      bool registerAsDocument) {
    const QString cleanBody = markdownBody.trimmed();
    if (cleanBody.isEmpty())
        return {};

    const Course *course = findCourse(courseId);
    const QString codePrefix = course ? slugifyFileName(course->code) : QStringLiteral("general");
    const QString cleanTitle = title.trimmed().isEmpty()
                                   ? tr("Blu Study Guide %1").arg(now().toString("yyyy-MM-dd"))
                                   : title.trimmed();
    const QString dirPath = bluStudyExportDir();
    QDir().mkpath(dirPath);

    const QString baseName = codePrefix + QStringLiteral("-") + slugifyFileName(cleanTitle);
    QString outPath = dirPath + QStringLiteral("/") + baseName + QStringLiteral(".md");
    int suffix = 2;
    while (QFileInfo::exists(outPath) && suffix <= 20) {
        outPath = dirPath + QStringLiteral("/") + baseName + QStringLiteral("-%1.md").arg(suffix++);
    }

    QString content = QStringLiteral("# %1\n\n").arg(cleanTitle);
    if (course)
        content += QStringLiteral("> Course: %1 — %2 | Generated by Blu\n\n").arg(course->code, course->name);
    else
        content += QStringLiteral("> Generated by Blu\n\n");
    content += cleanBody + QStringLiteral("\n");

    QSaveFile out(outPath);
    if (!out.open(QIODevice::WriteOnly)) {
        setError(tr("Could not write study guide: %1").arg(out.errorString()));
        return {};
    }
    out.write(content.toUtf8());
    if (!out.commit()) {
        setError(tr("Failed to save study guide: %1").arg(out.errorString()));
        return {};
    }

    if (registerAsDocument) {
        bool alreadyTracked = false;
        for (const auto &d : m_documents) {
            if (d.pathOrUrl == outPath) {
                alreadyTracked = true;
                break;
            }
        }
        if (!alreadyTracked) {
            Document doc;
            doc.id = makeId();
            doc.courseId = courseId;
            doc.title = cleanTitle;
            doc.pathOrUrl = outPath;
            doc.kind = QStringLiteral("Notes");
            doc.folder = QStringLiteral("Study Guides");
            doc.addedIso = now().toString(Qt::ISODate);
            m_documents.prepend(doc);
            if (!commitMutation()) return outPath;
        }
    }
    setStatus(tr("Saved study guide to %1").arg(outPath));
    return outPath;
}

void Backend::updateStudentProfile(const QVariantMap &profile) {
    QVariantMap next = m_studentProfile;
    const QStringList keys = {
        "name", "rollNo", "email", "phone", "bio",
        "collegeName", "program", "batch", "campus", "academicYear", "mentor"
    };
    for (const QString &k : keys) {
        if (profile.contains(k))
            next[k] = profile.value(k).toString().trimmed();
    }
    m_studentProfile = next;
    if (!next.value("batch").toString().isEmpty() && !next.value("academicYear").toString().isEmpty()) {
        // Keep semester label synced if user wants, or preserve manual semesterName
    }
    saveToDisk();
    emit settingsChanged();
    setStatus(tr("Updated student & college profile."));
}

void Backend::exportProfileSummary() {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    const QString name = m_studentProfile.value("name", "Student").toString();
    const QString college = m_studentProfile.value("collegeName", "College").toString();
    QString md;
    md += QStringLiteral("# %1 — Academic Profile\n\n").arg(name.isEmpty() ? QStringLiteral("Sapphire Profile") : name);
    md += QStringLiteral("- **Institution:** %1\n").arg(college);
    md += QStringLiteral("- **Program / Batch:** %1 %2\n").arg(m_studentProfile.value("program").toString(), m_studentProfile.value("batch").toString());
    md += QStringLiteral("- **PRN / Roll No:** %1\n").arg(m_studentProfile.value("rollNo").toString());
    md += QStringLiteral("- **Email:** %1\n").arg(m_studentProfile.value("email").toString());
    md += QStringLiteral("- **Semester:** %1\n\n").arg(m_semesterName);
    md += QStringLiteral("## Academic Telemetry\n");
    md += QStringLiteral("- **Overall Attendance:** %1% (Target %2%)\n").arg(QString::number(m_overallAttendance, 'f', 1)).arg(m_defaultMinAttendance);
    md += QStringLiteral("- **Courses Enrolled:** %1 (%2 credits)\n").arg(m_courses.size()).arg(QString::number(totalCredits(), 'f', 1));
    if (m_weightedAverage >= 0)
        md += QStringLiteral("- **Weighted Average:** %1%\n").arg(QString::number(m_weightedAverage, 'f', 1));
    md += QStringLiteral("- **Syllabus Completed:** %1%\n").arg(QString::number(m_overallSyllabusPercent, 'f', 0));
    md += QStringLiteral("- **Total Study Logged:** %1 min (%2 day streak)\n").arg(totalStudyMinutes()).arg(m_studyStreakDays);

    m_picker->saveFile(tr("Export Academic Profile"), "sapphire-profile.md", tr("Markdown (*.md)"), "*.md",
                       [this, md](const QString &path, const QString &err) {
                           if (!err.isEmpty()) { setError(err); return; }
                           if (path.isEmpty()) return;
                           QSaveFile out(path);
                           if (!out.open(QIODevice::WriteOnly)) { setError(out.errorString()); return; }
                           out.write(md.toUtf8());
                           if (!out.commit()) { setError(out.errorString()); return; }
                           setStatus(tr("Exported profile summary to %1.").arg(QFileInfo(path).fileName()));
                       });
}

double Backend::dailyGoalProgress() const {
    if (m_dailyStudyGoalMinutes <= 0)
        return 1.0;
    return std::min(1.0, static_cast<double>(focusMinutesToday()) / m_dailyStudyGoalMinutes);
}

QJsonObject Backend::exportSnapshot(bool includeSecrets) const {
    QJsonObject settings;
    settings["moodleUrl"] = m_moodleUrl;
    settings["moodleSiteUrl"] = m_moodleSiteUrl;
    settings["moodleToken"] = includeSecrets ? m_moodleToken : QString();
    settings["moodleFeedUrl"] = includeSecrets ? m_moodleFeedUrl : QString();
    settings["mailUrl"] = m_mailUrl;
    settings["classroomUrl"] = m_classroomUrl;
    settings["driveUrl"] = m_driveUrl;
    settings["docsUrl"] = m_docsUrl;
    settings["googleClientId"] = m_googleClientId;
    settings["googleClientSecret"] = includeSecrets ? m_googleClientSecret : QString();
    settings["googleRefreshToken"] = includeSecrets ? m_googleRefreshToken : QString();
    settings["semesterName"] = m_semesterName;
    settings["notifyLeadMinutes"] = m_notifyLeadMinutes;
    settings["notificationsEnabled"] = m_notificationsEnabled;
    settings["alarmSoundEnabled"] = m_alarmSoundEnabled;
    settings["alarmTakeoverEnabled"] = m_alarmTakeoverEnabled;
    settings["monochromeMode"] = m_monochromeMode;
    settings["dailyStudyGoalMinutes"] = m_dailyStudyGoalMinutes;
    settings["goalReminderTime"] = m_goalReminderTime;
    settings["sicsrBatches"] = QJsonArray::fromStringList(m_sicsrBatches);
    settings["sicsrSyncRange"] = m_sicsrSyncRange;
    settings["sicsrAvailableBatches"] = QJsonArray::fromVariantList(m_sicsrAvailableBatches);
    settings["aiProvider"] = m_aiProvider;
    settings["aiApiKey"] = includeSecrets ? m_aiApiKey : QString();
    settings["aiEndpoint"] = m_aiEndpoint;
    settings["aiModel"] = m_aiModel;
    settings["aiSummaryStyle"] = m_aiSummaryStyle;
    settings["uiDensity"] = m_uiDensity;
    settings["use24HourClock"] = m_use24HourClock;
    settings["defaultMinAttendance"] = m_defaultMinAttendance;
    settings["defaultFocusMinutes"] = m_defaultFocusMinutes;
    settings["alarmLoopMs"] = m_alarmLoopMs;
    settings["quietHoursEnabled"] = m_quietHoursEnabled;
    settings["quietHoursStart"] = m_quietHoursStart;
    settings["quietHoursEnd"] = m_quietHoursEnd;
    settings["alarmSoundProfile"] = m_alarmSoundProfile;
    settings["alarmVolumePercent"] = m_alarmVolumePercent;
    settings["windowPreset"] = m_windowPreset;
    settings["compactSidebar"] = m_compactSidebar;
    settings["showShortcutHints"] = m_showShortcutHints;
    settings["attendanceWarnMargin"] = m_attendanceWarnMargin;
    settings["focusBreakMinutes"] = m_focusBreakMinutes;
    settings["bluPaneRatio"] = m_bluPaneRatio;
    settings["bluPersonality"] = m_bluPersonality;
    settings["bluCavemanMode"] = m_bluCavemanMode;
    settings["bluContext7Enabled"] = m_bluContext7Enabled;
    settings["aiTemperature"] = m_aiTemperature;
    settings["bluMaxPdfPages"] = m_bluMaxPdfPages;
    settings["defaultSnoozeMinutes"] = m_defaultSnoozeMinutes;
    settings["bluStudyExportDir"] = m_bluStudyExportDir;
    settings["bluAutoGuideToStudy"] = m_bluAutoGuideToStudy;
    settings["studentProfile"] = QJsonObject::fromVariantMap(m_studentProfile);
    settings["mailDigest"] = m_mailDigest;
    settings["mailLastSyncedIso"] = m_mailLastSyncedIso;
    settings["bluSummary"] = m_bluSummary;
    settings["bluLastOptimizedIso"] = m_bluLastOptimizedIso;
    settings["lmsAttendanceLastSyncedIso"] = m_lmsAttendanceLastSyncedIso;
    settings["focusDate"] = m_focusDate;
    settings["focusMinutesToday"] = m_focusMinutesToday;
    settings["focusCourseId"] = m_focusCourseId;
    settings["focusCyclesToday"] = m_focusCyclesToday;
    settings["focusTaskId"] = m_focusTaskId;
    settings["notifiedKeysDate"] = m_notifiedKeysDate;
    settings["notifiedKeys"] = QJsonArray::fromStringList(m_notifiedKeys.values());

    QJsonArray coursesArr;
    for (const auto &c : m_courses) {
        QJsonObject o;
        o["id"] = c.id;
        o["code"] = c.code;
        o["name"] = c.name;
        o["instructor"] = c.instructor;
        o["instructorEmail"] = c.instructorEmail;
        o["room"] = c.room;
        o["color"] = c.color;
        o["credits"] = c.credits;
        o["attended"] = c.attended;
        o["totalClasses"] = c.totalClasses;
        o["minAttendance"] = c.minAttendance;
        o["gradePercent"] = c.gradePercent;
        o["moodleCourseUrl"] = c.moodleCourseUrl;
        o["lmsAttendancePercent"] = c.lmsAttendancePercent;
        o["lmsSyncIso"] = c.lmsSyncIso;
        o["attendanceSnapshot"] = QJsonObject::fromVariantMap(c.attendanceSnapshot);
        o["semester"] = c.semester;
        o["selected"] = c.selected;
        coursesArr.append(o);
    }

    QJsonArray slotsArr;
    for (const auto &s : m_slots) {
        QJsonObject o;
        o["id"] = s.id;
        o["courseId"] = s.courseId;
        o["dayOfWeek"] = s.dayOfWeek;
        o["startTime"] = s.startTime;
        o["endTime"] = s.endTime;
        o["room"] = s.room;
        o["kind"] = s.kind;
        o["lastMarkedDate"] = s.lastMarkedDate;
        o["lastMarkedStatus"] = s.lastMarkedStatus;
        o["dateIso"] = s.dateIso;
        slotsArr.append(o);
    }

    QJsonArray tasksArr;
    for (const auto &t : m_tasks) {
        QJsonObject o;
        o["id"] = t.id;
        o["courseId"] = t.courseId;
        o["title"] = t.title;
        o["kind"] = t.kind;
        o["dueIso"] = t.dueIso;
        o["completed"] = t.completed;
        o["url"] = t.url;
        o["notes"] = t.notes;
        o["uid"] = t.uid;
        tasksArr.append(o);
    }

    QJsonArray docsArr;
    for (const auto &d : m_documents) {
        QJsonObject o;
        o["id"] = d.id;
        o["courseId"] = d.courseId;
        o["title"] = d.title;
        o["pathOrUrl"] = d.pathOrUrl;
        o["kind"] = d.kind;
        o["folder"] = d.folder;
        o["examTerm"] = d.examTerm;
        o["addedIso"] = d.addedIso;
        docsArr.append(o);
    }

    QJsonArray notesArr;
    for (const auto &n : m_notes) {
        QJsonObject o;
        o["id"] = n.id;
        o["courseId"] = n.courseId;
        o["title"] = n.title;
        o["body"] = n.body;
        o["updatedIso"] = n.updatedIso;
        o["pinned"] = n.pinned;
        notesArr.append(o);
    }

    QJsonArray syllabusArr;
    for (const auto &u : m_syllabusUnits) {
        QJsonObject o;
        o["id"] = u.id;
        o["courseId"] = u.courseId;
        o["title"] = u.title;
        o["topics"] = u.topics;
        o["status"] = u.status;
        o["order"] = u.order;
        syllabusArr.append(o);
    }

    QJsonArray cardsArr;
    for (const auto &f : m_flashcards) {
        QJsonObject o;
        o["id"] = f.id;
        o["courseId"] = f.courseId;
        o["front"] = f.front;
        o["back"] = f.back;
        o["sourceNoteId"] = f.sourceNoteId;
        o["confidence"] = f.confidence;
        o["nextReviewDate"] = f.nextReviewDate;
        o["reviewCount"] = f.reviewCount;
        o["easeFactor"] = f.easeFactor;
        o["intervalDays"] = f.intervalDays;
        o["lapses"] = f.lapses;
        cardsArr.append(o);
    }

    QJsonArray sessionsArr;
    for (const auto &ss : m_studySessions) {
        QJsonObject o;
        o["id"] = ss.id;
        o["courseId"] = ss.courseId;
        o["dateIso"] = ss.dateIso;
        o["minutes"] = ss.minutes;
        o["completedAtIso"] = ss.completedAtIso;
        o["taskId"] = ss.taskId;
        sessionsArr.append(o);
    }

    QJsonArray assessmentsArr;
    for (const auto &as : m_assessments) {
        QJsonObject o;
        o["id"] = as.id;
        o["courseId"] = as.courseId;
        o["title"] = as.title;
        o["earned"] = as.earned;
        o["maxScore"] = as.maxScore;
        o["weight"] = as.weight;
        o["dateIso"] = as.dateIso;
        assessmentsArr.append(o);
    }

    QJsonArray alarmsArr;
    for (const auto &a : m_alarms) {
        QJsonObject o;
        o["id"] = a.id;
        o["title"] = a.title;
        o["timeHHMM"] = a.timeHHMM;
        o["repeat"] = a.repeat;
        o["courseId"] = a.courseId;
        o["enabled"] = a.enabled;
        o["sound"] = a.sound;
        o["lastFiredDate"] = a.lastFiredDate;
        o["scheduledAtIso"] = a.scheduledAtIso;
        o["snoozedUntilIso"] = a.snoozedUntilIso;
        alarmsArr.append(o);
    }

    QJsonArray mailArr;
    for (const auto &m : m_mailItems) {
        QJsonObject o;
        o["id"] = m.id;
        o["sender"] = m.sender;
        o["subject"] = m.subject;
        o["snippet"] = m.snippet;
        o["body"] = m.body.left(6000);
        o["dateLabel"] = m.dateLabel;
        o["threadUrl"] = m.threadUrl;
        o["category"] = m.category;
        o["summary"] = m.summary;
        o["actionDateIso"] = m.actionDateIso;
        o["unread"] = m.unread;
        o["convertedToTask"] = m.convertedToTask;
        o["dismissed"] = m.dismissed;
        o["syllabusExtracted"] = m.syllabusExtracted;
        mailArr.append(o);
    }

    QJsonObject root;
    root["version"] = kProfileSchemaVersion;
    root["settings"] = settings;
    root["courses"] = coursesArr;
    root["slots"] = slotsArr;
    root["tasks"] = tasksArr;
    root["documents"] = docsArr;
    root["notes"] = notesArr;
    root["syllabusUnits"] = syllabusArr;
    root["flashcards"] = cardsArr;
    root["studySessions"] = sessionsArr;
    root["alarms"] = alarmsArr;
    root["mailItems"] = mailArr;
    root["assessments"] = assessmentsArr;
    root["connectionStates"] = QJsonObject::fromVariantMap(m_connectionStates);
    root["attendanceMappings"] = m_attendanceMappings;
    root["bluDrafts"] = QJsonArray::fromVariantList(m_bluDrafts);
    root["bluMessages"] = QJsonArray::fromVariantList(m_bluMessages);
    root["bluSchedulePlan"] = QJsonArray::fromVariantList(m_bluSchedulePlan);
    return root;
}

void Backend::restoreSnapshot(const QJsonObject &root) {
    const QJsonObject settings = root.value("settings").toObject();
    if (!settings.isEmpty()) {
        m_pendingLegacySecrets = {};
        if (settings.contains("moodleUrl"))
            m_moodleUrl = settings.value("moodleUrl").toString();
        if (settings.contains("moodleSiteUrl"))
            m_moodleSiteUrl = settings.value("moodleSiteUrl").toString(m_moodleSiteUrl);
        if (settings.contains("googleClientId"))
            m_googleClientId = settings.value("googleClientId").toString();

        const auto restoreSecret = [this, &settings](const QString &storedKey, const QString &keyringKey, QString &target) {
            const QString legacy = settings.value(storedKey).toString();
            if (legacy.isEmpty()) {
                if (target.isEmpty()) target = m_credentials->read(keyringKey);
                return;
            }
            QString error;
            if (m_credentials->write(keyringKey, legacy, &error)) {
                target = legacy;
            } else {
                target = legacy;
                m_pendingLegacySecrets.insert(storedKey, legacy);
            }
        };
        restoreSecret(QStringLiteral("moodleToken"), QStringLiteral("moodle_token"), m_moodleToken);
        restoreSecret(QStringLiteral("googleClientSecret"), QStringLiteral("google_client_secret"), m_googleClientSecret);
        restoreSecret(QStringLiteral("googleRefreshToken"), QStringLiteral("google_refresh_token"), m_googleRefreshToken);
        restoreSecret(QStringLiteral("aiApiKey"), QStringLiteral("ai_api_key"), m_aiApiKey);
        restoreSecret(QStringLiteral("moodleFeedUrl"), QStringLiteral("moodle_feed_url"), m_moodleFeedUrl);
        if (settings.contains("mailUrl")) {
            const QString mu = settings.value("mailUrl").toString().trimmed();
            m_mailUrl = (mu == "https://mail.google.com" || mu == "https://mail.google.com/")
                            ? QStringLiteral("https://mail.google.com/mail/u/0/#inbox")
                            : mu;
        }
        if (settings.contains("classroomUrl"))
            m_classroomUrl = settings.value("classroomUrl").toString();
        if (settings.contains("driveUrl"))
            m_driveUrl = settings.value("driveUrl").toString();
        if (settings.contains("docsUrl"))
            m_docsUrl = settings.value("docsUrl").toString();
        const QString sem = settings.value("semesterName").toString();
        m_semesterName = sem.isEmpty() ? tr("Current Semester") : sem;
        m_notifyLeadMinutes = std::clamp(settings.value("notifyLeadMinutes").toInt(10), 1, 120);
        m_notificationsEnabled = settings.value("notificationsEnabled").toBool(true);
        m_alarmSoundEnabled = settings.value("alarmSoundEnabled").toBool(true);
        m_alarmTakeoverEnabled = settings.value("alarmTakeoverEnabled").toBool(true);
        m_monochromeMode = settings.value("monochromeMode").toBool(true);
        m_dailyStudyGoalMinutes = std::clamp(settings.value("dailyStudyGoalMinutes").toInt(120), 15, 720);
        if (settings.contains("goalReminderTime"))
            m_goalReminderTime = settings.value("goalReminderTime").toString();
        m_sicsrBatches.clear();
        for (const auto &b : settings.value("sicsrBatches").toArray())
            m_sicsrBatches.append(b.toString());
        if (settings.contains("sicsrSyncRange"))
            m_sicsrSyncRange = settings.value("sicsrSyncRange").toString("latest");
        if (settings.contains("sicsrAvailableBatches"))
            m_sicsrAvailableBatches = settings.value("sicsrAvailableBatches").toArray().toVariantList();
        if (settings.contains("aiProvider"))
            m_aiProvider = settings.value("aiProvider").toString("gemini");
        m_aiEndpoint = settings.value("aiEndpoint").toString();
        m_aiModel = settings.value("aiModel").toString();
        sanitizeAiModel();
        m_aiSummaryStyle = settings.value("aiSummaryStyle").toString("action");
        m_uiDensity = settings.value("uiDensity").toString("balanced");
        m_use24HourClock = settings.value("use24HourClock").toBool(true);
        m_defaultMinAttendance = std::clamp(settings.value("defaultMinAttendance").toInt(75), 50, 95);
        m_defaultFocusMinutes = std::clamp(settings.value("defaultFocusMinutes").toInt(25), 5, 120);
        if (!m_focusRunning) {
            m_focusDurationMinutes = m_defaultFocusMinutes;
            m_focusSecondsLeft = m_defaultFocusMinutes * 60;
        }
        m_alarmLoopMs = std::clamp(settings.value("alarmLoopMs").toInt(2400), 1500, 6000);
        m_alarmChimeTimer.setInterval(m_alarmLoopMs);
        m_quietHoursEnabled = settings.value("quietHoursEnabled").toBool(false);
        if (settings.contains("quietHoursStart"))
            m_quietHoursStart = settings.value("quietHoursStart").toString("23:00");
        if (settings.contains("quietHoursEnd"))
            m_quietHoursEnd = settings.value("quietHoursEnd").toString("07:00");
        m_alarmSoundProfile = settings.value("alarmSoundProfile").toString("chime");
        m_alarmVolumePercent = std::clamp(settings.value("alarmVolumePercent").toInt(85), 20, 100);
        m_windowPreset = settings.value("windowPreset").toString("balanced");
        m_compactSidebar = settings.value("compactSidebar").toBool(false);
        m_showShortcutHints = settings.value("showShortcutHints").toBool(true);
        m_attendanceWarnMargin = std::clamp(settings.value("attendanceWarnMargin").toInt(5), 0, 15);
        m_focusBreakMinutes = std::clamp(settings.value("focusBreakMinutes").toInt(5), 5, 30);
        m_bluPaneRatio = std::clamp(settings.value("bluPaneRatio").toDouble(0.4), 0.25, 0.6);
        m_bluPersonality = settings.value("bluPersonality").toString("humble_sassy");
        m_bluCavemanMode = settings.value("bluCavemanMode").toBool(false);
        m_bluContext7Enabled = root.value("version").toInt(1) >= kProfileSchemaVersion && settings.value("bluContext7Enabled").toBool(false);
        m_aiTemperature = std::clamp(settings.value("aiTemperature").toDouble(0.3), 0.0, 0.9);
        m_bluMaxPdfPages = std::clamp(settings.value("bluMaxPdfPages").toInt(6), 2, 12);
        const int snz = settings.value("defaultSnoozeMinutes").toInt(5);
        m_defaultSnoozeMinutes = (snz == 10 || snz == 15) ? snz : 5;
        m_bluStudyExportDir = settings.value("bluStudyExportDir").toString();
        m_bluAutoGuideToStudy = settings.value("bluAutoGuideToStudy").toBool(true);
        m_alarmPlayer.setSoundProfile(m_alarmSoundProfile);
        m_alarmPlayer.setVolume(m_alarmVolumePercent / 100.0);
        m_studentProfile = settings.value("studentProfile").toObject().toVariantMap();
        m_mailDigest = settings.value("mailDigest").toString();
        m_mailLastSyncedIso = settings.value("mailLastSyncedIso").toString();
        m_bluSummary = settings.value("bluSummary").toString();
        m_bluLastOptimizedIso = settings.value("bluLastOptimizedIso").toString();
        m_lmsAttendanceLastSyncedIso = settings.value("lmsAttendanceLastSyncedIso").toString();
        m_focusDate = settings.value("focusDate").toString();
        m_focusMinutesToday = std::max(0, settings.value("focusMinutesToday").toInt(0));
        m_focusCourseId = settings.value("focusCourseId").toString();
        m_focusCyclesToday = std::max(0, settings.value("focusCyclesToday").toInt(0));
        m_focusTaskId = settings.value("focusTaskId").toString();
        const QString todayIso = now().date().toString(Qt::ISODate);
        m_notifiedKeysDate = settings.value("notifiedKeysDate").toString();
        m_notifiedKeys.clear();
        if (m_notifiedKeysDate == todayIso) {
            for (const auto &k : settings.value("notifiedKeys").toArray())
                m_notifiedKeys.insert(k.toString());
        } else {
            m_notifiedKeysDate = todayIso;
        }
    }

    m_courses.clear();
    for (const auto &val : root.value("courses").toArray()) {
        const QJsonObject o = val.toObject();
        Course c;
        c.id = o.value("id").toString();
        c.code = o.value("code").toString();
        c.name = o.value("name").toString();
        c.instructor = o.value("instructor").toString();
        c.instructorEmail = o.value("instructorEmail").toString();
        c.room = o.value("room").toString();
        c.color = o.value("color").toString("#60A5FA");
        c.credits = o.value("credits").toDouble(3.0);
        c.attended = std::max(0, o.value("attended").toInt(0));
        c.totalClasses = std::max(c.attended, o.value("totalClasses").toInt(0));
        c.minAttendance = std::clamp(o.value("minAttendance").toInt(75), 1, 100);
        c.gradePercent = o.value("gradePercent").toDouble(-1.0);
        c.moodleCourseUrl = o.value("moodleCourseUrl").toString();
        c.lmsAttendancePercent = o.value("lmsAttendancePercent").toDouble(-1.0);
        c.lmsSyncIso = o.value("lmsSyncIso").toString();
        c.attendanceSnapshot = o.value("attendanceSnapshot").toObject().toVariantMap();
        if (c.attendanceSnapshot.isEmpty() && c.lmsAttendancePercent >= 0)
            c.attendanceSnapshot = {{"measure", "legacy"}, {"percent", c.lmsAttendancePercent},
                {"sourceUrl", c.moodleCourseUrl}, {"syncedAt", c.lmsSyncIso}};
        if (!c.attendanceSnapshot.isEmpty() && !isAttendanceReportUrl(c.attendanceSnapshot.value("sourceUrl").toString()))
            c.attendanceSnapshot["measure"] = "legacy";
        c.semester = o.value("semester").toString().trimmed();
        if (c.semester.isEmpty())
            c.semester = SicsrClient::extractSemesterTag(c.name);
        c.selected = o.value("selected").toBool(false);
        if (!c.id.isEmpty())
            m_courses.append(c);
    }

    m_slots.clear();
    for (const auto &val : root.value("slots").toArray()) {
        const QJsonObject o = val.toObject();
        Slot s;
        s.id = o.value("id").toString();
        s.courseId = o.value("courseId").toString();
        s.dayOfWeek = std::clamp(o.value("dayOfWeek").toInt(1), 1, 7);
        s.startTime = o.value("startTime").toString("09:00");
        s.endTime = o.value("endTime").toString("10:00");
        s.room = o.value("room").toString();
        s.kind = o.value("kind").toString("Lecture");
        s.lastMarkedDate = o.value("lastMarkedDate").toString();
        s.lastMarkedStatus = o.value("lastMarkedStatus").toString();
        s.dateIso = o.value("dateIso").toString();
        if (!s.id.isEmpty())
            m_slots.append(s);
    }

    m_tasks.clear();
    for (const auto &val : root.value("tasks").toArray()) {
        const QJsonObject o = val.toObject();
        Task t;
        t.id = o.value("id").toString();
        t.courseId = o.value("courseId").toString();
        t.title = o.value("title").toString();
        t.kind = o.value("kind").toString("Assignment");
        t.dueIso = o.value("dueIso").toString();
        t.completed = o.value("completed").toBool(false);
        t.url = o.value("url").toString();
        t.notes = o.value("notes").toString();
        t.uid = o.value("uid").toString();
        if (!t.id.isEmpty())
            m_tasks.append(t);
    }

    m_documents.clear();
    for (const auto &val : root.value("documents").toArray()) {
        const QJsonObject o = val.toObject();
        Document d;
        d.id = o.value("id").toString();
        d.courseId = o.value("courseId").toString();
        d.title = o.value("title").toString();
        d.pathOrUrl = o.value("pathOrUrl").toString();
        d.kind = o.value("kind").toString("Slides");
        d.folder = o.value("folder").toString();
        if (d.folder.isEmpty())
            d.folder = defaultFolderForKind(d.kind);
        d.examTerm = o.value("examTerm").toString();
        d.addedIso = o.value("addedIso").toString();
        if (!d.id.isEmpty())
            m_documents.append(d);
    }

    m_notes.clear();
    for (const auto &val : root.value("notes").toArray()) {
        const QJsonObject o = val.toObject();
        Note n;
        n.id = o.value("id").toString();
        n.courseId = o.value("courseId").toString();
        n.title = o.value("title").toString();
        n.body = o.value("body").toString();
        n.updatedIso = o.value("updatedIso").toString();
        n.pinned = o.value("pinned").toBool(false);
        if (!n.id.isEmpty())
            m_notes.append(n);
    }

    m_syllabusUnits.clear();
    for (const auto &val : root.value("syllabusUnits").toArray()) {
        const QJsonObject o = val.toObject();
        SyllabusUnit u;
        u.id = o.value("id").toString();
        u.courseId = o.value("courseId").toString();
        u.title = o.value("title").toString();
        u.topics = o.value("topics").toString();
        u.status = o.value("status").toString("todo");
        u.order = o.value("order").toInt(0);
        if (!u.id.isEmpty())
            m_syllabusUnits.append(u);
    }

    m_flashcards.clear();
    for (const auto &val : root.value("flashcards").toArray()) {
        const QJsonObject o = val.toObject();
        Flashcard f;
        f.id = o.value("id").toString();
        f.courseId = o.value("courseId").toString();
        f.front = o.value("front").toString();
        f.back = o.value("back").toString();
        f.sourceNoteId = o.value("sourceNoteId").toString();
        f.confidence = std::clamp(o.value("confidence").toInt(0), 0, 3);
        f.nextReviewDate = o.value("nextReviewDate").toString();
        f.reviewCount = std::max(0, o.value("reviewCount").toInt(0));
        f.easeFactor = std::clamp(o.value("easeFactor").toDouble(2.5), 1.3, 4.0);
        f.intervalDays = std::max(0, o.value("intervalDays").toInt(0));
        f.lapses = std::max(0, o.value("lapses").toInt(0));
        if (!f.id.isEmpty())
            m_flashcards.append(f);
    }

    m_studySessions.clear();
    for (const auto &val : root.value("studySessions").toArray()) {
        const QJsonObject o = val.toObject();
        StudySession ss;
        ss.id = o.value("id").toString();
        ss.courseId = o.value("courseId").toString();
        ss.dateIso = o.value("dateIso").toString();
        ss.minutes = std::max(0, o.value("minutes").toInt(0));
        ss.completedAtIso = o.value("completedAtIso").toString();
        ss.taskId = o.value("taskId").toString();
        if (!ss.id.isEmpty() && ss.minutes > 0)
            m_studySessions.append(ss);
    }

    m_assessments.clear();
    for (const auto &val : root.value("assessments").toArray()) {
        const QJsonObject o = val.toObject();
        AssessmentItem as;
        as.id = o.value("id").toString();
        as.courseId = o.value("courseId").toString();
        as.title = o.value("title").toString();
        as.earned = std::max(0.0, o.value("earned").toDouble(0.0));
        as.maxScore = std::max(1.0, o.value("maxScore").toDouble(100.0));
        as.weight = std::max(0.0, o.value("weight").toDouble(0.0));
        as.dateIso = o.value("dateIso").toString();
        if (!as.id.isEmpty() && !as.title.isEmpty())
            m_assessments.append(as);
    }

    m_alarms.clear();
    for (const auto &val : root.value("alarms").toArray()) {
        const QJsonObject o = val.toObject();
        Alarm a;
        a.id = o.value("id").toString();
        a.title = o.value("title").toString();
        a.timeHHMM = o.value("timeHHMM").toString();
        a.repeat = o.value("repeat").toString("daily");
        a.courseId = o.value("courseId").toString();
        a.enabled = o.value("enabled").toBool(true);
        a.sound = o.value("sound").toBool(true);
        a.lastFiredDate = o.value("lastFiredDate").toString();
        a.scheduledAtIso = o.value("scheduledAtIso").toString();
        a.snoozedUntilIso = o.value("snoozedUntilIso").toString();
        if (!a.id.isEmpty())
            m_alarms.append(a);
    }

    m_mailItems.clear();
    for (const auto &val : root.value("mailItems").toArray()) {
        const QJsonObject o = val.toObject();
        MailItem m;
        m.id = o.value("id").toString();
        m.sender = o.value("sender").toString();
        m.subject = o.value("subject").toString();
        m.snippet = o.value("snippet").toString();
        m.body = o.value("body").toString();
        m.dateLabel = o.value("dateLabel").toString();
        m.threadUrl = o.value("threadUrl").toString();
        m.category = o.value("category").toString("GENERAL");
        m.summary = o.value("summary").toString();
        m.actionDateIso = o.value("actionDateIso").toString();
        m.unread = o.value("unread").toBool(false);
        m.convertedToTask = o.value("convertedToTask").toBool(false);
        m.dismissed = o.value("dismissed").toBool(false);
        m.syllabusExtracted = o.value("syllabusExtracted").toBool(false);
        if (!m.id.isEmpty())
            m_mailItems.append(m);
    }

    m_connectionStates = root.value("connectionStates").toObject().toVariantMap();
    m_attendanceMappings = root.value("attendanceMappings").toObject();
    m_bluDrafts = root.value("bluDrafts").toArray().toVariantList();
    m_bluMessages = root.value("bluMessages").toArray().toVariantList();
    m_bluSchedulePlan = root.value("bluSchedulePlan").toArray().toVariantList();
    emit bluChanged();
}

void Backend::pushUndoSnapshot() {
    m_undoStack.append(exportSnapshot());
    if (m_undoStack.size() > kMaxUndoSnapshots)
        m_undoStack.removeFirst();
    m_redoStack.clear();
    emit historyChanged();
}

bool Backend::commitMutation() {
    const bool saved = saveToDisk();
    if (!saved) restoreSnapshot(m_savedSnapshot);
    rebuildDerivedState();
    emit settingsChanged();
    return saved;
}

bool Backend::failPersistence(const QString &message) const {
    m_persistenceError = message;
    auto *self = const_cast<Backend *>(this);
    self->m_statusMessage.clear();
    self->m_errorMessage = message;
    emit self->feedbackChanged();
    return false;
}

bool Backend::saveToDisk() const {
    const QString path = dataFilePath();
    if (m_profileReadOnly)
        return failPersistence(tr("Sapphire could not read this profile. The existing data is protected. Open a supported backup to recover."));
    if (!QDir().mkpath(QFileInfo(path).absolutePath()))
        return failPersistence(tr("Could not open the Sapphire data directory for writing."));
    QLockFile lock(path + ".lock");
    if (!lock.tryLock())
        return failPersistence(tr("Another Sapphire process is saving. Wait and retry."));
    QFile current(path);
    QByteArray oldBytes;
    if (current.exists()) {
        if (!current.open(QIODevice::ReadOnly))
            return failPersistence(tr("Could not read the existing profile before saving."));
        oldBytes = current.readAll();
        current.close();
    }
    const QByteArray diskDigest = current.exists() ? profileDigest(oldBytes) : QByteArray();
    if (diskDigest != m_savedDataDigest)
        return failPersistence(tr("Another process changed the profile. Copy any unsaved work, then reopen Sapphire before editing."));
    if (!oldBytes.isEmpty()) {
        QJsonObject backup = QJsonDocument::fromJson(oldBytes).object();
        if (backup.value("version").toInt(1) < kProfileSchemaVersion) {
            const QString recoveryPath = path + ".pre-v3";
            if (!QFile::exists(recoveryPath) && !QFile::copy(path, recoveryPath))
                return failPersistence(tr("Could not back up your data before upgrading."));
            QFile::setPermissions(recoveryPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        }
        auto settings = backup.value("settings").toObject();
        for (const auto &key : {"aiApiKey", "moodleToken", "googleClientSecret", "googleRefreshToken", "moodleFeedUrl"})
            settings.remove(key);
        backup["settings"] = settings;
        QString backupError;
        if (!writeAtomicJson(path + ".bak", backup, &backupError))
            return failPersistence(tr("Could not update the recovery backup: %1").arg(backupError));
    }
    QString err;
    QJsonObject snapshot = exportSnapshot(false);
    if (!m_pendingLegacySecrets.isEmpty()) {
        QJsonObject settings = snapshot.value(QStringLiteral("settings")).toObject();
        for (auto it = m_pendingLegacySecrets.constBegin(); it != m_pendingLegacySecrets.constEnd(); ++it)
            settings.insert(it.key(), it.value());
        snapshot.insert(QStringLiteral("settings"), settings);
    }
    if (!writeAtomicJson(path, snapshot, &err))
        return failPersistence(tr("Failed to save data: %1").arg(err));
    m_savedDataDigest = profileDigest(QJsonDocument(snapshot).toJson(QJsonDocument::Indented));
    m_savedSnapshot = snapshot;
    m_persistenceError.clear();
    return true;
}

bool Backend::loadFromDisk() {
    QFile file(dataFilePath());
    if (!file.exists()) {
        rebuildDerivedState();
        return true;
    }
    if (!file.open(QIODevice::ReadOnly)) {
        m_profileReadOnly = true;
        failPersistence(tr("Could not read %1: %2").arg(dataFilePath(), file.errorString()));
        rebuildDerivedState();
        return false;
    }
    QJsonParseError parseErr;
    const QByteArray bytes = file.readAll();
    m_savedDataDigest = profileDigest(bytes);
    const QJsonDocument doc = QJsonDocument::fromJson(bytes, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        m_profileReadOnly = true;
        failPersistence(tr("Corrupt profile. Sapphire preserved the original file. Restore a supported backup to continue."));
        rebuildDerivedState();
        return false;
    }
    const int version = doc.object().value("version").toInt(1);
    if (version < 1 || version > kProfileSchemaVersion || !doc.object().value("courses").isArray()
        || (doc.object().contains("version") && !doc.object().value("version").isDouble())) {
        m_profileReadOnly = true;
        failPersistence(tr("Unsupported or invalid profile schema. The original file is protected."));
        rebuildDerivedState();
        return false;
    }
    const QJsonObject oldSettings = doc.object().value(QStringLiteral("settings")).toObject();
    const bool containedLegacySecrets = !oldSettings.value(QStringLiteral("aiApiKey")).toString().isEmpty()
        || !oldSettings.value(QStringLiteral("moodleToken")).toString().isEmpty()
        || !oldSettings.value(QStringLiteral("googleClientSecret")).toString().isEmpty()
        || !oldSettings.value(QStringLiteral("googleRefreshToken")).toString().isEmpty()
        || !oldSettings.value(QStringLiteral("moodleFeedUrl")).toString().isEmpty();
    bool recoveryBackupReady = true;
    if (!doc.object().contains("attendanceMappings")) {
        const QString backupPath = dataFilePath() + ".pre-recovery";
        recoveryBackupReady = QFile::exists(backupPath) || QFile::copy(dataFilePath(), backupPath);
        if (recoveryBackupReady)
            QFile::setPermissions(backupPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    }
    restoreSnapshot(doc.object());
    if (!recoveryBackupReady)
        setError(tr("Could not back up your data before upgrading. Your saved data was kept."));
    else if (containedLegacySecrets && m_pendingLegacySecrets.isEmpty())
        saveToDisk();
    else if (!m_pendingLegacySecrets.isEmpty())
        setError(tr("Existing credentials are preserved in the data file because the OS keyring is unavailable. Set up the keyring to finish moving them safely."));
    rebuildDerivedState();
    emit settingsChanged();
    return true;
}

bool Backend::validateDataFile(QStringList *warnings, QString *error) const {
    QFile file(dataFilePath());
    if (file.exists()) {
        if (!file.open(QIODevice::ReadOnly)) {
            if (error)
                *error = file.errorString();
            return false;
        }
        QJsonParseError parseErr;
        const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &parseErr);
        if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
            if (error)
                *error = parseErr.errorString();
            return false;
        }
        const QJsonObject obj = doc.object();
        const int ver = obj.value("version").toInt(1);
        if (ver < 1 || ver > kProfileSchemaVersion) {
            if (error)
                *error = tr("Unsupported data schema version %1.").arg(ver);
            return false;
        }
    }
    if (warnings) {
        if (m_overdueCount > 0)
            warnings->append(tr("%n overdue tasks", "", m_overdueCount));
        for (const auto &c : m_courses) {
            if (c.totalClasses > 0) {
                const double pct = (c.lmsAttendancePercent >= 0.0 ? c.lmsAttendancePercent : 100.0 * c.attended / c.totalClasses);
                if (pct + 1e-9 < c.minAttendance)
                    warnings->append(tr("%1 attendance is %2% (target %3%)")
                                         .arg(c.code)
                                         .arg(QString::number(pct, 'f', 1))
                                         .arg(c.minAttendance));
            }
        }
        int orphanSlots = 0;
        for (const auto &s : m_slots)
            if (!findCourse(s.courseId))
                ++orphanSlots;
        if (orphanSlots > 0)
            warnings->append(tr("%1 timetable slots reference missing courses").arg(orphanSlots));
    }
    return true;
}

bool Backend::undo() {
    if (m_undoStack.isEmpty()) return false;
    const auto previous = exportSnapshot();
    restoreSnapshot(m_undoStack.constLast());
    if (!saveToDisk()) { restoreSnapshot(previous); rebuildDerivedState(); return false; }
    m_redoStack.append(previous);
    m_undoStack.removeLast();
    rebuildDerivedState(); emit settingsChanged(); emit historyChanged();
    setStatus(tr("Undid last change."));
    return true;
}

bool Backend::redo() {
    if (m_redoStack.isEmpty()) return false;
    const auto previous = exportSnapshot();
    restoreSnapshot(m_redoStack.constLast());
    if (!saveToDisk()) { restoreSnapshot(previous); rebuildDerivedState(); return false; }
    m_undoStack.append(previous);
    m_redoStack.removeLast();
    rebuildDerivedState(); emit settingsChanged(); emit historyChanged();
    setStatus(tr("Redid change."));
    return true;
}

void Backend::rebuildDerivedState() {
    const QDateTime current = now();
    const QDate today = current.date();
    const QTime currentTime = current.time();
    const QString todayIso = today.toString(Qt::ISODate);
    const int todayDow = today.dayOfWeek();

    // Precompute per-course syllabus counts and study minutes
    QHash<QString, int> sylTotalByCourse;
    QHash<QString, int> sylDoneByCourse;
    int totalSyl = 0;
    int doneSyl = 0;
    for (const auto &u : m_syllabusUnits) {
        ++sylTotalByCourse[u.courseId];
        ++totalSyl;
        if (u.status == "done") {
            ++sylDoneByCourse[u.courseId];
            ++doneSyl;
        }
    }
    m_overallSyllabusPercent = totalSyl > 0 ? (100.0 * doneSyl / totalSyl) : 0.0;

    QHash<QString, int> studyMinsTotalByCourse;
    QHash<QString, int> studyMinsWeekByCourse;
    QHash<QString, int> studyMinsByDate;
    const QDate weekCutoff = today.addDays(-6);
    int totalWeekMinutes = 0;
    for (const auto &ss : m_studySessions) {
        studyMinsByDate[ss.dateIso] += ss.minutes;
        studyMinsTotalByCourse[ss.courseId] += ss.minutes;
        const QDate d = QDate::fromString(ss.dateIso, Qt::ISODate);
        if (d.isValid() && d >= weekCutoff && d <= today) {
            studyMinsWeekByCourse[ss.courseId] += ss.minutes;
            totalWeekMinutes += ss.minutes;
        }
    }
    // Sync legacy m_focusMinutesToday with studySessions if present
    if (studyMinsByDate.contains(todayIso)) {
        m_focusDate = todayIso;
        m_focusMinutesToday = studyMinsByDate.value(todayIso);
    }

    // Precompute per-course assessments, weighted effective grades, and past paper counts
    m_assessmentsList.clear();
    QHash<QString, double> assessEarnedWeight;
    QHash<QString, double> assessTotalWeight;
    for (const auto &a : m_assessments) {
        const Course *c = findCourse(a.courseId);
        const double pct = a.maxScore > 0.0 ? (100.0 * a.earned / a.maxScore) : 0.0;
        if (a.weight > 0.0 && a.maxScore > 0.0) {
            assessEarnedWeight[a.courseId] += pct * a.weight;
            assessTotalWeight[a.courseId] += a.weight;
        }
        QVariantMap am;
        am["id"] = a.id;
        am["courseId"] = a.courseId;
        am["courseCode"] = c ? c->code : tr("General");
        am["title"] = a.title;
        am["earned"] = a.earned;
        am["maxScore"] = a.maxScore;
        am["weight"] = a.weight;
        am["percent"] = pct;
        m_assessmentsList.append(am);
    }

    // Courses + overall attendance + weighted grade average
    m_coursesList.clear();
    double totalAttended = 0.0;
    int totalHeld = 0;
    double weightedSum = 0.0;
    double gradedCredits = 0.0;

    for (const auto &c : m_courses) {
        if (attendanceCountsKnown(c)) {
            totalAttended += attendanceAttended(c);
            totalHeld += attendanceTotal(c);
        }
        const double weightDenom = assessTotalWeight.value(c.id, 0.0);
        const double derivedGrade = weightDenom > 0.0
                                        ? (assessEarnedWeight.value(c.id, 0.0) / weightDenom)
                                        : c.gradePercent;
        const double effectiveGrade = c.gradePercent >= 0.0 ? c.gradePercent : derivedGrade;
        if (effectiveGrade >= 0.0 && c.credits > 0.0) {
            weightedSum += effectiveGrade * c.credits;
            gradedCredits += c.credits;
        }
        const double pct = attendancePercent(c);
        const int skip = attendanceSkip(c);
        const int need = attendanceNeed(c);
        QString status = pct < 0 ? "unknown" : "safe";
        if (pct >= 0) {
            if (pct + 1e-9 < c.minAttendance)
                status = "danger";
            else if (skip == 0 || (pct < c.minAttendance + m_attendanceWarnMargin))
                status = "warning";
        }
        const int cSylTotal = sylTotalByCourse.value(c.id);
        const int cSylDone = sylDoneByCourse.value(c.id);
        const double cSylPct = cSylTotal > 0 ? (100.0 * cSylDone / cSylTotal) : 0.0;

        QVariantMap map;
        map["id"] = c.id;
        map["code"] = c.code;
        map["name"] = c.name;
        map["instructor"] = c.instructor;
        map["instructorEmail"] = c.instructorEmail;
        map["room"] = c.room;
        map["color"] = c.color;
        map["credits"] = c.credits;
        map["attended"] = c.attended;
        map["totalClasses"] = c.totalClasses;
        map["minAttendance"] = c.minAttendance;
        map["gradePercent"] = c.gradePercent;
        map["effectiveGradePercent"] = effectiveGrade;
        map["gradedWeightPercent"] = weightDenom;
        map["moodleCourseUrl"] = c.moodleCourseUrl;
        map["lmsAttendancePercent"] = c.lmsAttendancePercent;
        map["lmsSyncIso"] = c.lmsSyncIso;
        map["attendanceCountsKnown"] = attendanceCountsKnown(c);
        map["attendanceMeasure"] = c.attendanceSnapshot.value("measure", "local");
        map["attendanceSource"] = c.attendanceSnapshot.isEmpty() ? tr("Local check-ins")
            : c.attendanceSnapshot.value("measure").toString() == "legacy" ? tr("Unverified older import") : tr("SICSR report");
        map["attendanceSnapshot"] = c.attendanceSnapshot;
        map["localAttended"] = c.attended;
        map["localTotalClasses"] = c.totalClasses;
        map["attended"] = attendanceCountsKnown(c) ? attendanceAttended(c) : 0;
        map["totalClasses"] = attendanceCountsKnown(c) ? attendanceTotal(c) : 0;
        map["semester"] = c.semester;
        map["semesterRank"] = SicsrClient::semesterSortRank(c.semester);
        map["selected"] = c.selected;
        map["attendancePercent"] = pct;
        map["safeToSkip"] = skip;
        map["mustAttend"] = need;
        map["status"] = status;
        map["syllabusTotal"] = cSylTotal;
        map["syllabusDone"] = cSylDone;
        map["syllabusPercent"] = cSylPct;
        map["studyMinutesTotal"] = studyMinsTotalByCourse.value(c.id);
        m_coursesList.append(map);
    }

    m_overallAttendance = totalHeld > 0 ? (100.0 * totalAttended / totalHeld) : -1.0;
    m_weightedAverage = gradedCredits > 0.0 ? (weightedSum / gradedCredits) : -1.0;

    // Weekly study analytics & streak
    m_weeklyStudyStats.clear();
    for (int offset = -6; offset <= 0; ++offset) {
        const QDate d = today.addDays(offset);
        const QString iso = d.toString(Qt::ISODate);
        const int mins = studyMinsByDate.value(iso, 0);
        QVariantMap dayMap;
        dayMap["dateIso"] = iso;
        dayMap["dayLabel"] = QLocale::c().dayName(d.dayOfWeek(), QLocale::ShortFormat);
        dayMap["minutes"] = mins;
        dayMap["goalMet"] = mins >= m_dailyStudyGoalMinutes;
        dayMap["isToday"] = (offset == 0);
        m_weeklyStudyStats.append(dayMap);
    }

    int streak = 0;
    QDate cursor = studyMinsByDate.value(todayIso, 0) > 0 ? today : today.addDays(-1);
    while (studyMinsByDate.value(cursor.toString(Qt::ISODate), 0) > 0) {
        ++streak;
        cursor = cursor.addDays(-1);
    }
    m_studyStreakDays = streak;

    m_courseStudyStats.clear();
    for (const auto &c : m_courses) {
        const int minsW = studyMinsWeekByCourse.value(c.id, 0);
        const int minsT = studyMinsTotalByCourse.value(c.id, 0);
        if (minsT == 0 && m_courses.size() > 6)
            continue;
        QVariantMap cs;
        cs["courseId"] = c.id;
        cs["courseCode"] = c.code;
        cs["courseName"] = c.name;
        cs["courseColor"] = c.color;
        cs["minutesWeek"] = minsW;
        cs["minutesTotal"] = minsT;
        cs["share"] = totalWeekMinutes > 0 ? static_cast<double>(minsW) / totalWeekMinutes : 0.0;
        m_courseStudyStats.append(cs);
    }
    if (studyMinsWeekByCourse.value("", 0) > 0 || studyMinsTotalByCourse.value("", 0) > 0) {
        const int minsW = studyMinsWeekByCourse.value("", 0);
        QVariantMap cs;
        cs["courseId"] = "";
        cs["courseCode"] = tr("General");
        cs["courseName"] = tr("General Study");
        cs["courseColor"] = "#999999";
        cs["minutesWeek"] = minsW;
        cs["minutesTotal"] = studyMinsTotalByCourse.value("", 0);
        cs["share"] = totalWeekMinutes > 0 ? static_cast<double>(minsW) / totalWeekMinutes : 0.0;
        m_courseStudyStats.append(cs);
    }

    // Sort slots by dayOfWeek then startTime
    auto sortedSlots = m_slots;
    std::sort(sortedSlots.begin(), sortedSlots.end(), [](const Slot &a, const Slot &b) {
        if (a.dayOfWeek != b.dayOfWeek)
            return a.dayOfWeek < b.dayOfWeek;
        return a.startTime < b.startTime;
    });

    m_slotsList.clear();
    m_todaySlotsList.clear();
    m_nextSlotId.clear();
    m_nextClassSummary.clear();
    m_nextClassCountdown.clear();

    for (const auto &s : sortedSlots) {
        const Course *c = findCourse(s.courseId);
        const QString room = s.room.isEmpty() && c ? c->room : s.room;
        const QString markedStatus = (s.lastMarkedDate == todayIso) ? s.lastMarkedStatus : QString();
        const QTime start = QTime::fromString(s.startTime, "HH:mm");
        const QTime end = QTime::fromString(s.endTime, "HH:mm");
        const bool matchesToday = s.dateIso.isEmpty() ? (s.dayOfWeek == todayDow) : (s.dateIso == todayIso);
        const bool isNow = matchesToday && start.isValid() && end.isValid()
                           && currentTime >= start && currentTime <= end;
        const bool isPast = matchesToday && end.isValid() && currentTime > end;

        const int cSkip = c ? attendanceSkip(*c) : 0;
        const int cNeed = c ? attendanceNeed(*c) : 0;
        const double cPct = c ? attendancePercent(*c) : -1.0;
        QString cStatus = "safe";
        if (c && cPct >= 0) {
            if (cPct + 1e-9 < c->minAttendance)
                cStatus = "danger";
            else if (cSkip == 0 || cPct < c->minAttendance + m_attendanceWarnMargin)
                cStatus = "warning";
        }

        QVariantMap map;
        map["id"] = s.id;
        map["courseId"] = s.courseId;
        map["courseCode"] = c ? c->code : QString();
        map["courseName"] = c ? c->name : QString();
        map["courseColor"] = c ? c->color : "#60A5FA";
        map["dayOfWeek"] = s.dayOfWeek;
        map["startTime"] = s.startTime;
        map["endTime"] = s.endTime;
        map["room"] = room;
        map["kind"] = s.kind;
        map["kindLabel"] = tr(s.kind.toUtf8().constData());
        map["dateIso"] = s.dateIso;
        map["todayStatus"] = markedStatus;
        map["isNow"] = isNow;
        map["isPast"] = isPast;
        map["courseSafeToSkip"] = cSkip;
        map["courseMustAttend"] = cNeed;
        map["courseStatus"] = cStatus;
        m_slotsList.append(map);

        if (matchesToday) {
            m_todaySlotsList.append(map);
            if (m_nextSlotId.isEmpty() && (isNow || (start.isValid() && currentTime < start))) {
                m_nextSlotId = s.id;
                const QString code = c ? c->code : s.kind;
                const QString where = room.isEmpty() ? QString() : QStringLiteral(" · %1").arg(room);
                m_nextClassSummary = QStringLiteral("%1 (%2–%3)%4").arg(code, s.startTime, s.endTime, where);
                if (isNow) {
                    const int minsLeft = std::max(0, static_cast<int>(currentTime.secsTo(end) / 60));
                    m_nextClassCountdown = tr("%n min left", "", minsLeft);
                } else {
                    const int minsUntil = std::max(0, static_cast<int>(currentTime.secsTo(start) / 60));
                    if (minsUntil >= 60) {
                        m_nextClassCountdown = tr("in %1h %2m").arg(minsUntil / 60).arg(minsUntil % 60);
                    } else {
                        m_nextClassCountdown = tr("in %n min", "", minsUntil);
                    }
                }
            }
        }
    }

    if (m_nextClassSummary.isEmpty()) {
        m_nextClassSummary = m_todaySlotsList.isEmpty()
                                 ? tr("No classes scheduled today")
                                 : tr("All classes done for today");
        m_nextClassCountdown = QString();
    }

    // Tasks sorted: incomplete first, then by dueIso ascending
    auto sortedTasks = m_tasks;
    std::sort(sortedTasks.begin(), sortedTasks.end(), [](const Task &a, const Task &b) {
        if (a.completed != b.completed)
            return !a.completed;
        if (a.dueIso != b.dueIso)
            return a.dueIso < b.dueIso;
        return a.title < b.title;
    });

    // Precompute per-course due flashcards and past paper counts for exam prep readiness
    QHash<QString, int> dueCardsByCourse;
    for (const auto &f : m_flashcards) {
        if (f.nextReviewDate.isEmpty() || f.nextReviewDate <= todayIso)
            ++dueCardsByCourse[f.courseId];
    }
    QHash<QString, int> pastPapersByCourse;
    for (const auto &d : m_documents) {
        if (d.kind == "Paper" || defaultFolderForKind(d.kind) == "Past Papers")
            ++pastPapersByCourse[d.courseId];
    }

    m_tasksList.clear();
    m_pendingTaskCount = 0;
    m_overdueCount = 0;
    for (const auto &t : sortedTasks) {
        const Course *c = findCourse(t.courseId);
        const QDateTime dueDt = parseDueIso(t.dueIso);
        const bool overdue = !t.completed && dueDt.isValid() && dueDt < current;
        const int daysLeft = dueDt.isValid() ? static_cast<int>(today.daysTo(dueDt.date())) : 999;
        if (!t.completed) {
            ++m_pendingTaskCount;
            if (overdue)
                ++m_overdueCount;
        }
        QString dueLabel;
        if (t.completed) {
            dueLabel = tr("Completed");
        } else if (!dueDt.isValid()) {
            dueLabel = t.dueIso;
        } else if (overdue) {
            dueLabel = tr("Overdue");
        } else if (daysLeft == 0) {
            dueLabel = tr("Today %1").arg(dueDt.time().toString("HH:mm"));
        } else if (daysLeft == 1) {
            dueLabel = tr("Tomorrow");
        } else if (daysLeft < 0) {
            dueLabel = tr("%n days ago", "", -daysLeft);
        } else {
            dueLabel = tr("%n days", "", daysLeft);
        }

        const int cSylTotal = sylTotalByCourse.value(t.courseId);
        const int cSylDone = sylDoneByCourse.value(t.courseId);
        const double cSylPct = cSylTotal > 0 ? (100.0 * cSylDone / cSylTotal) : 0.0;

        QVariantMap map;
        map["id"] = t.id;
        map["courseId"] = t.courseId;
        map["courseCode"] = c ? c->code : tr("General");
        map["courseName"] = c ? c->name : QString();
        map["courseColor"] = c ? c->color : "#8e8e98";
        map["title"] = t.title;
        map["kind"] = t.kind;
        map["kindLabel"] = tr(t.kind.toUtf8().constData());
        map["dueIso"] = t.dueIso;
        map["completed"] = t.completed;
        map["url"] = t.url;
        map["notes"] = t.notes;
        map["overdue"] = overdue;
        map["daysLeft"] = daysLeft;
        map["dueLabel"] = dueLabel;
        map["syllabusPercent"] = cSylPct;
        map["dueFlashcards"] = dueCardsByCourse.value(t.courseId);
        map["pastPaperCount"] = pastPapersByCourse.value(t.courseId);
        m_tasksList.append(map);
    }

    // Documents
    m_documentsList.clear();
    for (const auto &d : m_documents) {
        const Course *c = findCourse(d.courseId);
        const QUrl parsed(d.pathOrUrl);
        const bool isUrl = parsed.isValid() && (parsed.scheme() == "http" || parsed.scheme() == "https");
        const QFileInfo fi(d.pathOrUrl);
        const bool exists = isUrl || fi.exists();
        const bool isDir = !isUrl && fi.isDir();
        const bool isPdf = !isUrl && !isDir && d.pathOrUrl.endsWith(".pdf", Qt::CaseInsensitive);

        QVariantMap map;
        map["id"] = d.id;
        map["courseId"] = d.courseId;
        map["courseCode"] = c ? c->code : tr("General");
        map["title"] = d.title;
        map["pathOrUrl"] = d.pathOrUrl;
        map["kind"] = d.kind;
        map["folder"] = d.folder.isEmpty() ? defaultFolderForKind(d.kind) : d.folder;
        map["examTerm"] = d.examTerm;
        map["addedIso"] = d.addedIso;
        map["isUrl"] = isUrl;
        map["exists"] = exists;
        map["isDir"] = isDir;
        map["isPdf"] = isPdf;
        m_documentsList.append(map);
    }

    // Notes sorted pinned first, then updatedIso descending
    auto sortedNotes = m_notes;
    std::sort(sortedNotes.begin(), sortedNotes.end(), [](const Note &a, const Note &b) {
        if (a.pinned != b.pinned)
            return a.pinned;
        return a.updatedIso > b.updatedIso;
    });
    m_notesList.clear();
    for (const auto &n : sortedNotes) {
        const Course *c = findCourse(n.courseId);
        QVariantMap map;
        map["id"] = n.id;
        map["courseId"] = n.courseId;
        map["courseCode"] = c ? c->code : tr("General");
        map["courseColor"] = c ? c->color : "#8e8e98";
        map["title"] = n.title;
        map["body"] = n.body;
        map["updatedIso"] = n.updatedIso;
        map["pinned"] = n.pinned;
        m_notesList.append(map);
    }

    // Syllabus units sorted by order
    auto sortedSyllabus = m_syllabusUnits;
    std::sort(sortedSyllabus.begin(), sortedSyllabus.end(), [](const SyllabusUnit &a, const SyllabusUnit &b) {
        return a.order < b.order;
    });
    m_syllabusList.clear();
    for (const auto &u : sortedSyllabus) {
        const Course *c = findCourse(u.courseId);
        QVariantMap map;
        map["id"] = u.id;
        map["courseId"] = u.courseId;
        map["courseCode"] = c ? c->code : tr("General");
        map["title"] = u.title;
        map["topics"] = u.topics;
        map["status"] = u.status;
        map["order"] = u.order;
        m_syllabusList.append(map);
    }

    // Flashcards
    m_flashcardsList.clear();
    m_dueFlashcardCount = 0;
    m_masteredFlashcardCount = 0;
    for (const auto &f : m_flashcards) {
        const Course *c = findCourse(f.courseId);
        const bool isDue = f.nextReviewDate.isEmpty() || f.nextReviewDate <= todayIso;
        if (isDue)
            ++m_dueFlashcardCount;
        if (f.confidence >= 3 && f.intervalDays >= 4)
            ++m_masteredFlashcardCount;

        auto previewDays = [&](int rating) {
            int nextInt = 1;
            computeSm2Step(f.easeFactor, f.intervalDays, f.reviewCount, f.lapses, rating, today,
                           nullptr, &nextInt, nullptr, nullptr, nullptr);
            return nextInt <= 0 ? tr("Today") : tr("%1d").arg(nextInt);
        };

        QVariantMap map;
        map["id"] = f.id;
        map["courseId"] = f.courseId;
        map["courseCode"] = c ? c->code : tr("General");
        map["courseColor"] = c ? c->color : "#8e8e98";
        map["front"] = f.front;
        map["back"] = f.back;
        map["sourceNoteId"] = f.sourceNoteId;
        map["confidence"] = f.confidence;
        map["easeFactor"] = f.easeFactor;
        map["intervalDays"] = f.intervalDays;
        map["lapses"] = f.lapses;
        map["nextReviewDate"] = f.nextReviewDate;
        map["reviewCount"] = f.reviewCount;
        map["isDue"] = isDue;
        map["nextIntervals"] = QVariantList{previewDays(0), previewDays(1), previewDays(2), previewDays(3)};
        m_flashcardsList.append(map);
    }

    // Alarms sorted by timeHHMM + next alarm summary
    auto sortedAlarms = m_alarms;
    std::sort(sortedAlarms.begin(), sortedAlarms.end(), [](const Alarm &a, const Alarm &b) {
        return a.timeHHMM < b.timeHHMM;
    });
    m_alarmsList.clear();
    QString nextAlarmDesc;
    int bestAlarmMinutes = 99999;
    for (const auto &a : sortedAlarms) {
        const Course *c = findCourse(a.courseId);
        QVariantMap map;
        map["id"] = a.id;
        map["title"] = a.title;
        map["timeHHMM"] = a.timeHHMM;
        map["scheduledAtIso"] = a.scheduledAtIso;
        map["repeat"] = a.repeat;
        map["courseId"] = a.courseId;
        map["courseCode"] = c ? c->code : tr("General");
        map["enabled"] = a.enabled;
        map["sound"] = a.sound;
        m_alarmsList.append(map);

        if (a.enabled) {
            const QTime at = QTime::fromString(a.timeHHMM, "HH:mm");
            if (at.isValid()) {
                int minsAway = static_cast<int>(currentTime.secsTo(at) / 60);
                if (minsAway < 0)
                    minsAway += 24 * 60;
                if (minsAway < bestAlarmMinutes) {
                    bestAlarmMinutes = minsAway;
                    const QString when = minsAway < 60
                                             ? tr("in %n min", "", minsAway)
                                             : tr("in %1h %2m").arg(minsAway / 60).arg(minsAway % 60);
                    nextAlarmDesc = QStringLiteral("%1 · %2 (%3)").arg(a.timeHHMM, a.title, when);
                }
            }
        }
    }
    m_nextAlarmSummary = nextAlarmDesc.isEmpty() ? tr("No active alarms") : nextAlarmDesc;

    // Mail Gist list (non-dismissed, priority/unread first)
    m_mailItemsList.clear();
    m_unreadMailCount = 0;
    auto mailRank = [](const QString &cat) {
        if (cat == "EXAM") return 0;
        if (cat == "DEADLINE") return 1;
        if (cat == "FACULTY") return 2;
        if (cat == "PLACEMENT") return 3;
        if (cat == "NOTICE") return 4;
        return 5;
    };
    QVector<MailItem> activeMails;
    for (const auto &m : m_mailItems) {
        if (m.dismissed)
            continue;
        if (m.unread)
            ++m_unreadMailCount;
        activeMails.append(m);
    }
    std::stable_sort(activeMails.begin(), activeMails.end(), [&](const MailItem &a, const MailItem &b) {
        if (a.unread != b.unread)
            return a.unread;
        return mailRank(a.category) < mailRank(b.category);
    });
    for (const auto &m : activeMails) {
        QVariantMap map;
        map["id"] = m.id;
        map["sender"] = m.sender;
        map["subject"] = m.subject;
        map["snippet"] = m.snippet;
        map["body"] = m.body;
        map["dateLabel"] = m.dateLabel;
        map["threadUrl"] = m.threadUrl;
        map["category"] = m.category;
        map["summary"] = m.summary.isEmpty() ? (m.snippet.isEmpty() ? m.subject : m.snippet) : m.summary;
        map["actionDateIso"] = m.actionDateIso;
        map["unread"] = m.unread;
        map["convertedToTask"] = m.convertedToTask;
        map["syllabusExtracted"] = m.syllabusExtracted;
        m_mailItemsList.append(map);
    }
    if (m_mailLastSyncedIso.isEmpty()) {
        m_mailLastSyncedLabel.clear();
    } else {
        const QDateTime dt = QDateTime::fromString(m_mailLastSyncedIso, Qt::ISODate);
        m_mailLastSyncedLabel = dt.isValid() ? dt.toString("MMM d, HH:mm") : m_mailLastSyncedIso;
    }

    emit dataChanged();
}

void Backend::primaryAction() {
    if (!m_nextSlotId.isEmpty()) {
        for (const auto &s : m_slots) {
            if (s.id == m_nextSlotId && s.lastMarkedDate != now().date().toString(Qt::ISODate)) {
                markSlotToday(s.id, "present");
                return;
            }
        }
    }
    for (const auto &t : m_tasks) {
        if (!t.completed) {
            toggleTask(t.id);
            return;
        }
    }
    setStatus(tr("Nothing pending to check off."));
}

QString Backend::addCourse(const QString &code, const QString &name, const QString &instructor,
                           const QString &instructorEmail, const QString &room, const QString &color,
                           double credits, int minAttendance, const QString &moodleCourseUrl,
                           double gradePercent, const QString &semester) {
    if (code.trimmed().isEmpty() || name.trimmed().isEmpty()) {
        setError(tr("Course code and name are required."));
        return {};
    }
    pushUndoSnapshot();
    Course c;
    c.id = makeId();
    c.code = code.trimmed();
    c.name = name.trimmed();
    c.instructor = instructor.trimmed();
    c.instructorEmail = instructorEmail.trimmed();
    c.room = room.trimmed();
    c.color = color.trimmed().isEmpty() ? pickCoursePaletteColor(m_courses.size()) : color.trimmed();
    c.credits = std::max(0.0, credits);
    c.minAttendance = std::clamp(minAttendance, 1, 100);
    c.moodleCourseUrl = moodleCourseUrl.trimmed();
    c.gradePercent = gradePercent;
    const QString cleanedSem = semester.trimmed();
    c.semester = cleanedSem.isEmpty() ? SicsrClient::extractSemesterTag(c.name) : cleanedSem;
    c.selected = true;
    m_courses.append(c);
    if (!commitMutation()) return {};
    setStatus(tr("Added course %1.").arg(c.code));
    return c.id;
}

bool Backend::updateCourse(const QString &id, const QString &code, const QString &name,
                           const QString &instructor, const QString &instructorEmail,
                           const QString &room, const QString &color, double credits,
                           int minAttendance, const QString &moodleCourseUrl,
                           double gradePercent, const QString &semester) {
    Course *c = findCourseMutable(id);
    if (!c)
        return false;
    if (code.trimmed().isEmpty() || name.trimmed().isEmpty()) {
        setError(tr("Course code and name are required."));
        return false;
    }
    pushUndoSnapshot();
    c->code = code.trimmed();
    c->name = name.trimmed();
    c->instructor = instructor.trimmed();
    c->instructorEmail = instructorEmail.trimmed();
    c->room = room.trimmed();
    c->color = color.trimmed().isEmpty() ? c->color : color.trimmed();
    c->credits = std::max(0.0, credits);
    c->minAttendance = std::clamp(minAttendance, 1, 100);
    c->moodleCourseUrl = moodleCourseUrl.trimmed();
    c->gradePercent = gradePercent;
    if (!semester.trimmed().isEmpty() || c->semester != semester.trimmed())
        c->semester = semester.trimmed();
    if (!commitMutation()) return false;
    setStatus(tr("Updated %1.").arg(c->code));
    return true;
}

bool Backend::toggleCourseSelected(const QString &id) {
    Course *c = findCourseMutable(id);
    if (!c)
        return false;
    pushUndoSnapshot();
    c->selected = !c->selected;
    if (!commitMutation()) return false;
    return true;
}

bool Backend::setCourseSemester(const QString &id, const QString &semester) {
    Course *c = findCourseMutable(id);
    if (!c)
        return false;
    const QString cleaned = semester.trimmed();
    if (c->semester == cleaned)
        return true;
    pushUndoSnapshot();
    c->semester = cleaned;
    if (!commitMutation()) return false;
    setStatus(tr("Set %1 semester to %2.").arg(c->code, cleaned.isEmpty() ? tr("Unassigned") : cleaned));
    return true;
}

void Backend::setAllCoursesSelected(bool selected, const QString &semesterFilter) {
    pushUndoSnapshot();
    bool changed = false;
    for (auto &c : m_courses) {
        if (!semesterFilter.isEmpty()) {
            const bool wantUnassigned = (semesterFilter == QLatin1String("__unassigned__"));
            if (wantUnassigned && !c.semester.isEmpty())
                continue;
            if (!wantUnassigned && c.semester.compare(semesterFilter, Qt::CaseInsensitive) != 0)
                continue;
        }
        if (c.selected != selected) {
            c.selected = selected;
            changed = true;
        }
    }
    if (!changed) {
        m_undoStack.removeLast();
        emit historyChanged();
        return;
    }
    if (!commitMutation()) return;
    setStatus(selected ? tr("Selected matching courses.") : tr("Cleared course selection."));
}

bool Backend::deleteCourse(const QString &id) {
    const int idx = std::find_if(m_courses.begin(), m_courses.end(),
                                 [&](const Course &c) { return c.id == id; }) - m_courses.begin();
    if (idx >= m_courses.size())
        return false;
    pushUndoSnapshot();
    const QString code = m_courses[idx].code;
    m_courses.removeAt(idx);
    m_slots.erase(std::remove_if(m_slots.begin(), m_slots.end(),
                                 [&](const Slot &s) { return s.courseId == id; }),
                  m_slots.end());
    m_syllabusUnits.erase(std::remove_if(m_syllabusUnits.begin(), m_syllabusUnits.end(),
                                         [&](const SyllabusUnit &u) { return u.courseId == id; }),
                          m_syllabusUnits.end());
    m_assessments.erase(std::remove_if(m_assessments.begin(), m_assessments.end(),
                                       [&](const AssessmentItem &a) { return a.courseId == id; }),
                        m_assessments.end());
    for (auto &t : m_tasks)
        if (t.courseId == id)
            t.courseId.clear();
    for (auto &d : m_documents)
        if (d.courseId == id)
            d.courseId.clear();
    for (auto &n : m_notes)
        if (n.courseId == id)
            n.courseId.clear();
    for (auto &f : m_flashcards)
        if (f.courseId == id)
            f.courseId.clear();
    if (!commitMutation()) return false;
    setStatus(tr("Removed %1.").arg(code));
    return true;
}

bool Backend::markAttendance(const QString &courseId, bool present) {
    Course *c = findCourseMutable(courseId);
    if (!c)
        return false;
    pushUndoSnapshot();
    ++c->totalClasses;
    if (present)
        ++c->attended;
    if (!commitMutation()) return false;
    setStatus(present ? tr("Marked present for %1.").arg(c->code)
                      : tr("Marked absent for %1.").arg(c->code));
    return true;
}

bool Backend::setAttendance(const QString &courseId, int attended, int total) {
    Course *c = findCourseMutable(courseId);
    if (!c)
        return false;
    pushUndoSnapshot();
    c->attended = std::max(0, attended);
    c->totalClasses = std::max(c->attended, total);
    if (!commitMutation()) return false;
    return true;
}

QString Backend::currentDateIso() const {
    return now().date().toString(Qt::ISODate);
}

int Backend::currentMinuteOfDay() const {
    const QTime t = now().time();
    return t.hour() * 60 + t.minute();
}

QVariantMap Backend::simulateAttendance(const QString &courseId, int deltaAttend, int deltaMiss) const {
    const Course *c = findCourse(courseId);
    if (!c)
        return {};
    const int da = std::max(0, deltaAttend);
    const int dm = std::max(0, deltaMiss);
    if (!attendanceCountsKnown(*c)) return {{"unavailable", tr("Session counts are required for attendance projections.")}};
    const int projAttended = attendanceAttended(*c) + da;
    const int projTotal = attendanceTotal(*c) + da + dm;
    const double pct = projTotal > 0 ? (100.0 * projAttended / projTotal) : 100.0;
    const int skip = safeSkipCount(projAttended, projTotal, c->minAttendance);
    const int need = mustAttendCount(projAttended, projTotal, c->minAttendance);
    return {
        {"attended", projAttended},
        {"totalClasses", projTotal},
        {"attendancePercent", pct},
        {"safeToSkip", skip},
        {"mustAttend", need},
        {"meetsTarget", need == 0 && (projTotal == 0 || pct + 1e-9 >= c->minAttendance)}
    };
}

QString Backend::addAssessment(const QString &courseId, const QString &title,
                               double earned, double maxScore, double weight) {
    if (!findCourse(courseId)) {
        setError(tr("Pick a valid course for the assessment."));
        return {};
    }
    const QString clean = title.trimmed();
    if (clean.isEmpty() || maxScore <= 0.0 || weight < 0.0) {
        setError(tr("Provide an assessment title, positive max score, and non-negative weight."));
        return {};
    }
    pushUndoSnapshot();
    AssessmentItem item;
    item.id = makeId();
    item.courseId = courseId;
    item.title = clean;
    item.earned = std::clamp(earned, 0.0, maxScore);
    item.maxScore = maxScore;
    item.weight = std::clamp(weight, 0.0, 100.0);
    m_assessments.append(item);
    if (!commitMutation()) return {};
    setStatus(tr("Added assessment %1.").arg(clean));
    return item.id;
}

bool Backend::deleteAssessment(const QString &assessmentId) {
    for (int i = 0; i < m_assessments.size(); ++i) {
        if (m_assessments[i].id == assessmentId) {
            pushUndoSnapshot();
            m_assessments.removeAt(i);
            if (!commitMutation()) return false;
            setStatus(tr("Removed assessment."));
            return true;
        }
    }
    return false;
}

QVariantMap Backend::requiredScoreForTarget(const QString &courseId, double targetPercent) const {
    const double target = std::clamp(targetPercent, 0.0, 100.0);
    double earnedWeighted = 0.0;
    double coveredWeight = 0.0;
    for (const auto &a : m_assessments) {
        if (a.courseId == courseId && a.maxScore > 0.0 && a.weight > 0.0) {
            earnedWeighted += (100.0 * a.earned / a.maxScore) * (a.weight / 100.0);
            coveredWeight += a.weight;
        }
    }
    const double currentAvg = coveredWeight > 0.0 ? (earnedWeighted * 100.0 / coveredWeight) : -1.0;
    const double remainingWeight = std::max(0.0, 100.0 - coveredWeight);
    double neededPct = 0.0;
    bool achievable = true;
    if (remainingWeight <= 0.0) {
        neededPct = 0.0;
        achievable = earnedWeighted + 1e-6 >= target;
    } else {
        neededPct = (target - earnedWeighted) * 100.0 / remainingWeight;
        achievable = neededPct <= 100.0 + 1e-6;
    }
    return {
        {"currentWeightedPercent", currentAvg},
        {"coveredWeightPercent", coveredWeight},
        {"remainingWeightPercent", remainingWeight},
        {"neededPercent", std::max(0.0, neededPct)},
        {"achievable", achievable}
    };
}

QString Backend::addSlot(const QString &courseId, int dayOfWeek, const QString &startTime,
                         const QString &endTime, const QString &room, const QString &kind,
                         const QString &dateIso) {
    if (!findCourse(courseId)) {
        setError(tr("Pick a valid course for the timetable slot."));
        return {};
    }
    const QTime start = QTime::fromString(startTime.trimmed(), "HH:mm");
    const QTime end = QTime::fromString(endTime.trimmed(), "HH:mm");
    if (!start.isValid() || !end.isValid() || end <= start) {
        setError(tr("Use HH:mm times with end after start."));
        return {};
    }
    pushUndoSnapshot();
    Slot s;
    s.id = makeId();
    s.courseId = courseId;
    const QDate parsedDate = dateIso.trimmed().isEmpty() ? QDate() : QDate::fromString(dateIso.trimmed(), Qt::ISODate);
    s.dayOfWeek = parsedDate.isValid() ? parsedDate.dayOfWeek() : std::clamp(dayOfWeek, 1, 7);
    s.startTime = start.toString("HH:mm");
    s.endTime = end.toString("HH:mm");
    s.room = room.trimmed();
    s.kind = kind.trimmed().isEmpty() ? "Lecture" : kind.trimmed();
    s.dateIso = parsedDate.isValid() ? parsedDate.toString(Qt::ISODate) : QString();
    m_slots.append(s);
    if (!commitMutation()) return {};
    setStatus(tr("Added timetable slot."));
    return s.id;
}

QVariantList Backend::slotsForWeek(const QString &mondayIso) const {
    QDate monday = QDate::fromString(mondayIso.trimmed(), Qt::ISODate);
    if (!monday.isValid()) {
        const QDate today = now().date();
        monday = today.addDays(-(today.dayOfWeek() - 1));
    } else if (monday.dayOfWeek() != 1) {
        monday = monday.addDays(-(monday.dayOfWeek() - 1));
    }
    const QDate sunday = monday.addDays(6);

    QVariantList result;
    for (const auto &v : m_slotsList) {
        const QVariantMap map = v.toMap();
        const QString dIso = map.value("dateIso").toString();
        if (dIso.isEmpty()) {
            result.append(map);
        } else {
            const QDate d = QDate::fromString(dIso, Qt::ISODate);
            if (d.isValid() && d >= monday && d <= sunday)
                result.append(map);
        }
    }
    return result;
}

bool Backend::deleteSlot(const QString &slotId) {
    const int before = m_slots.size();
    Slot target;
    for (const auto &s : m_slots)
        if (s.id == slotId)
            target = s;
    if (target.id.isEmpty())
        return false;
    pushUndoSnapshot();
    m_slots.erase(std::remove_if(m_slots.begin(), m_slots.end(),
                                 [&](const Slot &s) { return s.id == slotId; }),
                  m_slots.end());
    if (m_slots.size() == before)
        return false;
    if (!commitMutation()) return false;
    setStatus(tr("Removed timetable slot."));
    return true;
}

bool Backend::markSlotToday(const QString &slotId, const QString &status) {
    if (status != "present" && status != "absent" && status != "cancelled")
        return false;
    Slot *slot = nullptr;
    for (auto &s : m_slots)
        if (s.id == slotId) {
            slot = &s;
            break;
        }
    if (!slot)
        return false;
    Course *course = findCourseMutable(slot->courseId);
    if (!course)
        return false;

    const QString todayIso = now().date().toString(Qt::ISODate);
    const QString prev = (slot->lastMarkedDate == todayIso) ? slot->lastMarkedStatus : QString();
    if (prev == status)
        return true;

    pushUndoSnapshot();
    if (prev == "present") {
        course->attended = std::max(0, course->attended - 1);
        course->totalClasses = std::max(course->attended, course->totalClasses - 1);
    } else if (prev == "absent") {
        course->totalClasses = std::max(course->attended, course->totalClasses - 1);
    }

    if (status == "present") {
        ++course->attended;
        ++course->totalClasses;
    } else if (status == "absent") {
        ++course->totalClasses;
    }
    slot->lastMarkedDate = todayIso;
    slot->lastMarkedStatus = status;
    if (!commitMutation()) return false;
    setStatus(tr("%1 marked %2.").arg(course->code, status));
    return true;
}

QString Backend::addTask(const QString &courseId, const QString &title, const QString &kind,
                         const QString &dueIso, const QString &url, const QString &notes) {
    if (title.trimmed().isEmpty()) {
        setError(tr("Task title is required."));
        return {};
    }
    pushUndoSnapshot();
    Task t;
    t.id = makeId();
    t.courseId = courseId;
    t.title = title.trimmed();
    t.kind = kind.trimmed().isEmpty() ? "Assignment" : kind.trimmed();
    t.dueIso = dueIso.trimmed();
    t.url = url.trimmed();
    t.notes = notes.trimmed();
    m_tasks.append(t);
    if (!commitMutation()) return {};
    setStatus(tr("Added %1.").arg(t.title));
    return t.id;
}

bool Backend::toggleTask(const QString &taskId) {
    for (auto &t : m_tasks) {
        if (t.id == taskId) {
            pushUndoSnapshot();
            t.completed = !t.completed;
            if (!commitMutation()) return false;
            setStatus(t.completed ? tr("Completed %1.").arg(t.title)
                                  : tr("Reopened %1.").arg(t.title));
            return true;
        }
    }
    return false;
}

bool Backend::deleteTask(const QString &taskId) {
    for (int i = 0; i < m_tasks.size(); ++i) {
        if (m_tasks[i].id == taskId) {
            pushUndoSnapshot();
            const QString title = m_tasks[i].title;
            m_tasks.removeAt(i);
            if (!commitMutation()) return false;
            setStatus(tr("Deleted %1.").arg(title));
            return true;
        }
    }
    return false;
}

QString Backend::addDocument(const QString &courseId, const QString &title,
                             const QString &pathOrUrl, const QString &kind,
                             const QString &folder, const QString &examTerm) {
    const QString cleaned = pathOrUrl.trimmed();
    if (cleaned.isEmpty()) {
        setError(tr("Document path or URL is required."));
        return {};
    }
    pushUndoSnapshot();
    Document d;
    d.id = makeId();
    d.courseId = courseId;
    d.title = title.trimmed().isEmpty() ? QFileInfo(cleaned).fileName() : title.trimmed();
    d.pathOrUrl = cleaned;
    d.kind = kind.trimmed().isEmpty() ? "Slides" : kind.trimmed();
    d.folder = folder.trimmed().isEmpty() ? defaultFolderForKind(d.kind) : folder.trimmed();
    d.examTerm = examTerm.trimmed();
    d.addedIso = now().toString(Qt::ISODate);
    m_documents.append(d);
    if (!commitMutation()) return {};
    setStatus(tr("Attached %1.").arg(d.title));
    return d.id;
}

void Backend::pickAndAddDocument(const QString &courseId, const QString &kind,
                                   const QString &folder, const QString &examTerm) {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFile(tr("Attach Course Document"),
                       tr("Documents (*.pdf *.md *.txt *.docx *.pptx *.csv)"),
                       "*.pdf *.md *.txt *.docx *.pptx *.csv *",
                       [this, courseId, kind, folder, examTerm](const QString &path, const QString &err) {
                           if (!err.isEmpty()) {
                               setError(err);
                               return;
                           }
                           if (path.isEmpty())
                               return;
                           addDocument(courseId, QFileInfo(path).fileName(), path, kind, folder, examTerm);
                       });
}

void Backend::pickAndAddFolder(const QString &courseId, const QString &folder) {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFolder(tr("Link Past Papers / Course Folder"),
                         [this, courseId, folder](const QString &dirPath, const QString &err) {
                             if (!err.isEmpty()) {
                                 setError(err);
                                 return;
                             }
                             if (dirPath.isEmpty())
                                 return;
                             scanFolderIntoDocuments(courseId, dirPath, folder);
                         });
}

int Backend::scanFolderIntoDocuments(const QString &courseId, const QString &dirPath,
                                     const QString &folder) {
    QFileInfo dirInfo(dirPath);
    if (!dirInfo.exists() || !dirInfo.isDir()) {
        setError(tr("Folder not found: %1").arg(dirPath));
        return 0;
    }

    QSet<QString> existingPaths;
    for (const auto &d : m_documents)
        existingPaths.insert(d.pathOrUrl);

    pushUndoSnapshot();
    const QString targetFolder = folder.trimmed().isEmpty() ? QStringLiteral("Past Papers") : folder.trimmed();
    const QString stamp = now().toString(Qt::ISODate);
    int added = 0;

    if (!existingPaths.contains(dirPath)) {
        Document folderDoc;
        folderDoc.id = makeId();
        folderDoc.courseId = courseId;
        folderDoc.title = dirInfo.fileName().isEmpty() ? dirPath : dirInfo.fileName();
        folderDoc.pathOrUrl = dirPath;
        folderDoc.kind = "Folder";
        folderDoc.folder = targetFolder;
        folderDoc.addedIso = stamp;
        m_documents.append(folderDoc);
        existingPaths.insert(dirPath);
        ++added;
    }

    QDirIterator it(dirPath, QStringList() << "*.pdf" << "*.md" << "*.txt", QDir::Files,
                    QDirIterator::Subdirectories);
    int scannedLimit = 0;
    while (it.hasNext() && scannedLimit < 100) {
        const QString filePath = it.next();
        ++scannedLimit;
        if (existingPaths.contains(filePath))
            continue;
        Document doc;
        doc.id = makeId();
        doc.courseId = courseId;
        doc.title = QFileInfo(filePath).fileName();
        doc.pathOrUrl = filePath;
        doc.kind = targetFolder == "Past Papers" ? "Paper" : "PDF";
        doc.folder = targetFolder;
        doc.addedIso = stamp;
        m_documents.append(doc);
        existingPaths.insert(filePath);
        ++added;
    }

    if (added > 0) {
        if (!commitMutation()) return 0;
        setStatus(tr("Indexed %n items from folder.", "", added));
    } else {
        m_undoStack.removeLast();
        emit historyChanged();
        setStatus(tr("Folder already synced."));
    }
    return added;
}

void Backend::pickAndOpenPdf(const QString &courseId) {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFile(tr("Open PDF Side-by-Side"),
                       tr("PDF Documents (*.pdf)"),
                       "*.pdf",
                       [this, courseId](const QString &path, const QString &err) {
                           if (!err.isEmpty()) {
                               setError(err);
                               return;
                           }
                           if (path.isEmpty())
                               return;
                           const QString title = QFileInfo(path).fileName();
                           emit openPdfRequested(path, title, courseId);
                       });
}

bool Backend::openDocument(const QString &docId) {
    for (const auto &d : m_documents) {
        if (d.id == docId) {
            const QUrl url(d.pathOrUrl);
            if (isAllowedExternalScheme(url)) {
                emit openPortalRequested(d.pathOrUrl, "custom");
                return true;
            }
            if (!QFileInfo::exists(d.pathOrUrl)) {
                setError(tr("File not found: %1").arg(d.pathOrUrl));
                return false;
            }
            if (d.pathOrUrl.endsWith(".pdf", Qt::CaseInsensitive)) {
                emit openPdfRequested(d.pathOrUrl, d.title, d.courseId);
                return true;
            }
            return QDesktopServices::openUrl(QUrl::fromLocalFile(d.pathOrUrl));
        }
    }
    return false;
}

bool Backend::deleteDocument(const QString &docId) {
    for (int i = 0; i < m_documents.size(); ++i) {
        if (m_documents[i].id == docId) {
            pushUndoSnapshot();
            m_documents.removeAt(i);
            if (!commitMutation()) return false;
            setStatus(tr("Removed document link."));
            return true;
        }
    }
    return false;
}

QVector<QPair<QString, QString>> Backend::extractFlashcardsFromMarkdown(const QString &markdown) {
    QVector<QPair<QString, QString>> cards;
    const QStringList lines = markdown.split('\n');
    QString pendingQ;
    QString pendingA;

    auto flushQA = [&]() {
        const QString q = pendingQ.trimmed();
        const QString a = pendingA.trimmed();
        if (!q.isEmpty() && !a.isEmpty())
            cards.append({q, a});
        pendingQ.clear();
        pendingA.clear();
    };

    for (const QString &rawLine : lines) {
        const QString line = rawLine.trimmed();
        if (line.startsWith("Q:", Qt::CaseInsensitive)) {
            flushQA();
            pendingQ = line.mid(2).trimmed();
            continue;
        }
        if (line.startsWith("A:", Qt::CaseInsensitive) && !pendingQ.isEmpty()) {
            pendingA = line.mid(2).trimmed();
            continue;
        }
        if (!pendingA.isEmpty()) {
            if (line.isEmpty()) {
                flushQA();
            } else {
                pendingA.append('\n').append(line);
            }
            continue;
        }
        if (!pendingQ.isEmpty() && line.isEmpty()) {
            pendingQ.clear();
            continue;
        }

        const int sepIdx = line.indexOf("::");
        if (sepIdx > 0 && !line.contains("http://") && !line.contains("https://")) {
            const QString front = line.left(sepIdx).trimmed();
            const QString back = line.mid(sepIdx + 2).trimmed();
            if (!front.isEmpty() && !back.isEmpty())
                cards.append({front, back});
        }
    }
    flushQA();
    return cards;
}

void Backend::syncNoteFlashcards(const Note &note) {
    const auto extracted = extractFlashcardsFromMarkdown(note.body);

    // Preserve review state for unchanged fronts from this note.
    QHash<QString, Flashcard> oldByFront;
    for (const auto &f : m_flashcards) {
        if (f.sourceNoteId == note.id)
            oldByFront.insert(f.front, f);
    }

    m_flashcards.erase(std::remove_if(m_flashcards.begin(), m_flashcards.end(),
                                      [&](const Flashcard &f) { return f.sourceNoteId == note.id; }),
                       m_flashcards.end());

    for (const auto &pair : extracted) {
        Flashcard f;
        if (oldByFront.contains(pair.first)) {
            f = oldByFront.value(pair.first);
            f.back = pair.second;
            f.courseId = note.courseId;
        } else {
            f.id = makeId();
            f.courseId = note.courseId;
            f.front = pair.first;
            f.back = pair.second;
            f.sourceNoteId = note.id;
            f.nextReviewDate = now().date().toString(Qt::ISODate);
        }
        m_flashcards.append(f);
    }
}

QString Backend::notePreviewHtml(const QString &markdown, const QString &fontFamily) const {
    QTextDocument document;
    QFont font(fontFamily);
    font.setPixelSize(15);
    document.setDefaultFont(font);
    document.setMarkdown(markdown, QTextDocument::MarkdownFeatures(QTextDocument::MarkdownDialectGitHub) | QTextDocument::MarkdownNoHTML);
    for (QTextBlock block = document.begin(); block.isValid(); block = block.next()) {
        QTextCursor cursor(block);
        auto format = block.blockFormat();
        format.setLineHeight(160, QTextBlockFormat::ProportionalHeight);
        if (format.headingLevel() > 0) {
            format.setTopMargin(block == document.begin() ? 0 : 24);
            format.setBottomMargin(12);
            cursor.setPosition(block.position() + block.length() - 1, QTextCursor::KeepAnchor);
            QTextCharFormat heading;
            heading.setFontWeight(QFont::DemiBold);
            cursor.mergeCharFormat(heading);
        }
        cursor.setBlockFormat(format);
    }
    return document.toHtml();
}

int Backend::countDraftFlashcards(const QString &markdown) const {
    return extractFlashcardsFromMarkdown(markdown).size();
}

void Backend::appendToNoteOrCreate(const QString &courseId, const QString &title, const QString &snippet) {
    const QString cleanSnippet = snippet.trimmed();
    if (cleanSnippet.isEmpty())
        return;
    const QString cleanTitle = title.trimmed().isEmpty() ? tr("Research Clips") : title.trimmed();
    for (const auto &n : m_notes) {
        if (n.courseId == courseId && n.title.compare(cleanTitle, Qt::CaseInsensitive) == 0) {
            const QString combined = n.body.trimmed().isEmpty()
                                         ? cleanSnippet
                                         : (n.body + QStringLiteral("\n\n---\n\n") + cleanSnippet);
            saveNote(n.id, courseId, n.title, combined);
            return;
        }
    }
    saveNote({}, courseId, cleanTitle, cleanSnippet);
}

QString Backend::saveNote(const QString &noteId, const QString &courseId,
                          const QString &title, const QString &body) {
    return saveNoteAndConsumeDraft(noteId, courseId, title, body, {});
}

QString Backend::saveNoteAndConsumeDraft(const QString &noteId, const QString &courseId,
                                        const QString &title, const QString &body, const QString &draftId) {
    if (title.trimmed().isEmpty() && body.trimmed().isEmpty()) {
        setError(tr("Write a title or note body before saving."));
        return {};
    }
    const auto previousNotes = m_notes;
    const auto previousCards = m_flashcards;
    const auto previousDrafts = m_bluDrafts;
    const auto previousUndo = m_undoStack;
    const auto previousRedo = m_redoStack;
    pushUndoSnapshot();
    if (!draftId.isEmpty()) {
        for (int i = 0; i < m_bluDrafts.size(); ++i) {
            if (m_bluDrafts.at(i).toMap().value("id").toString() != draftId) continue;
            m_bluDrafts.removeAt(i);
            break;
        }
    }
    const auto persist = [&] {
        if (saveToDisk()) { rebuildDerivedState(); emit settingsChanged(); return true; }
        m_notes = previousNotes;
        m_flashcards = previousCards;
        m_bluDrafts = previousDrafts;
        m_undoStack = previousUndo;
        m_redoStack = previousRedo;
        emit historyChanged();
        return false;
    };
    const QString stamp = now().toString(Qt::ISODate);
    for (auto &n : m_notes) {
        if (!noteId.isEmpty() && n.id == noteId) {
            n.courseId = courseId;
            n.title = title.trimmed().isEmpty() ? tr("Untitled Note") : title.trimmed();
            n.body = body;
            n.updatedIso = stamp;
            syncNoteFlashcards(n);
            if (!persist()) return {};
            setStatus(tr("Saved note."));
            return n.id;
        }
    }
    Note n;
    n.id = makeId();
    n.courseId = courseId;
    n.title = title.trimmed().isEmpty() ? tr("Untitled Note") : title.trimmed();
    n.body = body;
    n.updatedIso = stamp;
    m_notes.prepend(n);
    syncNoteFlashcards(n);
    if (!persist()) return {};
    setStatus(tr("Created note."));
    return n.id;
}

bool Backend::togglePinNote(const QString &noteId) {
    for (auto &n : m_notes) {
        if (n.id == noteId) {
            pushUndoSnapshot();
            n.pinned = !n.pinned;
            if (!commitMutation()) return false;
            return true;
        }
    }
    return false;
}

bool Backend::deleteNote(const QString &noteId) {
    for (int i = 0; i < m_notes.size(); ++i) {
        if (m_notes[i].id == noteId) {
            pushUndoSnapshot();
            m_notes.removeAt(i);
            m_flashcards.erase(std::remove_if(m_flashcards.begin(), m_flashcards.end(),
                                              [&](const Flashcard &f) { return f.sourceNoteId == noteId; }),
                               m_flashcards.end());
            if (!commitMutation()) return false;
            setStatus(tr("Deleted note."));
            return true;
        }
    }
    return false;
}

void Backend::exportNoteMarkdown(const QString &noteId) {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    const Note *target = nullptr;
    for (const auto &n : m_notes)
        if (n.id == noteId)
            target = &n;
    if (!target)
        return;

    const QString suggested = QString(target->title).replace(QRegularExpression("[^a-zA-Z0-9_-]+"), "_") + ".md";
    const QString content = QStringLiteral("# %1\n\n%2\n").arg(target->title, target->body);
    m_picker->saveFile(tr("Export Note as Markdown"), suggested, tr("Markdown (*.md)"), "*.md",
                       [this, content](const QString &path, const QString &err) {
                           if (!err.isEmpty()) {
                               setError(err);
                               return;
                           }
                           if (path.isEmpty())
                               return;
                           QSaveFile out(path);
                           if (!out.open(QIODevice::WriteOnly)) {
                               setError(out.errorString());
                               return;
                           }
                           out.write(content.toUtf8());
                           if (!out.commit()) {
                               setError(out.errorString());
                               return;
                           }
                           setStatus(tr("Exported note to %1.").arg(QFileInfo(path).fileName()));
                       });
}

// Syllabus Tracker
QString Backend::addSyllabusUnit(const QString &courseId, const QString &title, const QString &topics) {
    if (title.trimmed().isEmpty()) {
        setError(tr("Unit title is required."));
        return {};
    }
    pushUndoSnapshot();
    int maxOrder = 0;
    for (const auto &u : m_syllabusUnits)
        if (u.courseId == courseId)
            maxOrder = std::max(maxOrder, u.order);

    SyllabusUnit u;
    u.id = makeId();
    u.courseId = courseId;
    u.title = title.trimmed();
    u.topics = topics.trimmed();
    u.status = "todo";
    u.order = maxOrder + 1;
    m_syllabusUnits.append(u);
    if (!commitMutation()) return {};
    setStatus(tr("Added syllabus unit."));
    return u.id;
}

int Backend::bulkAddSyllabusUnits(const QString &courseId, const QString &multilineText) {
    const QStringList lines = multilineText.split('\n', Qt::SkipEmptyParts);
    if (lines.isEmpty())
        return 0;
    pushUndoSnapshot();
    int maxOrder = 0;
    for (const auto &u : m_syllabusUnits)
        if (u.courseId == courseId)
            maxOrder = std::max(maxOrder, u.order);

    int added = 0;
    for (const QString &raw : lines) {
        const QString clean = raw.trimmed();
        if (clean.isEmpty())
            continue;
        SyllabusUnit u;
        u.id = makeId();
        u.courseId = courseId;
        const int sep = clean.indexOf(':');
        if (sep > 0 && sep < 40) {
            u.title = clean.left(sep).trimmed();
            u.topics = clean.mid(sep + 1).trimmed();
        } else {
            u.title = clean;
        }
        u.status = "todo";
        u.order = ++maxOrder;
        m_syllabusUnits.append(u);
        ++added;
    }
    if (added > 0) {
        if (!commitMutation()) return 0;
        setStatus(tr("Added %n syllabus units.", "", added));
    } else {
        m_undoStack.removeLast();
        emit historyChanged();
    }
    return added;
}

bool Backend::cycleSyllabusStatus(const QString &unitId) {
    for (const auto &u : m_syllabusUnits) {
        if (u.id == unitId) {
            const QString next = u.status == "todo" ? "doing"
                               : (u.status == "doing" ? "done" : "todo");
            return setSyllabusStatus(unitId, next);
        }
    }
    return false;
}

bool Backend::setSyllabusStatus(const QString &unitId, const QString &status) {
    if (status != "todo" && status != "doing" && status != "done")
        return false;
    for (auto &u : m_syllabusUnits) {
        if (u.id == unitId) {
            if (u.status == status)
                return true;
            pushUndoSnapshot();
            u.status = status;
            if (!commitMutation()) return false;
            return true;
        }
    }
    return false;
}

bool Backend::deleteSyllabusUnit(const QString &unitId) {
    for (int i = 0; i < m_syllabusUnits.size(); ++i) {
        if (m_syllabusUnits[i].id == unitId) {
            pushUndoSnapshot();
            m_syllabusUnits.removeAt(i);
            if (!commitMutation()) return false;
            setStatus(tr("Removed syllabus unit."));
            return true;
        }
    }
    return false;
}

// Markdown Flashcards
QString Backend::addFlashcard(const QString &courseId, const QString &front,
                              const QString &back, const QString &sourceNoteId) {
    if (front.trimmed().isEmpty() || back.trimmed().isEmpty()) {
        setError(tr("Both front and back are required for a flashcard."));
        return {};
    }
    pushUndoSnapshot();
    Flashcard f;
    f.id = makeId();
    f.courseId = courseId;
    f.front = front.trimmed();
    f.back = back.trimmed();
    f.sourceNoteId = sourceNoteId;
    f.nextReviewDate = now().date().toString(Qt::ISODate);
    m_flashcards.append(f);
    if (!commitMutation()) return {};
    setStatus(tr("Added flashcard."));
    return f.id;
}

bool Backend::reviewFlashcard(const QString &cardId, int rating) {
    for (auto &f : m_flashcards) {
        if (f.id == cardId) {
            pushUndoSnapshot();
            const QDate today = now().date();
            double nextEase = f.easeFactor;
            int nextInterval = f.intervalDays;
            int nextConf = f.confidence;
            int nextLapses = f.lapses;
            QDate nextDue = today;
            computeSm2Step(f.easeFactor, f.intervalDays, f.reviewCount, f.lapses, rating, today,
                           &nextEase, &nextInterval, &nextConf, &nextLapses, &nextDue);
            ++f.reviewCount;
            f.easeFactor = nextEase;
            f.intervalDays = nextInterval;
            f.confidence = nextConf;
            f.lapses = nextLapses;
            f.nextReviewDate = nextDue.toString(Qt::ISODate);
            if (!commitMutation()) return false;
            return true;
        }
    }
    return false;
}

bool Backend::deleteFlashcard(const QString &cardId) {
    for (int i = 0; i < m_flashcards.size(); ++i) {
        if (m_flashcards[i].id == cardId) {
            pushUndoSnapshot();
            m_flashcards.removeAt(i);
            if (!commitMutation()) return false;
            setStatus(tr("Deleted flashcard."));
            return true;
        }
    }
    return false;
}

// Alarms
QString Backend::addAlarm(const QString &title, const QString &timeHHMM,
                          const QString &repeat, const QString &courseId) {
    const QTime t = QTime::fromString(timeHHMM.trimmed(), "HH:mm");
    if (title.trimmed().isEmpty() || !t.isValid()) {
        setError(tr("Alarm title and valid HH:mm time are required."));
        return {};
    }
    pushUndoSnapshot();
    Alarm a;
    a.id = makeId();
    a.title = title.trimmed();
    a.timeHHMM = t.toString("HH:mm");
    a.repeat = repeat.trimmed().isEmpty() ? "daily" : repeat.trimmed();
    a.courseId = courseId;
    a.enabled = true;
    a.sound = true;
    m_alarms.append(a);
    if (!commitMutation()) return {};
    setStatus(tr("Set alarm for %1.").arg(a.timeHHMM));
    return a.id;
}

bool Backend::toggleAlarm(const QString &alarmId) {
    for (auto &a : m_alarms) {
        if (a.id == alarmId) {
            pushUndoSnapshot();
            a.enabled = !a.enabled;
            if (!commitMutation()) return false;
            return true;
        }
    }
    return false;
}

bool Backend::deleteAlarm(const QString &alarmId) {
    for (int i = 0; i < m_alarms.size(); ++i) {
        if (m_alarms[i].id == alarmId) {
            pushUndoSnapshot();
            m_alarms.removeAt(i);
            if (!commitMutation()) return false;
            setStatus(tr("Deleted alarm."));
            return true;
        }
    }
    return false;
}

void Backend::stopAlarmLoop() {
    m_alarmChimeTimer.stop();
    m_alarmPlayer.stop();
}

void Backend::triggerAlarmOverlay(const QString &id, const QString &title, const QString &subtitle,
                                  const QString &kind, bool playSound) {
    m_activeAlarm.clear();
    m_activeAlarm["id"] = id;
    m_activeAlarm["title"] = title;
    m_activeAlarm["subtitle"] = subtitle;
    m_activeAlarm["kind"] = kind;
    m_activeAlarm["soundProfile"] = m_alarmSoundProfile;
    m_activeAlarm["timeLabel"] = now().toString("HH:mm");
    emit alarmChanged();
    emit alarmTakeoverRequested(true);

    if (playSound && (m_alarmSoundEnabled || id == "test-alarm")) {
        m_alarmPlayer.setSoundProfile(m_alarmSoundProfile);
        m_alarmPlayer.setVolume(m_alarmVolumePercent / 100.0);
        m_alarmPlayer.ensureChimeFile(false);
        m_alarmPlayer.playChime();
        m_alarmChimeTimer.start();
    } else {
        m_alarmChimeTimer.stop();
    }
    if (m_notificationsEnabled)
        dispatchNotification(title, subtitle, "critical");
}

void Backend::dismissActiveAlarm() {
    stopAlarmLoop();
    if (m_activeAlarm.isEmpty())
        return;
    m_activeAlarm.clear();
    emit alarmChanged();
    emit alarmTakeoverRequested(false);
}

void Backend::snoozeActiveAlarm(int minutes) {
    stopAlarmLoop();
    if (m_activeAlarm.isEmpty())
        return;
    const QString id = m_activeAlarm.value("id").toString();
    const QString title = m_activeAlarm.value("title").toString();
    const int mins = std::clamp(minutes, 1, 60);
    const QDateTime target = now().addSecs(mins * 60);

    bool found = false;
    for (auto &a : m_alarms) {
        if (a.id == id) {
            a.snoozedUntilIso = target.toString(Qt::ISODate);
            found = true;
            break;
        }
    }
    if (!found) {
        Alarm snooze;
        snooze.id = makeId();
        snooze.title = title;
        snooze.timeHHMM = target.time().toString("HH:mm");
        snooze.repeat = "once";
        snooze.enabled = true;
        snooze.sound = true;
        m_alarms.append(snooze);
    }
    if (!commitMutation()) return;
    m_activeAlarm.clear();
    emit alarmChanged();
    emit alarmTakeoverRequested(false);
    setStatus(tr("Snoozed for %n min.", "", mins));
}

void Backend::triggerTestAlarm() {
    triggerAlarmOverlay("test-alarm",
                        tr("Study Alarm Test"),
                        tr("Sapphire alarm chime & urgent reminder check."),
                        "alarm",
                        true);
}

void Backend::logStudySession(const QString &courseId, int minutes) {
    if (minutes <= 0)
        return;
    const QDateTime cur = now();
    const QString todayIso = cur.date().toString(Qt::ISODate);
    if (m_focusDate != todayIso) {
        m_focusDate = todayIso;
        m_focusMinutesToday = 0;
    }
    m_focusMinutesToday += minutes;

    StudySession ss;
    ss.id = makeId();
    ss.courseId = courseId;
    ss.dateIso = todayIso;
    ss.minutes = minutes;
    ss.completedAtIso = cur.toString(Qt::ISODate);
    ss.taskId = m_focusTaskId;
    m_studySessions.append(ss);

    rebuildDerivedState();
    saveToDisk();
    emit focusChanged();
}

// SICSR Timetable Sync
void Backend::fetchSicsrBatches() {
    if (m_busy)
        return;
    m_busy = true;
    emit busyChanged();
    SicsrClient::fetchBatchOptions(&m_network, this,
                                   [this](const QVector<SicsrClient::BatchOption> &opts, const QString &err) {
        m_busy = false;
        emit busyChanged();
        if (!err.isEmpty()) {
            setError(tr("SICSR batch fetch failed: %1").arg(err));
            return;
        }
        m_sicsrAvailableBatches.clear();
        for (const auto &o : opts) {
            QVariantMap m;
            m["code"] = o.code;
            m["label"] = o.label;
            m_sicsrAvailableBatches.append(m);
        }
        saveToDisk();
        emit settingsChanged();
        setStatus(tr("Loaded %n SICSR batches.", "", opts.size()));
    });
}

void Backend::toggleSicsrBatch(const QString &code) {
    if (code.isEmpty())
        return;
    if (m_sicsrBatches.contains(code))
        m_sicsrBatches.removeAll(code);
    else
        m_sicsrBatches.append(code);
    saveToDisk();
    emit settingsChanged();
}

void Backend::syncSicsrTimetable(const QString &rangeOverride) {
    if (m_sicsrBatches.isEmpty()) {
        setError(tr("Pick your SICSR batch/division in Settings (P) first."));
        return;
    }
    if (m_busy)
        return;

    const QString range = rangeOverride.isEmpty() ? m_sicsrSyncRange : rangeOverride;
    const QDate today = now().date();
    QDate fromDate;
    QDate toDate;
    if (range == "week") {
        fromDate = today.addDays(-(today.dayOfWeek() - 1));
        toDate = fromDate.addDays(6);
    } else {
        fromDate = today.addDays(-120);
        toDate = today.addDays(60);
    }

    QStringList codes = m_sicsrBatches;
    if (!codes.contains("x"))
        codes.append("x"); // Always include EXAM bookings

    m_busy = true;
    emit busyChanged();
    SicsrClient::fetchWeekTimetable(&m_network, this, codes, fromDate, toDate,
                                    [this, range, today](const QVector<SicsrClient::MrbsEntry> &entries, const QString &err) {
        m_busy = false;
        emit busyChanged();
        if (!err.isEmpty()) {
            setError(tr("SICSR timetable sync failed: %1").arg(err));
            return;
        }
        if (entries.isEmpty()) {
            setStatus(tr("No SICSR bookings found in %1 window.").arg(range));
            return;
        }

        if (range == "latest") {
            // Find the latest ISO week that has non-exam class entries, plus keep upcoming EXAMs.
            int bestYear = -1;
            int bestWeek = -1;
            for (const auto &e : entries) {
                if (e.isExam || e.typeLabel.compare("BREAK", Qt::CaseInsensitive) == 0
                    || e.courseTitle.compare("BREAK", Qt::CaseInsensitive) == 0)
                    continue;
                int wy = 0;
                const int wn = e.startTime.date().weekNumber(&wy);
                if (wy > bestYear || (wy == bestYear && wn > bestWeek)) {
                    bestYear = wy;
                    bestWeek = wn;
                }
            }

            QVector<SicsrClient::MrbsEntry> filtered;
            for (const auto &e : entries) {
                if (e.isExam) {
                    if (e.startTime.date() >= today.addDays(-1))
                        filtered.append(e);
                    continue;
                }
                int wy = 0;
                const int wn = e.startTime.date().weekNumber(&wy);
                if (wy == bestYear && wn == bestWeek)
                    filtered.append(e);
            }
            if (filtered.isEmpty()) {
                setStatus(tr("No SICSR lectures or exams found in active window."));
                return;
            }
            importSicsrEntries(filtered);
            return;
        }

        importSicsrEntries(entries);
    });
}

int Backend::importSicsrEntries(const QVector<SicsrClient::MrbsEntry> &entries) {
    if (entries.isEmpty())
        return 0;

    pushUndoSnapshot();
    int imported = 0;

    for (const auto &e : entries) {
        if (e.courseTitle.isEmpty())
            continue;
        // Skip break markers
        if (e.typeLabel.compare("BREAK", Qt::CaseInsensitive) == 0
            || e.courseTitle.compare("BREAK", Qt::CaseInsensitive) == 0)
            continue;

        // Find matching existing course by exact name, code, or substring
        QString courseId;
        for (auto &c : m_courses) {
            if (c.name.compare(e.courseTitle, Qt::CaseInsensitive) == 0
                || c.code.compare(e.courseCode, Qt::CaseInsensitive) == 0) {
                courseId = c.id;
                if (c.instructor.isEmpty() && !e.instructor.isEmpty())
                    c.instructor = e.instructor;
                if (c.room.isEmpty() && !e.room.isEmpty())
                    c.room = e.room;
                if (c.semester.isEmpty() && !e.semester.isEmpty())
                    c.semester = e.semester;
                break;
            }
        }

        if (e.isExam) {
            const QString dueIso = e.startTime.toString("yyyy-MM-dd'T'HH:mm");
            const QString examUid = QStringLiteral("sicsr-exam:%1:%2").arg(e.courseTitle, dueIso);
            const bool dupExam = std::any_of(m_tasks.begin(), m_tasks.end(), [&](const Task &t) {
                return t.uid == examUid || (t.title.compare(e.courseTitle, Qt::CaseInsensitive) == 0 && t.dueIso == dueIso);
            });
            if (!dupExam) {
                Task t;
                t.id = makeId();
                t.courseId = courseId.isEmpty() ? matchCourseIdForText(e.briefDescription, {}) : courseId;
                t.title = e.courseTitle;
                t.kind = "Exam";
                t.dueIso = dueIso;
                t.notes = e.room.isEmpty() ? e.briefDescription : QStringLiteral("Room %1 · %2").arg(e.room, e.briefDescription);
                t.uid = examUid;
                m_tasks.append(t);
                ++imported;
            }
            continue;
        }

        if (courseId.isEmpty()) {
            Course c;
            c.id = makeId();
            c.code = e.courseCode;
            // Disambiguate code collision
            for (const auto &existing : m_courses) {
                if (existing.code.compare(c.code, Qt::CaseInsensitive) == 0) {
                    c.code = c.code + QString::number(m_courses.size() + 1);
                    break;
                }
            }
            c.name = e.courseTitle;
            c.instructor = e.instructor;
            c.room = e.room;
            c.color = pickCoursePaletteColor(m_courses.size());
            c.credits = 3.0;
            c.minAttendance = 75;
            c.moodleCourseUrl = m_moodleUrl;
            c.semester = e.semester;
            m_courses.append(c);
            courseId = c.id;
            ++imported;
        }

        const QString startStr = e.startTime.time().toString("HH:mm");
        const QString endStr = e.endTime.time().toString("HH:mm");
        const int dow = e.dayOfWeek;
        const bool dupSlot = std::any_of(m_slots.begin(), m_slots.end(), [&](const Slot &s) {
            return s.courseId == courseId && s.dayOfWeek == dow && s.startTime == startStr;
        });
        if (!dupSlot) {
            Slot s;
            s.id = makeId();
            s.courseId = courseId;
            s.dayOfWeek = dow;
            s.startTime = startStr;
            s.endTime = endStr;
            s.room = e.room;
            s.kind = e.courseTitle.contains("Lab", Qt::CaseInsensitive) ? "Lab" : "Lecture";
            m_slots.append(s);
            ++imported;
        }
    }

    if (imported > 0) {
        if (!commitMutation()) return 0;
        setStatus(tr("Synced %n items from SICSR timetable.", "", imported));
    } else {
        m_undoStack.removeLast();
        emit historyChanged();
        setStatus(tr("SICSR timetable is already up to date."));
    }
    return imported;
}

int Backend::importSicsrCsv(const QString &csvText) {
    return importSicsrEntries(SicsrClient::parseReportCsv(csvText));
}

int Backend::importMoodleScrapedJson(const QString &jsonStr) {
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(jsonStr.toUtf8(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return 0;

    const QJsonObject root = doc.object();
    const QJsonArray coursesArr = root.value("courses").toArray();
    const QJsonArray eventsArr = root.value("events").toArray();
    if (coursesArr.isEmpty() && eventsArr.isEmpty()) {
        setStatus(tr("No courses or deadlines detected on this Moodle page."));
        return 0;
    }

    pushUndoSnapshot();
    int imported = 0;

    for (const auto &v : coursesArr) {
        const QJsonObject o = v.toObject();
        const QString name = o.value("name").toString().trimmed();
        const QString url = o.value("url").toString().trimmed();
        if (name.isEmpty())
            continue;
        bool matched = false;
        for (auto &c : m_courses) {
            if (c.name.compare(name, Qt::CaseInsensitive) == 0
                || (!c.code.isEmpty() && name.contains(c.code, Qt::CaseInsensitive))) {
                if (c.moodleCourseUrl.isEmpty() && !url.isEmpty())
                    c.moodleCourseUrl = url;
                matched = true;
                break;
            }
        }
        if (!matched) {
            Course c;
            c.id = makeId();
            QString dummyTitle, derivedCode, dummyInstr;
            SicsrClient::parseBriefDescription(name, &dummyTitle, &derivedCode, &dummyInstr);
            c.code = derivedCode;
            c.name = name;
            c.color = pickCoursePaletteColor(m_courses.size());
            c.credits = 3.0;
            c.minAttendance = 75;
            c.moodleCourseUrl = url;
            m_courses.append(c);
            ++imported;
        }
    }

    for (const auto &v : eventsArr) {
        const QJsonObject o = v.toObject();
        const QString title = o.value("title").toString().trimmed();
        const QString courseName = o.value("courseName").toString().trimmed();
        QString dueIso = o.value("dueIso").toString().trimmed();
        const QString dueText = o.value("dueText").toString().trimmed();
        if (dueIso.isEmpty() && !dueText.isEmpty()) {
            // Try parsing YYYY-MM-DD or "27 Nov" / "November 27" snippets
            const QDateTime parsed = QDateTime::fromString(dueText, Qt::ISODate);
            if (parsed.isValid()) {
                dueIso = parsed.toString("yyyy-MM-dd'T'HH:mm");
            } else {
                const QRegularExpression ymdRe("(\\d{4}-\\d{2}-\\d{2})");
                const auto m = ymdRe.match(dueText);
                if (m.hasMatch())
                    dueIso = m.captured(1) + "T23:59";
                else
                    dueIso = dueText;
            }
        }
        const QString url = o.value("url").toString().trimmed();
        if (title.isEmpty())
            continue;
        const bool dup = std::any_of(m_tasks.begin(), m_tasks.end(), [&](const Task &t) {
            return (t.title.compare(title, Qt::CaseInsensitive) == 0 && t.dueIso == dueIso)
                   || (!url.isEmpty() && t.url == url);
        });
        if (dup)
            continue;
        Task t;
        t.id = makeId();
        t.courseId = matchCourseIdForText(courseName + " " + title, {});
        t.title = title;
        const QString lower = title.toLower();
        t.kind = lower.contains("quiz") ? "Quiz" : (lower.contains("exam") ? "Exam" : "Assignment");
        t.dueIso = dueIso;
        t.url = url;
        m_tasks.append(t);
        ++imported;
    }

    if (imported > 0) {
        if (!commitMutation()) return 0;
        setStatus(tr("Synced %n items from Moodle session.", "", imported));
    } else {
        m_undoStack.removeLast();
        emit historyChanged();
        setStatus(tr("Moodle session already up to date."));
    }
    return imported;
}

int Backend::importMoodleAttendanceJson(const QString &jsonStr) {
    // Compatibility entry point now stages a review; it never silently applies a page scrape.
    if (!previewMoodleAttendanceJson(jsonStr, moodleAttendanceUrl())) return 0;
    return m_attendancePreview.size();
}

void Backend::requestMoodleAttendanceSync() {
    emit moodleAttendanceSyncRequested();
}

QString Backend::extractPdfPageRange(const QString &path, int startPage, int pageCount, int maxChars) const {
    if (path.isEmpty() || !QFileInfo::exists(path))
        return {};
    QPdfDocument pdf;
    if (pdf.load(path) != QPdfDocument::Error::None || pdf.pageCount() <= 0)
        return {};
    const int first = std::clamp(startPage, 0, pdf.pageCount() - 1);
    const int last = std::clamp(first + std::max(1, pageCount), first + 1, pdf.pageCount());
    QString collected;
    for (int i = first; i < last && collected.size() < maxChars; ++i) {
        QString txt = pdf.getAllText(i).text();
        txt.replace(QRegularExpression("\\s+"), " ");
        txt = txt.trimmed();
        if (!txt.isEmpty()) {
            if (!collected.isEmpty())
                collected += "\n\n";
            collected += QStringLiteral("[Page %1]\n%2").arg(i + 1).arg(txt);
        }
    }
    if (collected.size() > maxChars)
        collected = collected.left(maxChars).trimmed() + "...";
    return collected;
}

QString Backend::extractPdfSnippet(const QString &path, int maxChars) const {
    return extractPdfPageRange(path, 0, m_bluMaxPdfPages, maxChars);
}

QString Backend::effectiveAiApiKey() const {
    if (!m_aiApiKey.isEmpty())
        return m_aiApiKey;
    if (!m_allowEnvironmentCredentials) return {};
    if (m_aiProvider == "openai")
        return qEnvironmentVariable("OPENAI_API_KEY");
    return qEnvironmentVariable("GEMINI_API_KEY");
}

void Backend::applyHeuristicMailGist() {
    auto classify = [](const QString &haystack) -> QString {
        const QString h = haystack.toLower();
        if (h.contains("exam") || h.contains("backlog") || h.contains("hall ticket") || h.contains("seat") || h.contains("midterm") || h.contains("endsem"))
            return "EXAM";
        if (h.contains("deadline") || h.contains("due") || h.contains("submit") || h.contains("assignment") || h.contains("quiz") || h.contains("moodle"))
            return "DEADLINE";
        if (h.contains("placement") || h.contains("intern") || h.contains("resume") || h.contains("recruit") || h.contains("drive"))
            return "PLACEMENT";
        if (h.contains("dr.") || h.contains("prof") || h.contains("faculty") || h.contains("hod") || h.contains("lecturer") || h.contains("class cancelled") || h.contains("rescheduled"))
            return "FACULTY";
        if (h.contains("notice") || h.contains("circular") || h.contains("fee") || h.contains("timetable") || h.contains("schedule"))
            return "NOTICE";
        return "GENERAL";
    };

    int urgentCount = 0;
    QStringList highlights;
    for (auto &m : m_mailItems) {
        if (m.dismissed)
            continue;
        const QString hay = m.sender + " " + m.subject + " " + m.snippet;
        if (m.category.isEmpty() || m.category == "GENERAL")
            m.category = classify(hay);
        if (m.summary.isEmpty()) {
            QString base = m.snippet.isEmpty() ? m.subject : m.snippet;
            base.replace(QRegularExpression("\\s+"), " ");
            if (base.size() > 110)
                base = base.left(107).trimmed() + "...";
            m.summary = base;
        }
        if (m.category == "EXAM" || m.category == "DEADLINE" || m.category == "FACULTY" || m.unread) {
            ++urgentCount;
            if (highlights.size() < 2)
                highlights.append(QStringLiteral("[%1] %2").arg(m.category, m.subject.left(52)));
        }
    }

    if (m_mailItems.isEmpty()) {
        m_mailDigest.clear();
    } else if (highlights.isEmpty()) {
        m_mailDigest = tr("%n inbox messages synced — no urgent academic deadlines detected.", "", m_mailItems.size());
    } else {
        m_mailDigest = tr("%1 priority items: %2").arg(urgentCount).arg(highlights.join(" · "));
    }
}

int Backend::importGmailScrapedJson(const QString &jsonStr) {
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(jsonStr.toUtf8(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return 0;

    const QJsonObject rootObj = doc.object();
    const QJsonArray arr = rootObj.value("emails").toArray();
    const QJsonObject openThread = rootObj.value("openThread").toObject();
    const QString threadSubject = openThread.value("subject").toString().trimmed();
    const QString threadBody = openThread.value("body").toString().trimmed();

    if (arr.isEmpty() && threadSubject.isEmpty()) {
        setStatus(tr("No Gmail rows found on current page (open Inbox first)."));
        return 0;
    }

    QHash<QString, MailItem> existingByKey;
    for (const auto &old : m_mailItems) {
        const QString key = (old.sender + "|" + old.subject).toLower();
        existingByKey.insert(key, old);
    }

    QVector<MailItem> updated = arr.isEmpty() ? m_mailItems : QVector<MailItem>{};
    int count = 0;

    if (!arr.isEmpty()) {
        updated.reserve(arr.size());
        for (const auto &v : arr) {
            const QJsonObject o = v.toObject();
            const QString sender = o.value("sender").toString().trimmed();
            const QString subject = o.value("subject").toString().trimmed();
            const QString snippet = o.value("snippet").toString().trimmed();
            const QString dateLabel = o.value("dateLabel").toString().trimmed();
            const QString threadUrl = o.value("threadUrl").toString().trimmed();
            const bool unread = o.value("unread").toBool(false);
            if (subject.isEmpty() && sender.isEmpty())
                continue;

            const QString key = (sender + "|" + subject).toLower();
            MailItem item;
            if (existingByKey.contains(key)) {
                item = existingByKey.value(key);
                item.unread = unread;
                if (!snippet.isEmpty())
                    item.snippet = snippet;
                if (!dateLabel.isEmpty())
                    item.dateLabel = dateLabel;
                if (!threadUrl.isEmpty())
                    item.threadUrl = threadUrl;
            } else {
                item.id = makeId();
                item.sender = sender;
                item.subject = subject;
                item.snippet = snippet;
                item.dateLabel = dateLabel;
                item.threadUrl = threadUrl;
                item.unread = unread;
            }
            updated.append(item);
            ++count;
        }
    }

    // Merge open thread body when user views an individual email in Gmail Portal
    if (!threadSubject.isEmpty() && !threadBody.isEmpty()) {
        const QString tSender = openThread.value("sender").toString().trimmed();
        const QString tUrl = openThread.value("threadUrl").toString().trimmed();
        bool merged = false;
        for (auto &m : updated) {
            const bool urlMatch = !tUrl.isEmpty() && !m.threadUrl.isEmpty() && m.threadUrl == tUrl;
            const bool subjMatch = m.subject.compare(threadSubject, Qt::CaseInsensitive) == 0;
            if (urlMatch || subjMatch) {
                m.body = threadBody.left(6000);
                if (m.snippet.isEmpty())
                    m.snippet = threadBody.left(180);
                merged = true;
                break;
            }
        }
        if (!merged) {
            MailItem m;
            m.id = makeId();
            m.sender = tSender.isEmpty() ? tr("Gmail") : tSender;
            m.subject = threadSubject;
            m.snippet = threadBody.left(180);
            m.body = threadBody.left(6000);
            m.dateLabel = now().toString("HH:mm");
            m.threadUrl = tUrl;
            m.unread = true;
            updated.prepend(m);
            ++count;
        }
    }

    if (updated.isEmpty())
        return 0;

    m_mailItems = updated;
    m_mailLastSyncedIso = now().toString(Qt::ISODate);
    applyHeuristicMailGist();
    rebuildDerivedState();
    saveToDisk();
    if (!arr.isEmpty())
        setStatus(tr("Synced %n emails from Gmail.", "", count));

    autoScanMailItemsForSyllabus();

    if (!arr.isEmpty() && (!effectiveAiApiKey().isEmpty() || !m_aiEndpoint.isEmpty()))
        summarizeMailWithAi();

    return count;
}

bool Backend::looksLikeSyllabusText(const QString &subjectOrTitle, const QString &bodyText) {
    const QString combined = (subjectOrTitle + "\n" + bodyText.left(4000)).toLower();
    static const QRegularExpression kwRe(
        R"(\b(syllabus|course\s+outline|course\s+plan|course\s+content|curriculum|teaching\s+plan|lesson\s+plan|prescribed\s+topics)\b)");
    if (kwRe.match(combined).hasMatch())
        return true;

    static const QRegularExpression unitHdrRe(
        R"((?:^|\n)\s*(?:unit|module|chapter|week)\s*[-–:.#]?\s*(?:\d{1,2}|[ivx]{1,4})\b)",
        QRegularExpression::CaseInsensitiveOption);
    int hits = 0;
    auto it = unitHdrRe.globalMatch(subjectOrTitle + "\n" + bodyText.left(4000));
    while (it.hasNext()) {
        it.next();
        if (++hits >= 2)
            return true;
    }
    return false;
}

QVector<Backend::ParsedSyllabusUnit> Backend::parseSyllabusUnitsDeterministic(const QString &rawText) {
    QVector<ParsedSyllabusUnit> out;
    QString text = rawText;
    text.replace("\r\n", "\n");

    static const QRegularExpression unitHeaderRe(
        R"(^(?:[#*>\-\s]*)(Unit|Module|Mod|Chapter|Ch|Week|Section)\s*[-–:.#]?\s*(\d{1,2}|[IVX]{1,4})\b\s*[:\-–.]?\s*(.*)$)",
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression numberedHeaderRe(
        R"(^(?:[#*>\-\s]*)(\d{1,2}|[IVX]{1,4})[.)]\s+([A-Za-z][^:\n]{2,72})(?:\s*[:\-–]\s*(.+))?$)");

    QVector<ParsedSyllabusUnit> unitMatches;
    auto flushCurrent = [](QVector<ParsedSyllabusUnit> &dest, ParsedSyllabusUnit &cur, QStringList &topicLines) {
        if (cur.title.isEmpty())
            return;
        cur.topics = topicLines.join(", ").trimmed().left(360);
        dest.append(cur);
        cur = ParsedSyllabusUnit{};
        topicLines.clear();
    };

    const QStringList lines = text.split('\n');
    ParsedSyllabusUnit cur;
    QStringList topicLines;

    for (const QString &rawLine : lines) {
        const QString line = rawLine.trimmed();
        if (line.isEmpty())
            continue;

        const QRegularExpressionMatch um = unitHeaderRe.match(line);
        if (um.hasMatch()) {
            flushCurrent(unitMatches, cur, topicLines);
            const QString kind = um.captured(1);
            const int num = parseUnitNumberToken(um.captured(2));
            QString rest = um.captured(3).trimmed();
            QString inlineTopics;
            const int colon = rest.indexOf(':');
            if (colon > 2 && colon < 65) {
                inlineTopics = rest.mid(colon + 1).trimmed();
                rest = rest.left(colon).trimmed();
            }
            const QString capKind = kind.left(1).toUpper() + kind.mid(1).toLower();
            const QString prefix = num > 0 ? QStringLiteral("%1 %2").arg(capKind).arg(num)
                                           : QStringLiteral("%1 %2").arg(capKind, um.captured(2));
            cur.unitNumber = num;
            cur.title = rest.isEmpty() ? prefix : QStringLiteral("%1: %2").arg(prefix, rest);
            if (!inlineTopics.isEmpty())
                topicLines.append(inlineTopics);
            continue;
        }

        if (!cur.title.isEmpty()) {
            if (line.startsWith("--") || line.startsWith("Regards", Qt::CaseInsensitive)
                || line.startsWith("Best regards", Qt::CaseInsensitive)) {
                flushCurrent(unitMatches, cur, topicLines);
                continue;
            }
            QString cleanTopic = line;
            cleanTopic.remove(QRegularExpression(R"(^[•*-]+\s*|^\d+\.\d+\s+)"));
            cleanTopic = cleanTopic.trimmed();
            if (cleanTopic.size() >= 3)
                topicLines.append(cleanTopic);
        }
    }
    flushCurrent(unitMatches, cur, topicLines);

    if (!unitMatches.isEmpty())
        return unitMatches;

    QVector<ParsedSyllabusUnit> numberedMatches;
    for (const QString &rawLine : lines) {
        const QString line = rawLine.trimmed();
        const QRegularExpressionMatch nm = numberedHeaderRe.match(line);
        if (nm.hasMatch()) {
            ParsedSyllabusUnit u;
            u.unitNumber = parseUnitNumberToken(nm.captured(1));
            u.title = nm.captured(2).trimmed();
            u.topics = nm.captured(3).trimmed().left(360);
            numberedMatches.append(u);
        }
    }
    if (numberedMatches.size() >= 2)
        return numberedMatches;

    return out;
}

QString Backend::resolveCourseIdForSyllabus(const QString &courseHint,
                                            const QString &pageUrl,
                                            const QString &text,
                                            const QString &fallbackCourseId,
                                            bool silent) const {
    if (!pageUrl.isEmpty()) {
        static const QRegularExpression idRe(R"([?&]id=(\d+))");
        const QString pageNum = idRe.match(pageUrl).captured(1);
        for (const auto &c : m_courses) {
            if (c.moodleCourseUrl.isEmpty())
                continue;
            if (c.moodleCourseUrl == pageUrl)
                return c.id;
            if (!pageNum.isEmpty() && idRe.match(c.moodleCourseUrl).captured(1) == pageNum)
                return c.id;
        }
    }

    const QString direct = matchCourseIdForText(courseHint + "\n" + text.left(1200), {});
    if (!direct.isEmpty())
        return direct;

    return silent ? QString() : fallbackCourseId;
}

int Backend::mergeExtractedSyllabusUnits(const QString &courseId,
                                         const QVector<ParsedSyllabusUnit> &units,
                                         const QString &sourceLabel,
                                         bool silent) {
    const Course *course = findCourse(courseId);
    if (!course || units.isEmpty())
        return 0;

    pushUndoSnapshot();
    int maxOrder = 0;
    for (const auto &u : m_syllabusUnits)
        if (u.courseId == courseId)
            maxOrder = std::max(maxOrder, u.order);

    int added = 0;
    int updated = 0;

    for (const auto &cand : units) {
        const QString title = cand.title.trimmed();
        if (title.isEmpty())
            continue;
        const QString fullNorm = normalizeSyllabusFull(title);
        const QString coreNorm = normalizeSyllabusCore(title);

        int existingIdx = -1;
        for (int i = 0; i < m_syllabusUnits.size(); ++i) {
            const auto &ex = m_syllabusUnits[i];
            if (ex.courseId != courseId)
                continue;
            const QString exFull = normalizeSyllabusFull(ex.title);
            const QString exCore = normalizeSyllabusCore(ex.title);
            if (exFull == fullNorm || (!coreNorm.isEmpty() && coreNorm == exCore)) {
                existingIdx = i;
                break;
            }
            if (cand.unitNumber > 0) {
                static const QRegularExpression exNumRe(
                    R"(^(?:unit|module|mod|chapter|ch|week|section)\s*(\d+)\b)",
                    QRegularExpression::CaseInsensitiveOption);
                const auto m = exNumRe.match(ex.title);
                if (m.hasMatch() && m.captured(1).toInt() == cand.unitNumber
                    && (coreNorm.isEmpty() || exCore.isEmpty() || exCore.contains(coreNorm) || coreNorm.contains(exCore))) {
                    existingIdx = i;
                    break;
                }
            }
        }

        if (existingIdx >= 0) {
            auto &ex = m_syllabusUnits[existingIdx];
            const QString newTopics = cand.topics.trimmed();
            if (ex.topics.trimmed().isEmpty() && !newTopics.isEmpty()) {
                ex.topics = newTopics;
                ++updated;
            }
            continue;
        }

        SyllabusUnit u;
        u.id = makeId();
        u.courseId = courseId;
        u.title = title;
        u.topics = cand.topics.trimmed();
        u.status = "todo";
        u.order = ++maxOrder;
        m_syllabusUnits.append(u);
        ++added;
    }

    if (added > 0 || updated > 0) {
        if (!commitMutation()) return 0;
        emit syllabusImported(courseId, course->code, added, updated, sourceLabel);
        if (added > 0 && updated > 0) {
            setStatus(tr("Added %1 & updated %2 syllabus units for %3 (%4).")
                          .arg(added).arg(updated).arg(course->code, sourceLabel));
        } else if (added > 0) {
            setStatus(tr("Added %n syllabus units to %1 (%2).", "", added).arg(course->code, sourceLabel));
        } else {
            setStatus(tr("Updated %n syllabus units for %1 (%2).", "", updated).arg(course->code, sourceLabel));
        }
    } else {
        m_undoStack.removeLast();
        emit historyChanged();
        if (!silent)
            setStatus(tr("Syllabus for %1 is already up to date.").arg(course->code));
    }
    return added + updated;
}

void Backend::extractSyllabusWithAi(const QString &courseId,
                                    const QString &sourceLabel,
                                    const QString &rawText,
                                    const QString &contentHash,
                                    bool silent) {
    const Course *course = findCourse(courseId);
    if (!course)
        return;

    m_syllabusBusy = true;
    emit busyChanged();

    const QString sysPrompt = QStringLiteral(
        "Extract university course syllabus units/modules into STRICT VALID JSON ONLY (no markdown fences). Schema:\n"
        "{\"isSyllabus\":true,\"units\":[{\"unitNumber\":1,\"title\":\"Unit 1: Short Name\",\"topics\":\"comma-separated subtopics\"}]}\n"
        "Return {\"isSyllabus\":false,\"units\":[]} if the input is not a syllabus or course outline.");
    const QString userPrompt = QStringLiteral("Course: %1 — %2\nSource: %3\nContent:\n%4")
                                   .arg(course->code, course->name, sourceLabel, rawText.left(9000));

    postAiPrompt(sysPrompt, userPrompt, true, 0.15, 25000,
                 [this, courseId, sourceLabel, rawText, contentHash, silent](const QString &textOut, const QString &err) {
                     m_syllabusBusy = false;
                     emit busyChanged();

                     QVector<ParsedSyllabusUnit> units;
                     bool parsedOk = false;
                     if (err.isEmpty()) {
                         QJsonParseError pe;
                         const QJsonDocument doc = QJsonDocument::fromJson(textOut.toUtf8(), &pe);
                         if (pe.error == QJsonParseError::NoError && doc.isObject()) {
                             const QJsonObject obj = doc.object();
                             parsedOk = true;
                             if (obj.value("isSyllabus").toBool(true)) {
                                 for (const auto &v : obj.value("units").toArray()) {
                                     const QJsonObject u = v.toObject();
                                     ParsedSyllabusUnit pu;
                                     pu.unitNumber = u.value("unitNumber").toInt(0);
                                     pu.title = u.value("title").toString().trimmed();
                                     pu.topics = u.value("topics").toString().trimmed();
                                     if (!pu.title.isEmpty())
                                         units.append(pu);
                                 }
                             }
                         }
                     }
                     if (!parsedOk)
                         units = parseSyllabusUnitsDeterministic(rawText);

                     if (!units.isEmpty()) {
                         m_syllabusProcessedHashes.insert(contentHash);
                         mergeExtractedSyllabusUnits(courseId, units, sourceLabel, silent);
                     } else if (!silent) {
                         setStatus(tr("No syllabus units detected in %1.").arg(sourceLabel));
                         emit syllabusExtractionSkipped(QStringLiteral("noUnitsFound"), sourceLabel);
                     }
                 });
}

void Backend::extractSyllabusFromText(const QString &courseId,
                                      const QString &sourceLabel,
                                      const QString &rawText,
                                      bool allowAi,
                                      bool silent) {
    const QString cleaned = rawText.trimmed();
    if (cleaned.isEmpty()) {
        if (!silent)
            setStatus(tr("No text found on %1 to extract syllabus.").arg(sourceLabel));
        return;
    }
    if (!findCourse(courseId)) {
        if (!silent)
            setError(tr("Select or add a matching course before extracting syllabus."));
        emit syllabusExtractionSkipped(QStringLiteral("noCourseMatch"), sourceLabel);
        return;
    }

    const QString hash = QString::fromLatin1(
        QCryptographicHash::hash((courseId + "|" + cleaned.left(8000)).toUtf8(),
                                 QCryptographicHash::Sha256).toHex());
    if (silent && m_syllabusProcessedHashes.contains(hash))
        return;

    const bool hasAi = allowAi && (!effectiveAiApiKey().isEmpty() || !m_aiEndpoint.isEmpty());
    if (!hasAi || m_syllabusBusy) {
        const auto units = parseSyllabusUnitsDeterministic(cleaned);
        if (!units.isEmpty()) {
            m_syllabusProcessedHashes.insert(hash);
            mergeExtractedSyllabusUnits(courseId, units, sourceLabel, silent);
        } else if (!silent) {
            setStatus(tr("No syllabus units detected in %1.").arg(sourceLabel));
            emit syllabusExtractionSkipped(QStringLiteral("noUnitsFound"), sourceLabel);
        }
        return;
    }

    extractSyllabusWithAi(courseId, sourceLabel, cleaned, hash, silent);
}

int Backend::importPortalSyllabusJson(const QString &jsonStr,
                                      const QString &fallbackCourseId,
                                      bool silent) {
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(jsonStr.toUtf8(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return 0;

    const QJsonObject rootObj = doc.object();
    const QString source = rootObj.value("source").toString(QStringLiteral("portal"));
    const QString sourceLabel = source == "classroom" ? QStringLiteral("Google Classroom")
                              : (source == "drive" ? QStringLiteral("Google Drive")
                              : (source == "docs" ? QStringLiteral("Google Docs")
                              : (source == "moodle" ? QStringLiteral("Moodle") : source)));

    if (rootObj.value("needsLogin").toBool(false)) {
        if (!silent)
            setStatus(tr("Sign in to %1 first, then click Extract Syllabus.").arg(sourceLabel));
        emit syllabusExtractionSkipped(QStringLiteral("needsLogin"), sourceLabel);
        return 0;
    }

    const QString pageUrl = rootObj.value("url").toString();
    const QString title = rootObj.value("title").toString().trimmed();
    const QString courseHint = rootObj.value("courseHint").toString().trimmed();
    const QString rawText = rootObj.value("rawText").toString();
    const QJsonArray secArr = rootObj.value("sections").toArray();

    if (rootObj.value("canvasFallback").toBool(false) && rawText.trimmed().size() < 80 && secArr.isEmpty()) {
        if (!silent)
            setStatus(tr("Google Docs canvas view has limited text — switch to /mobilebasic or select text."));
        emit syllabusExtractionSkipped(QStringLiteral("docsCanvasFallback"), sourceLabel);
        return 0;
    }

    const QString courseId = resolveCourseIdForSyllabus(
        courseHint + " " + title, pageUrl, rawText, fallbackCourseId, silent);
    if (courseId.isEmpty()) {
        if (!silent) {
            setStatus(tr("Couldn't match %1 to a course — open a course first.").arg(title.isEmpty() ? sourceLabel : title));
            emit syllabusExtractionSkipped(QStringLiteral("noCourseMatch"), sourceLabel);
        }
        return 0;
    }

    static const QSet<QString> boilerplate = {
        "general", "announcements", "news forum", "attendance", "stream", "people", "grades", "participants"
    };
    QVector<ParsedSyllabusUnit> domUnits;
    for (const auto &v : secArr) {
        const QJsonObject sec = v.toObject();
        const QString sTitle = sec.value("title").toString().trimmed();
        if (sTitle.isEmpty() || boilerplate.contains(sTitle.toLower()))
            continue;
        QStringList items;
        for (const auto &it : sec.value("items").toArray()) {
            const QString s = it.toString().trimmed();
            if (!s.isEmpty())
                items.append(s);
        }
        ParsedSyllabusUnit pu;
        const QRegularExpression numRe(R"(\b(?:unit|module|chapter|week)\s*(\d+)\b)", QRegularExpression::CaseInsensitiveOption);
        const auto m = numRe.match(sTitle);
        pu.unitNumber = m.hasMatch() ? m.captured(1).toInt() : 0;
        pu.title = sTitle;
        pu.topics = items.join(", ").left(360);
        domUnits.append(pu);
    }

    if (domUnits.size() >= 2 && (looksLikeSyllabusText(title + " " + courseHint, rawText) || !silent || source == "classroom" || source == "moodle")) {
        return mergeExtractedSyllabusUnits(courseId, domUnits, sourceLabel, silent);
    }

    if (looksLikeSyllabusText(title + " " + courseHint, rawText) || !silent) {
        extractSyllabusFromText(courseId, sourceLabel, title + "\n" + rawText, true, silent);
    }
    return 0;
}

void Backend::autoScanMailItemsForSyllabus() {
    bool touched = false;
    for (auto &m : m_mailItems) {
        if (m.dismissed || m.syllabusExtracted)
            continue;
        const QString text = m.body.isEmpty() ? (m.subject + "\n" + m.snippet) : (m.subject + "\n" + m.body);
        if (!looksLikeSyllabusText(m.subject, text))
            continue;
        const QString courseId = resolveCourseIdForSyllabus(m.subject, {}, text, {}, true);
        if (courseId.isEmpty())
            continue;
        m.syllabusExtracted = true;
        touched = true;
        extractSyllabusFromText(courseId, QStringLiteral("Gmail"), text, true, true);
    }
    if (touched) {
        rebuildDerivedState();
        saveToDisk();
    }
}

void Backend::extractSyllabusFromMail(const QString &mailId, const QString &fallbackCourseId) {
    for (auto &m : m_mailItems) {
        if (m.id == mailId) {
            const QString text = m.body.isEmpty() ? (m.subject + "\n" + m.snippet) : (m.subject + "\n" + m.body);
            const QString courseId = resolveCourseIdForSyllabus(m.subject, {}, text, fallbackCourseId, false);
            if (courseId.isEmpty()) {
                setError(tr("Pick or create a matching course first for this email."));
                return;
            }
            m.syllabusExtracted = true;
            rebuildDerivedState();
            saveToDisk();
            extractSyllabusFromText(courseId, QStringLiteral("Gmail"), text, true, false);
            return;
        }
    }
}

QString Backend::extractAiErrorDetail(const QString &networkErr, const QByteArray &rawBody) {
    const QJsonDocument errDoc = QJsonDocument::fromJson(rawBody);
    if (errDoc.isObject()) {
        const QJsonObject root = errDoc.object();
        const QJsonObject errObj = root.value("error").toObject();
        const QString msg = errObj.value("message").toString().trimmed();
        const QString status = errObj.value("status").toString().trimmed();
        if (!msg.isEmpty())
            return status.isEmpty() ? msg : QStringLiteral("%1 (%2)").arg(msg, status);
    }
    const QString snippet = QString::fromUtf8(rawBody).trimmed().left(180);
    return snippet.isEmpty() ? networkErr : QStringLiteral("%1: %2").arg(networkErr, snippet);
}

void Backend::postAiPrompt(const QString &systemPrompt,
                           const QString &userPrompt,
                           bool jsonMode,
                           double temperature,
                           int timeoutMs,
                           std::function<void(const QString &text, const QString &error)> callback,
                           const QVariantList &imageParts) {
    sanitizeAiModel();
    const QString apiKey = effectiveAiApiKey();
    const bool customLocal = !m_aiEndpoint.isEmpty();
    if (apiKey.isEmpty() && !customLocal) {
        callback({}, tr("Add a Gemini or OpenAI-compatible API key in Settings -> AI Mail Gist."));
        return;
    }

    QNetworkRequest req;
    QByteArray bodyBytes;

    if (m_aiProvider == "openai") {
        const QString ep = m_aiEndpoint.isEmpty() ? QStringLiteral("https://api.openai.com/v1/chat/completions") : m_aiEndpoint;
        req = QNetworkRequest(QUrl(ep));
        req.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
        if (!apiKey.isEmpty())
            req.setRawHeader("Authorization", "Bearer " + apiKey.toUtf8());

        QJsonObject sysMsg{{"role", "system"}, {"content", systemPrompt}};
        QJsonObject usrMsg;
        usrMsg["role"] = "user";
        if (imageParts.isEmpty()) {
            usrMsg["content"] = userPrompt;
        } else {
            QJsonArray contentArr;
            contentArr.append(QJsonObject{{"type", "text"}, {"text", userPrompt}});
            for (const auto &v : imageParts) {
                const QVariantMap img = v.toMap();
                const QString mime = img.value("mimeType", QStringLiteral("image/png")).toString();
                const QString b64 = img.value("base64").toString();
                if (!b64.isEmpty()) {
                    contentArr.append(QJsonObject{
                        {"type", "image_url"},
                        {"image_url", QJsonObject{{"url", QStringLiteral("data:%1;base64,%2").arg(mime, b64)}}}
                    });
                }
            }
            usrMsg["content"] = contentArr;
        }
        QJsonObject body;
        body["model"] = m_aiModel.isEmpty() ? QStringLiteral("gpt-4o-mini") : m_aiModel;
        body["temperature"] = temperature;
        body["messages"] = QJsonArray{sysMsg, usrMsg};
        if (jsonMode)
            body["response_format"] = QJsonObject{{"type", "json_object"}};
        bodyBytes = QJsonDocument(body).toJson(QJsonDocument::Compact);
    } else {
        const QString model = m_aiModel.isEmpty() ? QStringLiteral("gemini-2.5-flash") : m_aiModel;
        const QString base = m_aiEndpoint.isEmpty()
                                 ? QStringLiteral("https://generativelanguage.googleapis.com/v1beta/models/%1:generateContent").arg(model)
                                 : m_aiEndpoint;
        QUrl url(base);
        req = QNetworkRequest(url);
        if (!apiKey.isEmpty()) req.setRawHeader("x-goog-api-key", apiKey.toUtf8());
        req.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");

        QJsonObject sysPart{{"text", systemPrompt}};
        QJsonObject sysInst{{"parts", QJsonArray{sysPart}}};
        QJsonArray parts;
        for (const auto &v : imageParts) {
            const QVariantMap img = v.toMap();
            const QString mime = img.value("mimeType", QStringLiteral("image/png")).toString();
            const QString b64 = img.value("base64").toString();
            if (!b64.isEmpty()) {
                parts.append(QJsonObject{
                    {"inlineData", QJsonObject{{"mimeType", mime}, {"data", b64}}}
                });
            }
        }
        parts.append(QJsonObject{{"text", userPrompt}});
        QJsonObject content{{"parts", parts}};
        QJsonObject genCfg{{"temperature", temperature}};
        if (jsonMode)
            genCfg["responseMimeType"] = "application/json";
        QJsonObject body;
        body["systemInstruction"] = sysInst;
        body["contents"] = QJsonArray{content};
        body["generationConfig"] = genCfg;
        bodyBytes = QJsonDocument(body).toJson(QJsonDocument::Compact);
    }

    req.setTransferTimeout(timeoutMs);
    QNetworkReply *reply = m_network.post(req, bodyBytes);
    connect(reply, &QNetworkReply::finished, this, [this, reply, jsonMode, callback] {
        const QByteArray raw = reply->readAll();
        const auto netErr = reply->error();
        const QString errStr = reply->errorString();
        reply->deleteLater();

        if (netErr != QNetworkReply::NoError) {
            m_bluConnectionError = errStr; emit bluChanged();
            callback({}, extractAiErrorDetail(errStr, raw));
            return;
        }

        const QJsonObject respObj = QJsonDocument::fromJson(raw).object();
        QString textOut;
        if (respObj.contains("candidates")) {
            const QJsonArray cands = respObj.value("candidates").toArray();
            if (!cands.isEmpty()) {
                const QJsonArray parts = cands.first().toObject().value("content").toObject().value("parts").toArray();
                if (!parts.isEmpty())
                    textOut = parts.first().toObject().value("text").toString();
            }
        } else if (respObj.contains("choices")) {
            const QJsonArray choices = respObj.value("choices").toArray();
            if (!choices.isEmpty())
                textOut = choices.first().toObject().value("message").toObject().value("content").toString();
        }

        textOut = textOut.trimmed();
        if (jsonMode) {
            if (textOut.startsWith("```")) {
                const int nl = textOut.indexOf('\n');
                if (nl > 0)
                    textOut = textOut.mid(nl + 1);
                if (textOut.endsWith("```"))
                    textOut.chop(3);
                textOut = textOut.trimmed();
            }
            const int firstBrace = textOut.indexOf('{');
            const int lastBrace = textOut.lastIndexOf('}');
            if (firstBrace >= 0 && lastBrace > firstBrace)
                textOut = textOut.mid(firstBrace, lastBrace - firstBrace + 1);
        }

        if (textOut.isEmpty()) {
            callback({}, extractAiErrorDetail(tr("Empty response from AI API"), raw));
            return;
        }
        m_bluConnectionError.clear(); emit bluChanged();
        callback(textOut, {});
    });
}

void Backend::summarizeMailWithAi() {
    if (m_aiBusy)
        return;

    QJsonArray payloadItems;
    for (const auto &m : m_mailItems) {
        if (m.dismissed)
            continue;
        QJsonObject o;
        o["id"] = m.id;
        o["sender"] = m.sender;
        o["subject"] = m.subject;
        o["snippet"] = m.snippet;
        o["date"] = m.dateLabel;
        o["unread"] = m.unread;
        payloadItems.append(o);
        if (payloadItems.size() >= 14)
            break;
    }
    if (payloadItems.isEmpty()) {
        setStatus(tr("Open Gmail in Portal first to sync emails before summarizing."));
        return;
    }

    if (effectiveAiApiKey().isEmpty() && m_aiEndpoint.isEmpty()) {
        applyHeuristicMailGist();
        rebuildDerivedState();
        saveToDisk();
        setStatus(tr("Applied offline mail gist (add AI API key in Settings for LLM summaries)."));
        return;
    }

    const QString todayStr = now().date().toString(Qt::ISODate);
    const QString styleHint = (m_aiSummaryStyle == "terse")
                                  ? QStringLiteral("<=8 word ultra-terse bullet")
                                  : ((m_aiSummaryStyle == "detailed")
                                         ? QStringLiteral("<=24 word detailed summary with key action/context")
                                         : QStringLiteral("<=14 word actionable summary"));
    const QString promptText = QStringLiteral(
        "Today is %1. Summarize these college inbox emails into strict JSON ONLY (no markdown fences) with schema:\n"
        "{\"digest\":\"1-2 crisp sentences highlighting urgent exams, deadlines, faculty notices, or placements\","
        "\"items\":[{\"id\":\"...\",\"category\":\"EXAM|DEADLINE|FACULTY|PLACEMENT|NOTICE|GENERAL\","
        "\"summary\":\"%2\",\"dueIso\":\"YYYY-MM-DDTHH:mm or empty string\"}]}\n"
        "Emails JSON:\n%3")
        .arg(todayStr, styleHint, QString::fromUtf8(QJsonDocument(payloadItems).toJson(QJsonDocument::Compact)));

    m_aiBusy = true;
    emit busyChanged();

    postAiPrompt(QStringLiteral("You are Sapphire's inbox assistant. Return strict valid JSON only."),
                 promptText, true, 0.2, 25000,
                 [this](const QString &textOut, const QString &err) {
                     m_aiBusy = false;
                     emit busyChanged();
                     if (!err.isEmpty()) {
                         applyHeuristicMailGist();
                         rebuildDerivedState();
                         saveToDisk();
                         setError(tr("AI mail gist failed: %1").arg(err));
                         return;
                     }
                     QJsonParseError parseErr;
                     const QJsonDocument parsed = QJsonDocument::fromJson(textOut.toUtf8(), &parseErr);
                     if (parseErr.error != QJsonParseError::NoError || !parsed.isObject()) {
                         applyHeuristicMailGist();
                         rebuildDerivedState();
                         saveToDisk();
                         setError(tr("AI returned unexpected format; applied local mail gist."));
                         return;
                     }

                     const QJsonObject gistObj = parsed.object();
                     const QString digest = gistObj.value("digest").toString().trimmed();
                     if (!digest.isEmpty())
                         m_mailDigest = digest;

                     QHash<QString, QJsonObject> updatesById;
                     for (const auto &v : gistObj.value("items").toArray()) {
                         const QJsonObject o = v.toObject();
                         updatesById.insert(o.value("id").toString(), o);
                     }
                     for (auto &m : m_mailItems) {
                         if (!updatesById.contains(m.id))
                             continue;
                         const QJsonObject u = updatesById.value(m.id);
                         const QString cat = u.value("category").toString().trimmed().toUpper();
                         if (!cat.isEmpty())
                             m.category = cat;
                         const QString sum = u.value("summary").toString().trimmed();
                         if (!sum.isEmpty())
                             m.summary = sum;
                         const QString due = u.value("dueIso").toString().trimmed();
                         if (!due.isEmpty())
                             m.actionDateIso = due;
                     }

                     rebuildDerivedState();
                     saveToDisk();
                     setStatus(tr("Updated AI Mail Gist."));
                 });
}

QString Backend::convertMailToTask(const QString &mailId) {
    for (auto &m : m_mailItems) {
        if (m.id == mailId) {
            const QString courseId = matchCourseIdForText(m.subject + " " + m.summary + " " + m.snippet, {});
            const QString due = m.actionDateIso.isEmpty()
                                    ? now().date().addDays(1).toString("yyyy-MM-dd") + "T23:59"
                                    : m.actionDateIso;
            const QString kind = (m.category == "EXAM") ? "Exam" : "Assignment";
            const QString notes = QStringLiteral("From %1: %2").arg(m.sender, m.summary.isEmpty() ? m.snippet : m.summary);
            const QString tid = addTask(courseId, m.subject, kind, due, m.threadUrl, notes);
            if (!tid.isEmpty()) {
                m.convertedToTask = true;
                rebuildDerivedState();
                saveToDisk();
            }
            return tid;
        }
    }
    return {};
}

bool Backend::dismissMailItem(const QString &mailId) {
    for (auto &m : m_mailItems) {
        if (m.id == mailId) {
            m.dismissed = true;
            rebuildDerivedState();
            saveToDisk();
            return true;
        }
    }
    return false;
}

void Backend::clearMailGist() {
    m_mailItems.clear();
    m_mailDigest.clear();
    m_mailLastSyncedIso.clear();
    rebuildDerivedState();
    saveToDisk();
    setStatus(tr("Cleared mail gist."));
}

QString Backend::formatClockTime(const QString &hhmm) const {
    if (m_use24HourClock)
        return hhmm;
    const QTime t = QTime::fromString(hhmm.trimmed(), "HH:mm");
    return t.isValid() ? t.toString("h:mm AP") : hhmm;
}

void Backend::testAiConnection() {
    if (m_aiBusy)
        return;
    m_aiBusy = true;
    emit busyChanged();
    postAiPrompt(QStringLiteral("Reply concisely."), QStringLiteral("Reply with OK"),
                 false, 0.0, 15000,
                 [this](const QString &, const QString &err) {
                     m_aiBusy = false;
                     emit busyChanged();
                     if (!err.isEmpty()) {
                         setError(tr("AI check failed: %1").arg(err));
                         return;
                     }
                     setStatus(tr("AI API connection verified."));
                 });
}

QString Backend::bluStatusMood() const {
    if (m_bluBusy)
        return QStringLiteral("thinking");
    if (m_overdueCount > 0)
        return QStringLiteral("alert");
    for (const auto &c : m_courses) {
        if (attendancePercent(c) >= 0 && attendancePercent(c) < c.minAttendance)
            return QStringLiteral("alert");
    }
    return QStringLiteral("idle");
}

QJsonObject Backend::buildBluContextObject(const QString &courseIdFilter) const {
    QJsonObject ctx;
    const QDateTime cur = now();
    ctx["nowIso"] = cur.toString(Qt::ISODate);
    ctx["dayOfWeek"] = cur.date().dayOfWeek();
    ctx["dayName"] = QLocale::c().dayName(cur.date().dayOfWeek(), QLocale::LongFormat);
    ctx["semester"] = m_semesterName;
    ctx["overallAttendancePercent"] = m_overallAttendance;
    ctx["dailyStudyGoalMinutes"] = m_dailyStudyGoalMinutes;
    ctx["focusMinutesToday"] = focusMinutesToday();
    ctx["studyStreakDays"] = m_studyStreakDays;

    QJsonArray coursesArr;
    for (const auto &c : m_courses) {
        if (!courseIdFilter.isEmpty() && c.id != courseIdFilter)
            continue;
        QJsonObject o;
        o["code"] = c.code;
        o["name"] = c.name;
        o["attended"] = c.attended;
        o["totalClasses"] = c.totalClasses;
        o["minAttendance"] = c.minAttendance;
        o["attendancePercent"] = attendancePercent(c);
        o["attendanceCountsKnown"] = attendanceCountsKnown(c);
        o["attendanceSource"] = QJsonObject::fromVariantMap(c.attendanceSnapshot);
        o["safeToSkip"] = attendanceSkip(c);
        o["mustAttend"] = attendanceNeed(c);
        o["credits"] = c.credits;
        QJsonArray syl;
        for (const auto &u : m_syllabusUnits) {
            if (u.courseId == c.id)
                syl.append(QJsonObject{{"title", u.title}, {"topics", u.topics}, {"status", u.status}});
        }
        o["syllabus"] = syl;
        coursesArr.append(o);
    }
    ctx["courses"] = coursesArr;

    QJsonArray slotsArr;
    for (const auto &s : m_slots) {
        if (!courseIdFilter.isEmpty() && s.courseId != courseIdFilter)
            continue;
        const Course *c = findCourse(s.courseId);
        slotsArr.append(QJsonObject{
            {"dayOfWeek", s.dayOfWeek},
            {"start", s.startTime},
            {"end", s.endTime},
            {"courseCode", c ? c->code : QString()},
            {"kind", s.kind},
            {"room", s.room}
        });
    }
    ctx["timetable"] = slotsArr;

    QJsonArray tasksArr;
    for (const auto &t : m_tasks) {
        if (t.completed || (!courseIdFilter.isEmpty() && t.courseId != courseIdFilter))
            continue;
        const Course *c = findCourse(t.courseId);
        tasksArr.append(QJsonObject{
            {"title", t.title},
            {"kind", t.kind},
            {"dueIso", t.dueIso},
            {"courseCode", c ? c->code : QString()}
        });
    }
    ctx["pendingDeadlines"] = tasksArr;

    ctx["dueFlashcardCount"] = m_dueFlashcardCount;
    return ctx;
}

void Backend::applyOfflineCourseworkSummary(const QString &courseIdFilter) {
    QStringList lines;
    lines << QStringLiteral("**Blu Offline Coursework Brief**");
    if (m_courses.isEmpty()) {
        lines << tr("No courses synced yet. Connect Moodle or Google Classroom in Settings, or add a course to get started.");
    } else {
        for (const auto &c : m_courses) {
            if (!courseIdFilter.isEmpty() && c.id != courseIdFilter)
                continue;
            const double pct = attendancePercent(c);
            const int need = attendanceNeed(c);
            const int skip = attendanceSkip(c);
            QString attStatus = !attendanceCountsKnown(c)
                                    ? (pct < 0 ? tr("No attendance data") : tr("%1% reported; session counts unknown. Skip advice unavailable.").arg(pct, 0, 'f', 1))
                                    : (attendanceTotal(c) == 0)
                                    ? tr("No classes logged")
                                    : (need > 0 ? tr("**%1%** (Attend next %2 to hit %3%)").arg(pct, 0, 'f', 1).arg(need).arg(c.minAttendance)
                                                : tr("**%1%** (Safe to skip %2)").arg(pct, 0, 'f', 1).arg(skip));
            QStringList activeUnits;
            int doneCount = 0;
            int totalUnits = 0;
            for (const auto &u : m_syllabusUnits) {
                if (u.courseId == c.id) {
                    ++totalUnits;
                    if (u.status == "done")
                        ++doneCount;
                    else if (activeUnits.size() < 2)
                        activeUnits << u.title;
                }
            }
            lines << QStringLiteral("- **%1 · %2**: %3 · Syllabus %4/%5%6")
                         .arg(c.code, c.name, attStatus)
                         .arg(doneCount)
                         .arg(totalUnits)
                         .arg(activeUnits.isEmpty() ? QString() : QStringLiteral(" · Focus: ") + activeUnits.join(", "));
        }
    }
    if (m_pendingTaskCount > 0)
        lines << tr("\n**Pending Deadlines**: %1 open (%2 overdue).").arg(m_pendingTaskCount).arg(m_overdueCount);
    m_bluSummary = lines.join("\n");
    emit bluChanged();
    saveToDisk();
}

void Backend::applyOfflineScheduleOptimizer() {
    QVariantList plan;
    const QDate today = now().date();
    const QTime curTime = now().time();

    // Rank courses by lowest attendance risk, upcoming exam/task urgency, and open syllabus units
    struct RankedCourse {
        QString id;
        QString code;
        QString name;
        QString reason;
        QString priority;
        double score = 0.0;
    };
    QVector<RankedCourse> ranked;
    for (const auto &c : m_courses) {
        double score = 0.0;
        QStringList reasons;
        const int need = attendanceNeed(c);
        if (need > 0) {
            score += 60.0 + need * 5.0;
            reasons << tr("Attendance below %1% (need %2)").arg(c.minAttendance).arg(need);
        }
        int openTasks = 0;
        for (const auto &t : m_tasks) {
            if (!t.completed && t.courseId == c.id)
                ++openTasks;
        }
        if (openTasks > 0) {
            score += openTasks * 25.0;
            reasons << tr("%1 pending deadline(s)").arg(openTasks);
        }
        int todoUnits = 0;
        QString nextTopic;
        for (const auto &u : m_syllabusUnits) {
            if (u.courseId == c.id && u.status != "done") {
                ++todoUnits;
                if (nextTopic.isEmpty())
                    nextTopic = u.title;
            }
        }
        if (todoUnits > 0) {
            score += todoUnits * 8.0;
            reasons << tr("Cover %1").arg(nextTopic);
        }
        if (reasons.isEmpty())
            reasons << tr("Keep %1% momentum with active recall").arg(c.minAttendance);
        RankedCourse rc;
        rc.id = c.id;
        rc.code = c.code;
        rc.name = c.name;
        rc.reason = reasons.join(" · ");
        rc.priority = (score >= 45.0) ? "high" : (score >= 15.0 ? "medium" : "normal");
        rc.score = score;
        ranked.append(rc);
    }
    std::sort(ranked.begin(), ranked.end(), [](const RankedCourse &a, const RankedCourse &b) {
        return a.score > b.score;
    });

    if (ranked.isEmpty()) {
        RankedCourse fallback;
        fallback.code = "STUDY";
        fallback.name = tr("Study Block");
        fallback.reason = tr("Connect a college service or add courses so Blu can target your exact subjects.");
        fallback.priority = "medium";
        ranked.append(fallback);
    }

    auto slotFree = [&](int dow, int startMin, int durMin) {
        const int endMin = startMin + durMin;
        for (const auto &s : m_slots) {
            if (s.dayOfWeek != dow)
                continue;
            const QTime st = QTime::fromString(s.startTime, "HH:mm");
            const QTime en = QTime::fromString(s.endTime, "HH:mm");
            if (!st.isValid() || !en.isValid())
                continue;
            const int sMin = st.hour() * 60 + st.minute();
            const int eMin = en.hour() * 60 + en.minute();
            if (startMin < eMin && endMin > sMin)
                return false;
        }
        return true;
    };

    const QVector<int> candidateHours = {9, 11, 14, 16, 18, 20};
    int assigned = 0;
    for (int dOffset = 0; dOffset < 2 && assigned < 4; ++dOffset) {
        const QDate d = today.addDays(dOffset);
        const int dow = d.dayOfWeek();
        const QString dLabel = (dOffset == 0) ? tr("Today") : tr("Tomorrow");
        for (int hr : candidateHours) {
            if (assigned >= 4)
                break;
            if (dOffset == 0 && hr * 60 <= curTime.hour() * 60 + curTime.minute() + 15)
                continue;
            if (!slotFree(dow, hr * 60, 45))
                continue;
            const auto &rc = ranked[assigned % ranked.size()];
            QVariantMap blk;
            blk["id"] = makeId();
            blk["dayOfWeek"] = dow;
            blk["dateIso"] = d.toString(Qt::ISODate);
            blk["dayLabel"] = dLabel;
            blk["startTime"] = QStringLiteral("%1:00").arg(hr, 2, 10, QLatin1Char('0'));
            blk["durationMin"] = 45;
            blk["courseId"] = rc.id;
            blk["courseCode"] = rc.code;
            blk["title"] = rc.name.isEmpty() ? tr("Focused Study Block") : tr("%1 Deep Work").arg(rc.code);
            blk["reason"] = rc.reason;
            blk["priority"] = rc.priority;
            blk["applied"] = false;
            plan.append(blk);
            ++assigned;
        }
    }

    m_bluSchedulePlan = plan;
    m_bluLastOptimizedIso = now().toString("HH:mm");
    emit bluChanged();
    saveToDisk();
}

namespace {

QString loadSkillResource(const QString &qrcPath) {
    QFile f(qrcPath);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    return QString::fromUtf8(f.readAll()).trimmed();
}

QString context7ResponseText(const QByteArray &raw) {
    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(raw, &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject())
        return {};
    QStringList sections;
    const QJsonObject result = doc.object();
    for (const QJsonValue &value : result.value(QStringLiteral("infoSnippets")).toArray()) {
        const QString content = value.toObject().value(QStringLiteral("content")).toString().trimmed();
        if (!content.isEmpty()) sections.append(content);
    }
    for (const QJsonValue &value : result.value(QStringLiteral("codeSnippets")).toArray()) {
        const QJsonObject snippet = value.toObject();
        const QString title = snippet.value(QStringLiteral("codeTitle")).toString().trimmed();
        if (!title.isEmpty()) sections.append(QStringLiteral("## %1").arg(title));
        for (const QJsonValue &codeValue : snippet.value(QStringLiteral("codeList")).toArray()) {
            const QJsonObject code = codeValue.toObject();
            const QString text = code.value(QStringLiteral("code")).toString().trimmed();
            if (!text.isEmpty()) sections.append(text);
        }
    }
    return sections.join(QStringLiteral("\n\n")).trimmed().left(2600);
}

QString formatByteSize(qint64 bytes) {
    if (bytes < 1024)
        return QString::number(bytes) + " B";
    if (bytes < 1024 * 1024)
        return QString::number(bytes / 1024.0, 'f', 1) + " KB";
    return QString::number(bytes / (1024.0 * 1024.0), 'f', 1) + " MB";
}

QString detectContext7Library(const QString &question) {
    static const QList<QPair<QString, QString>> kKnownLibs = {
        {"next.js", "next.js"}, {"nextjs", "next.js"}, {"react", "react"}, {"vue", "vue"},
        {"tailwind", "tailwindcss"}, {"prisma", "prisma"}, {"supabase", "supabase"},
        {"qt6", "qt"}, {"qt quick", "qt"}, {"qml", "qt"}, {"express", "express"},
        {"fastapi", "fastapi"}, {"django", "django"}, {"vite", "vite"},
        {"typescript", "typescript"}, {"postgres", "postgresql"}, {"chrome devtools", "chrome-devtools"},
        {"playwright", "playwright"}, {"puppeteer", "puppeteer"}
    };
    const QString low = question.toLower();
    if (low.startsWith("/docs ")) {
        const QString rest = question.mid(6).trimmed();
        return rest.section(' ', 0, 0).trimmed();
    }
    for (const auto &pair : kKnownLibs) {
        if (low.contains(pair.first))
            return pair.second;
    }
    return {};
}

} // namespace

void Backend::pickBluAttachment() {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFile(
        tr("Attach Image, PDF, Code, HAR, or Log for Blu"),
        tr("Images, PDF & Text (*.png *.jpg *.jpeg *.webp *.gif *.pdf *.txt *.md *.log *.json *.har *.csv *.py *.js *.ts *.tsx *.jsx *.html *.css *.cpp *.h *.qml *.sql *.yaml *.yml)"),
        QStringLiteral("*.png *.jpg *.jpeg *.webp *.gif *.pdf *.txt *.md *.log *.json *.har *.csv *.py *.js *.ts *.tsx *.jsx *.html *.css *.cpp *.h *.qml *.sql *.yaml *.yml"),
        [this](const QString &path, const QString &err) {
            if (!err.isEmpty()) {
                setError(err);
                return;
            }
            if (!path.isEmpty())
                addBluAttachment(path);
        });
}

bool Backend::addBluAttachment(const QString &pathOrUrl) {
    QString localPath = pathOrUrl.trimmed();
    if (localPath.isEmpty())
        return false;
    if (localPath.startsWith("file://"))
        localPath = QUrl(localPath).toLocalFile();

    QFileInfo info(localPath);
    if (!info.exists() || !info.isFile()) {
        setError(tr("Attachment not found: %1").arg(localPath));
        return false;
    }
    if (info.size() > 8 * 1024 * 1024) {
        setError(tr("File exceeds 8 MB limit: %1").arg(info.fileName()));
        return false;
    }
    const QString absPath = info.absoluteFilePath();
    for (const auto &v : m_bluAttachments) {
        if (v.toMap().value("path").toString() == absPath)
            return true;
    }
    while (m_bluAttachments.size() >= 6)
        m_bluAttachments.removeFirst();

    const QMimeDatabase db;
    const QString mime = db.mimeTypeForFile(info).name();
    const QString ext = info.suffix().toLower();
    const bool isImage = mime.startsWith("image/") || ext == "png" || ext == "jpg"
                         || ext == "jpeg" || ext == "webp" || ext == "gif";
    const bool isPdf = (ext == "pdf" || mime == "application/pdf");

    QVariantMap item;
    item["path"] = absPath;
    item["name"] = info.fileName();
    item["mimeType"] = mime.isEmpty() ? QStringLiteral("application/octet-stream") : mime;
    item["isImage"] = isImage;
    item["isPdf"] = isPdf;
    item["previewUrl"] = isImage ? QUrl::fromLocalFile(absPath).toString() : QString();
    item["sizeLabel"] = formatByteSize(info.size());

    m_bluAttachments.append(item);
    emit bluChanged();
    setStatus(tr("Attached %1 to Blu composer.").arg(info.fileName()));
    return true;
}

bool Backend::removeBluAttachment(int index) {
    if (index < 0 || index >= m_bluAttachments.size())
        return false;
    m_bluAttachments.removeAt(index);
    emit bluChanged();
    return true;
}

void Backend::clearBluAttachments() {
    if (m_bluAttachments.isEmpty())
        return;
    m_bluAttachments.clear();
    emit bluChanged();
}

void Backend::fetchContext7Docs(const QString &libraryName, const QString &query) {
    if (!m_bluContext7Enabled) {
        setError(tr("Enable Context7 Live Docs in Settings first."));
        return;
    }
    const QString lib = libraryName.trimmed();
    if (lib.isEmpty())
        return;
    const QString q = query.trimmed().isEmpty() ? lib : query.trimmed();

    QUrl searchUrl(QStringLiteral("https://context7.com/api/v2/libs/search"));
    QUrlQuery sq;
    sq.addQueryItem(QStringLiteral("libraryName"), lib);
    sq.addQueryItem(QStringLiteral("query"), q);
    searchUrl.setQuery(sq);

    QNetworkRequest req(searchUrl);
    req.setTransferTimeout(5000);
    setStatus(tr("Searching Context7 docs for %1...").arg(lib));
    QNetworkReply *reply = m_network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, lib, q] {
        const QByteArray raw = reply->readAll();
        const auto err = reply->error();
        const QString errStr = reply->errorString();
        reply->deleteLater();
        if (!m_bluContext7Enabled)
            return;
        if (err != QNetworkReply::NoError) {
            setError(tr("Context7 search failed: %1").arg(errStr));
            return;
        }
        QJsonParseError parseError;
        const QJsonDocument searchDoc = QJsonDocument::fromJson(raw, &parseError);
        if (parseError.error != QJsonParseError::NoError || !searchDoc.isObject()) {
            setError(tr("Context7 returned an unreadable library search response."));
            return;
        }
        const QJsonArray results = searchDoc.object().value("results").toArray();
        if (results.isEmpty()) {
            setStatus(tr("No Context7 library matched \"%1\".").arg(lib));
            return;
        }
        const QString libId = results.first().toObject().value("id").toString();
        if (libId.isEmpty()) {
            setError(tr("Context7 matched a library without returning its ID."));
            return;
        }

        QUrl ctxUrl(QStringLiteral("https://context7.com/api/v2/context"));
        QUrlQuery cq;
        cq.addQueryItem(QStringLiteral("libraryId"), libId);
        cq.addQueryItem(QStringLiteral("query"), q);
        cq.addQueryItem(QStringLiteral("type"), QStringLiteral("json"));
        ctxUrl.setQuery(cq);

        QNetworkRequest ctxReq(ctxUrl);
        ctxReq.setTransferTimeout(6000);
        QNetworkReply *ctxReply = m_network.get(ctxReq);
        connect(ctxReply, &QNetworkReply::finished, this, [this, ctxReply, libId, lib, q] {
            const QByteArray docRaw = ctxReply->readAll();
            const auto docErr = ctxReply->error();
            const QString docError = ctxReply->errorString();
            ctxReply->deleteLater();
            if (!m_bluContext7Enabled)
                return;
            if (docErr != QNetworkReply::NoError) {
                setError(tr("Context7 documentation request failed: %1").arg(docError));
                return;
            }
            m_bluContext7Snippet = context7ResponseText(docRaw);
            if (m_bluContext7Snippet.isEmpty()) {
                setStatus(tr("Context7 returned no documentation for %1.").arg(lib));
                return;
            }
            m_bluLastContext7Lib = libId;
            m_bluLastContext7LibraryName = lib;
            m_bluLastContext7Query = q;
            emit bluChanged();
            setStatus(tr("Context7 loaded docs for %1 (%2).").arg(lib, libId));
        });
    });
}

Backend::BluRequestAnalysis Backend::analyzeBluRequest(const QString &question, const QString &explicitCourseId) const {
    BluRequestAnalysis res;
    res.resolvedCourseId = matchCourseIdForText(question, explicitCourseId);
    const QString low = question.toLower().trimmed();

    static const QRegularExpression fileRe(
        R"((^/export\b|^/file\b|\b(save|write|create|export|make|generate|dump)\b[^.]{0,40}\b(file|\.md|markdown|disk|external|folder|documents?)\b))",
        QRegularExpression::CaseInsensitiveOption);
    res.wantsExternalFile = fileRe.match(low).hasMatch();

    static const QRegularExpression explicitStudyRe(
        R"((^/study\b|^/notes\b|^/guide\b|\b(study\s*guide|cheat\s*sheet|cheatsheet|revision\s*notes?|make\s*notes?|take\s*notes?|create\s*notes?|write\s*notes?|summary\s*notes?|prep\s*guide|notes\s+(for|on))\b))",
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression helpVerbRe(
        R"(\b(help\s+(me\s+)?with|explain|teach\s+me|struggling\s+with|stuck\s+on|walk\s+me\s+through|revise|prepare\s+for|cram)\b)",
        QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression guardRe(
        R"(\b(skip|bunk|attendance|timetable|schedule|mail|gmail|localhost|console|har|devtools|chrome|playwright)\b)",
        QRegularExpression::CaseInsensitiveOption);

    const bool explicitStudy = explicitStudyRe.match(low).hasMatch();
    const bool subjectHelp = helpVerbRe.match(low).hasMatch() && !res.resolvedCourseId.isEmpty() && !guardRe.match(low).hasMatch();

    if (res.wantsExternalFile)
        res.intent = BluIntent::ExternalStudyFile;
    else if (explicitStudy || subjectHelp)
        res.intent = BluIntent::StudyGuide;
    else
        res.intent = BluIntent::Chat;

    // Extract clean topic hint for naming notes / offline fallbacks
    QString cleanTopic = question.trimmed();
    cleanTopic.remove(QRegularExpression(R"(^/(?:study|notes|guide|export|file)\s+)", QRegularExpression::CaseInsensitiveOption));
    if (const Course *c = findCourse(res.resolvedCourseId))
        res.topicHint = cleanTopic.isEmpty() ? c->code : cleanTopic.left(60);
    else
        res.topicHint = cleanTopic.left(60);

    return res;
}

void Backend::deliverOfflineStudyGuide(const BluRequestAnalysis &analysis,
                                       const QString &question,
                                       const QVariantList &attachmentsSnapshot) {
    const Course *course = findCourse(analysis.resolvedCourseId);
    const QString courseCode = course ? course->code : tr("General");
    const QString title = course
                              ? QStringLiteral("%1 Study Guide").arg(course->code)
                              : (analysis.topicHint.isEmpty() ? tr("Blu Study Guide") : analysis.topicHint.left(48));

    QStringList md;
    md << QStringLiteral("## Focus & Priorities (%1)").arg(course ? (course->code + " — " + course->name) : tr("General"));
    if (course) {
        const double pct = attendancePercent(*course);
        const int need = attendanceNeed(*course);
        const int skip = attendanceSkip(*course);
        if (pct < 0) {
            md << tr("- **Attendance:** No attendance data.");
        } else if (!attendanceCountsKnown(*course)) {
            md << tr("- **Attendance:** %1% reported. Session counts unknown.").arg(pct, 0, 'f', 1);
        } else {
            md << tr("- **Attendance:** %1% (%2/%3 · %4)")
                      .arg(pct, 0, 'f', 1)
                      .arg(attendanceAttended(*course))
                      .arg(attendanceTotal(*course))
                      .arg(need > 0 ? tr("Attend next %n", "", need) : tr("Safe to skip %n", "", skip));
        }
        if (!course->room.isEmpty() || !course->instructor.isEmpty())
            md << QStringLiteral("- **Details:** %1").arg(QStringList{course->instructor, course->room}.join(" · "));
    }

    QStringList deadlineLines;
    for (const auto &t : m_tasks) {
        if (!t.completed && (analysis.resolvedCourseId.isEmpty() || t.courseId == analysis.resolvedCourseId))
            deadlineLines << QStringLiteral("- [ ] **%1** (%2 · %3)").arg(t.title, t.kind, t.dueIso);
    }
    if (!deadlineLines.isEmpty()) {
        md << QStringLiteral("\n## Upcoming Deadlines & Exams");
        md << deadlineLines.join("\n");
    }

    QStringList sylLines;
    QStringList cardLines;
    for (const auto &u : m_syllabusUnits) {
        if (!analysis.resolvedCourseId.isEmpty() && u.courseId != analysis.resolvedCourseId)
            continue;
        const QString mark = u.status == "done" ? "x" : " ";
        sylLines << QStringLiteral("- [%1] **%2**%3").arg(mark, u.title, u.topics.isEmpty() ? QString() : (" — " + u.topics));
        if (!u.topics.trimmed().isEmpty())
            cardLines << QStringLiteral("%1 :: %2").arg(u.title, u.topics.trimmed());
    }
    if (!sylLines.isEmpty()) {
        md << QStringLiteral("\n## Syllabus Breakdown");
        md << sylLines.join("\n");
    }

    md << QStringLiteral("\n## Study Prompt & Summary");
    md << QStringLiteral("> Question: %1").arg(question);
    if (!analysis.selectedSources.isEmpty()) md << QStringLiteral("\n## Selected material\n%1").arg(analysis.selectedSources);
    for (const auto &v : attachmentsSnapshot) {
        const QVariantMap a = v.toMap();
        if (a.value("isPdf").toBool()) {
            const QString ex = extractPdfSnippet(a.value("path").toString(), 1800);
            if (!ex.isEmpty())
                md << QStringLiteral("\n### PDF Excerpt (%1)\n%2").arg(a.value("name").toString(), ex);
        }
    }

    if (!cardLines.isEmpty()) {
        md << QStringLiteral("\n## Active Recall Flashcards");
        md << cardLines.join("\n");
    }

    const QString body = md.join("\n");
    createBluDraft("study", analysis.resolvedCourseId, title, body, analysis.wantsExternalFile);
    m_bluMessages.append(QVariantMap{
        {"conversationId", analysis.resolvedCourseId}, {"courseId", analysis.resolvedCourseId},
        {"role", "blu"}, {"isDraftNotice", true}, {"text", tr("Prepared an offline study draft from your saved material. Review it before saving; no note, cards, or external file has been created.")},
        {"time", now().toString("HH:mm")}, {"isError", false}});
    emit bluChanged(); saveToDisk();
}

void Backend::askBlu(const QString &question, const QString &courseId) {
    askBluWithSelectedSources(question, courseId, {});
}

void Backend::askBluWithSelectedSources(const QString &question, const QString &courseId, const QString &sources) {
    QString q = question.trimmed();
    if ((q.isEmpty() && m_bluAttachments.isEmpty()) || m_bluBusy)
        return;
    if (q.isEmpty())
        q = tr("Analyze the attached file(s)/image(s) and explain any issues or key takeaways.");

    BluRequestAnalysis analysis = analyzeBluRequest(q, courseId);
    analysis.selectedSources = sources;
    m_bluActiveCourseId = analysis.resolvedCourseId;
    const QVariantList attachmentsSnapshot = m_bluAttachments;
    QVariantList msgAttachments;
    for (const auto &v : attachmentsSnapshot) {
        const QVariantMap a = v.toMap();
        msgAttachments.append(QVariantMap{
            {"name", a.value("name")},
            {"isImage", a.value("isImage")},
            {"previewUrl", a.value("previewUrl")},
            {"sizeLabel", a.value("sizeLabel")}
        });
    }

    const QString tLabel = now().toString("HH:mm");
    m_bluMessages.append(QVariantMap{
        {"conversationId", analysis.resolvedCourseId}, {"courseId", analysis.resolvedCourseId},
        {"role", "user"},
        {"text", q},
        {"time", tLabel},
        {"isError", false},
        {"attachments", msgAttachments}
    });
    int threadCount = 0;
    for (const auto &message : m_bluMessages)
        if (message.toMap().value("conversationId").toString() == analysis.resolvedCourseId) ++threadCount;
    for (int i = 0; threadCount > 30 && i < m_bluMessages.size();) {
        if (m_bluMessages[i].toMap().value("conversationId").toString() == analysis.resolvedCourseId) {
            m_bluMessages.removeAt(i); --threadCount;
        } else ++i;
    }
    m_bluAttachments.clear();
    emit bluChanged();
    if (analysis.intent != BluIntent::Chat && m_bluAutoGuideToStudy) emit bluStudyRequested(analysis.resolvedCourseId);

    if (effectiveAiApiKey().isEmpty() && m_aiEndpoint.isEmpty()) {
        if (analysis.intent != BluIntent::Chat) {
            deliverOfflineStudyGuide(analysis, q, attachmentsSnapshot);
            return;
        }
        applyOfflineCourseworkSummary(analysis.resolvedCourseId);
        QString extra;
        if (!attachmentsSnapshot.isEmpty())
            extra = tr("\n\nAttached files queued: %1 (add an AI key in Settings to inspect images/files live).").arg(attachmentsSnapshot.size());
        m_bluMessages.append(QVariantMap{
        {"conversationId", analysis.resolvedCourseId}, {"courseId", analysis.resolvedCourseId},
            {"role", "blu"},
            {"text", tr("Add a Gemini or OpenAI API key in **Settings -> AI Mail Gist** for live tutoring & multimodal vision answers.\n\nMeanwhile, here is your live coursework snapshot:\n\n%1%2").arg(m_bluSummary, extra)},
            {"time", now().toString("HH:mm")},
            {"isError", false}
        });
        emit bluChanged();
        saveToDisk();
        return;
    }

    m_bluBusy = true;
    emit bluChanged();

    const QString autoLib = m_bluContext7Enabled && sources.isEmpty() && attachmentsSnapshot.isEmpty() ? detectContext7Library(q) : QString();
    const bool contextCacheMatches = !autoLib.isEmpty()
        && m_bluLastContext7LibraryName.compare(autoLib, Qt::CaseInsensitive) == 0
        && m_bluLastContext7Query == q;
    if (!autoLib.isEmpty() && !contextCacheMatches) {
        QUrl searchUrl(QStringLiteral("https://context7.com/api/v2/libs/search"));
        QUrlQuery sq;
        sq.addQueryItem(QStringLiteral("libraryName"), autoLib);
        sq.addQueryItem(QStringLiteral("query"), q.left(180));
        searchUrl.setQuery(sq);
        QNetworkRequest req(searchUrl);
        req.setTransferTimeout(2800);
        QNetworkReply *reply = m_network.get(req);
        connect(reply, &QNetworkReply::finished, this, [this, reply, q, autoLib, analysis, attachmentsSnapshot] {
            const QByteArray raw = reply->readAll();
            const bool ok = (reply->error() == QNetworkReply::NoError);
            reply->deleteLater();
            if (!m_bluContext7Enabled) {
                finishAskBlu(q, analysis, {}, attachmentsSnapshot);
                return;
            }
            if (!ok) {
                setStatus(tr("Live documentation is unavailable; answering without Context7."));
                finishAskBlu(q, analysis, {}, attachmentsSnapshot);
                return;
            }
            const QJsonArray results = QJsonDocument::fromJson(raw).object().value("results").toArray();
            const QString libId = results.isEmpty() ? QString() : results.first().toObject().value("id").toString();
            if (libId.isEmpty()) {
                finishAskBlu(q, analysis, {}, attachmentsSnapshot);
                return;
            }
            QUrl ctxUrl(QStringLiteral("https://context7.com/api/v2/context"));
            QUrlQuery cq;
            cq.addQueryItem(QStringLiteral("libraryId"), libId);
            cq.addQueryItem(QStringLiteral("query"), q.left(180));
            cq.addQueryItem(QStringLiteral("type"), QStringLiteral("json"));
            ctxUrl.setQuery(cq);
            QNetworkRequest ctxReq(ctxUrl);
            ctxReq.setTransferTimeout(3200);
            QNetworkReply *ctxReply = m_network.get(ctxReq);
            connect(ctxReply, &QNetworkReply::finished, this, [this, ctxReply, libId, autoLib, q, analysis, attachmentsSnapshot] {
                QString snippet;
                if (ctxReply->error() == QNetworkReply::NoError) {
                    const QString txt = context7ResponseText(ctxReply->readAll());
                    if (!txt.isEmpty() && m_bluContext7Enabled) {
                        m_bluLastContext7Lib = libId;
                        m_bluLastContext7LibraryName = autoLib;
                        m_bluLastContext7Query = q;
                        m_bluContext7Snippet = txt;
                        snippet = txt;
                        emit bluChanged();
                    }
                }
                ctxReply->deleteLater();
                if (!m_bluContext7Enabled)
                    snippet.clear();
                finishAskBlu(q, analysis, snippet, attachmentsSnapshot);
            });
        });
        return;
    }

    finishAskBlu(q, analysis, contextCacheMatches ? m_bluContext7Snippet : QString(), attachmentsSnapshot);
}

void Backend::finishAskBlu(const QString &q,
                           const BluRequestAnalysis &analysis,
                           const QString &context7Snippet,
                           const QVariantList &attachmentsSnapshot) {
    QVariantList imageParts;
    QStringList fileTexts;
    for (const auto &v : attachmentsSnapshot) {
        const QVariantMap a = v.toMap();
        const QString path = a.value("path").toString();
        const QString name = a.value("name").toString();
        if (a.value("isImage").toBool()) {
            QFile f(path);
            if (f.open(QIODevice::ReadOnly)) {
                const QByteArray bytes = f.read(6 * 1024 * 1024);
                imageParts.append(QVariantMap{
                    {"mimeType", a.value("mimeType", QStringLiteral("image/png")).toString()},
                    {"base64", QString::fromLatin1(bytes.toBase64())}
                });
                fileTexts.append(QStringLiteral("[Attached Image: %1 (%2)]").arg(name, a.value("sizeLabel").toString()));
            }
        } else if (a.value("isPdf").toBool()) {
            const QString pdfTxt = extractPdfSnippet(path, 3500);
            fileTexts.append(QStringLiteral("--- Attached PDF: %1 ---\n%2").arg(name, pdfTxt.isEmpty() ? tr("(No selectable text extracted)") : pdfTxt));
        } else {
            QFile f(path);
            if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
                const QString body = QString::fromUtf8(f.read(32768)).left(6000);
                fileTexts.append(QStringLiteral("--- Attached File: %1 ---\n%2").arg(name, body));
            }
        }
    }

    const QString toneNote = (m_bluPersonality == "socratic")
                                 ? QStringLiteral("Guide with sharp clarifying questions and concise steps rather than dumping full solutions immediately.")
                                 : ((m_bluPersonality == "strict")
                                        ? QStringLiteral("Be a strict exam-focused mentor: terse, direct, zero fluff, call out attendance and deadline risks bluntly.")
                                        : ((m_bluPersonality == "humble_sassy")
                                               ? QStringLiteral("Be a humble sassy coach: crystal-clear, actionable study steps in structured Markdown, honest about uncertainty, gently playful with a wink of sass, never fluffy or sycophantic; own mistakes and keep the student in charge.")
                                               : QStringLiteral("Be a supportive, crystal-clear coach with actionable study steps and structured Markdown bullets.")));
    const QString cavemanSkill = m_bluCavemanMode ? loadSkillResource(QStringLiteral(":/skills/caveman.md")) : QString();
    const QString devtoolsSkill = loadSkillResource(QStringLiteral(":/skills/devtools.md"));

    QString sysPrompt;
    const bool studyMode = (analysis.intent != BluIntent::Chat);
    if (studyMode) {
        sysPrompt = QStringLiteral(
            "You are Blu, Sapphire's academic tutor. %1 The student asked for study help — generate a Markdown study draft for the student to review before saving. Cite only provided sources; label missing context.\n"
            "Return STRICT VALID JSON ONLY (no markdown code fences around the outer JSON) matching:\n"
            "{\"title\":\"Concise note title <= 60 chars\","
            "\"chatReply\":\"2-3 sentence helpful reply explaining the proposed study note & flashcards plus 1 concrete next step.\","
            "\"markdownBody\":\"Well-structured Markdown study guide (## headings, worked examples/tables, pitfalls) ending with `## Active Recall Flashcards` containing 5-7 lines strictly formatted as `Term :: Definition` or `Q: ...\\nA: ...`\"}")
            .arg(toneNote);
    } else {
        sysPrompt = QStringLiteral(
            "You are Blu, the AI teacher and mascot inside Sapphire for a college student. %1 "
            "Use only the question and explicitly selected sources. Ask for missing material when needed. "
            "Cite exact course codes and supplied source names or PDF pages. Never invent sources, courses or attendance. A safeToSkip or mustAttend value of -1 means advice is unavailable; never calculate a substitute from percentages or weighted points.").arg(toneNote);
        if (!devtoolsSkill.isEmpty())
            sysPrompt += QStringLiteral("\n\n%1").arg(devtoolsSkill);
    }
    if (!cavemanSkill.isEmpty())
        sysPrompt += QStringLiteral("\n\nCRITICAL OUTPUT STYLE (Caveman Mode Active):\n%1").arg(cavemanSkill);

    QString userPrompt = QStringLiteral("Student question: %1").arg(q);
    if (!analysis.selectedSources.isEmpty())
        userPrompt += QStringLiteral("\n\nSelected material:\n%1").arg(analysis.selectedSources);
    if (!fileTexts.isEmpty())
        userPrompt += QStringLiteral("\n\nAttached User Files:\n%1").arg(fileTexts.join("\n\n"));
    if (!context7Snippet.isEmpty())
        userPrompt += QStringLiteral("\n\nLive Context7 Documentation (%1):\n%2").arg(m_bluLastContext7Lib, context7Snippet);

    const double temp = studyMode ? std::min(m_aiTemperature, 0.35) : m_aiTemperature;
    postAiPrompt(sysPrompt, userPrompt, studyMode, temp, studyMode ? 45000 : 35000,
                 [this, studyMode, analysis, q, attachmentsSnapshot](const QString &textOut, const QString &err) {
                     m_bluBusy = false;
                     if (!err.isEmpty()) {
                         if (studyMode) {
                             deliverOfflineStudyGuide(analysis, q, attachmentsSnapshot);
                             setError(tr("Blu AI offline fallback used: %1").arg(err));
                             return;
                         }
                         m_bluMessages.append(QVariantMap{
        {"conversationId", analysis.resolvedCourseId}, {"courseId", analysis.resolvedCourseId},
                             {"role", "blu"},
                             {"text", tr("I hit an API error: %1\n\nCheck your model (`gemini-2.5-flash`) & API key in **Settings -> AI Mail Gist**.").arg(err)},
                             {"time", now().toString("HH:mm")},
                             {"isError", true}
                         });
                         setError(tr("Blu AI error: %1").arg(err));
                     } else if (studyMode) {
                         QString noteTitle = analysis.topicHint;
                         QString chatReply;
                         QString mdBody;
                         QJsonParseError pe;
                         const QJsonDocument doc = QJsonDocument::fromJson(textOut.toUtf8(), &pe);
                         if (pe.error == QJsonParseError::NoError && doc.isObject()) {
                             const QJsonObject obj = doc.object();
                             if (!obj.value("title").toString().trimmed().isEmpty())
                                 noteTitle = obj.value("title").toString().trimmed();
                             chatReply = obj.value("chatReply").toString().trimmed();
                             mdBody = obj.value("markdownBody").toString().trimmed();
                         }
                         if (mdBody.isEmpty())
                             mdBody = textOut;
                         if (noteTitle.isEmpty())
                             noteTitle = tr("Blu Study Guide");
                         createBluDraft("study", analysis.resolvedCourseId, noteTitle, mdBody, analysis.wantsExternalFile);
                         m_bluMessages.append(QVariantMap{
                             {"conversationId", analysis.resolvedCourseId}, {"courseId", analysis.resolvedCourseId},
                             {"role", "blu"}, {"isDraftNotice", true}, {"text", tr("Your study draft is ready to review. Edit it, then choose Save / Apply when it looks right.")},
                             {"time", now().toString("HH:mm")}, {"isError", false}
                         });
                     } else {
                         m_bluMessages.append(QVariantMap{
        {"conversationId", analysis.resolvedCourseId}, {"courseId", analysis.resolvedCourseId},
                             {"role", "blu"},
                             {"text", textOut},
                             {"time", now().toString("HH:mm")},
                             {"isError", false}
                         });
                     }
                     emit bluChanged();
                     saveToDisk();
                 },
                 imageParts);
}

void Backend::summarizeCourseworkWithBlu(const QString &courseId) {
    if (m_bluBusy)
        return;

    if (effectiveAiApiKey().isEmpty() && m_aiEndpoint.isEmpty()) {
        applyOfflineCourseworkSummary(courseId);
        setStatus(tr("Generated offline coursework brief (add AI key for deep LLM tutoring)."));
        return;
    }

    const QJsonObject ctx = buildBluContextObject(courseId);
    const QString sysPrompt = QStringLiteral(
        "You are Blu, Sapphire's AI teacher. Synthesize the student's coursework, attached PDF excerpts, notes, syllabus progress, deadlines, "
        "and Moodle attendance into a crisp, high-signal Markdown study brief with concrete priorities.");
    const QString userPrompt = QStringLiteral(
        "Create a concise Coursework & Attendance Brief (under 240 words) with bullet points per priority course, what to study next, and attendance safety:\n%1")
                                   .arg(QString::fromUtf8(QJsonDocument(ctx).toJson(QJsonDocument::Compact)));

    m_bluBusy = true;
    emit bluChanged();
    postAiPrompt(sysPrompt, userPrompt, false, 0.25, 30000,
                 [this, courseId](const QString &textOut, const QString &err) {
                     m_bluBusy = false;
                     if (!err.isEmpty()) {
                         applyOfflineCourseworkSummary(courseId);
                         setError(tr("Blu brief failed (showing offline brief): %1").arg(err));
                         return;
                     }
                     m_bluSummary = textOut;
                     emit bluChanged();
                     saveToDisk();
                     setStatus(tr("Blu updated your coursework brief."));
                 });
}

void Backend::optimizeScheduleWithBlu() {
    if (m_bluBusy)
        return;

    if (effectiveAiApiKey().isEmpty() && m_aiEndpoint.isEmpty()) {
        applyOfflineScheduleOptimizer();
        setStatus(tr("Generated conflict-free offline schedule blocks."));
        return;
    }

    const QDate planDate = now().date();
    const QJsonObject ctx = buildBluContextObject();
    const QString sysPrompt = QStringLiteral(
        "You are Blu, Sapphire's academic scheduler. Return strict JSON ONLY with no markdown fences matching: "
        "{\"summary\":\"2-sentence strategy summarizing attendance priorities & exam prep\","
        "\"blocks\":[{\"dayOfWeek\":1,\"dayLabel\":\"Today|Tomorrow|Wed\",\"startTime\":\"HH:mm\",\"durationMin\":45,"
        "\"courseCode\":\"CODE\",\"title\":\"Concise study focus\",\"reason\":\"Why this time & course\",\"priority\":\"high|medium|normal\"}]}");
    const QString userPrompt = QStringLiteral(
        "Avoid ALL conflicts with timetable[] classes! Fill 4 open slots across Today/Tomorrow prioritized by lowest attendance, pending deadlines/exams, and unfinished syllabus:\n%1")
                                   .arg(QString::fromUtf8(QJsonDocument(ctx).toJson(QJsonDocument::Compact)));

    m_bluBusy = true;
    emit bluChanged();
    postAiPrompt(sysPrompt, userPrompt, true, 0.2, 30000,
                 [this, planDate](const QString &textOut, const QString &err) {
                     m_bluBusy = false;
                     if (!err.isEmpty()) {
                         applyOfflineScheduleOptimizer();
                         setError(tr("Blu schedule AI failed (used offline optimizer): %1").arg(err));
                         return;
                     }
                     QJsonParseError parseErr;
                     const QJsonDocument parsed = QJsonDocument::fromJson(textOut.toUtf8(), &parseErr);
                     if (parseErr.error != QJsonParseError::NoError || !parsed.isObject()) {
                         applyOfflineScheduleOptimizer();
                         setError(tr("Blu returned unexpected schedule format; used offline optimizer."));
                         return;
                     }
                     const QJsonObject obj = parsed.object();
                     const QString summary = obj.value("summary").toString().trimmed();
                     if (!summary.isEmpty())
                         m_bluSummary = summary;

                     QVariantList plan;
                     for (const auto &v : obj.value("blocks").toArray()) {
                         const QJsonObject b = v.toObject();
                         const QString code = b.value("courseCode").toString().trimmed();
                         QVariantMap blk;
                         blk["id"] = makeId();
                         const int weekday = b.value("dayOfWeek").toInt(-1);
                         QDate date;
                         if (weekday == planDate.dayOfWeek()) date = planDate;
                         else if (weekday == planDate.addDays(1).dayOfWeek()) date = planDate.addDays(1);
                         else continue;
                         blk["dayOfWeek"] = weekday;
                         blk["dateIso"] = date.toString(Qt::ISODate);
                         blk["dayLabel"] = QLocale().toString(date, QLocale::ShortFormat);
                         blk["startTime"] = b.value("startTime").toString("16:00");
                         blk["durationMin"] = std::clamp(b.value("durationMin").toInt(45), 20, 120);
                         blk["courseId"] = matchCourseIdForText(code + " " + b.value("title").toString(), {});
                         blk["courseCode"] = code;
                         blk["title"] = b.value("title").toString();
                         blk["reason"] = b.value("reason").toString();
                         blk["priority"] = b.value("priority").toString("medium");
                         blk["applied"] = false;
                         plan.append(blk);
                     }
                     if (plan.isEmpty()) {
                         applyOfflineScheduleOptimizer();
                     } else {
                         m_bluSchedulePlan = plan;
                         m_bluLastOptimizedIso = now().toString("HH:mm");
                         emit bluChanged();
                         saveToDisk();
                     }
                     setStatus(tr("Blu optimized your study schedule."));
                 });
}

void Backend::askBluWithContext(const QString &question, const QString &courseId,
                               const QString &pdfPath, int pdfPage, const QString &noteId,
                               const QString &editorText) {
    QStringList blocks;
    if (!editorText.isEmpty()) {
        blocks << QStringLiteral("[Current editor]\n%1").arg(editorText.left(3200));
    } else if (!noteId.isEmpty()) {
        for (const auto &n : m_notes) {
            if (n.id == noteId) {
                blocks << QStringLiteral("[Active Note: %1]\n%2").arg(n.title, n.body.left(2400));
                break;
            }
        }
    }
    if (!pdfPath.isEmpty()) {
        const QString pageText = extractPdfPageRange(pdfPath, std::max(0, pdfPage), 2, 3200);
        if (!pageText.isEmpty())
            blocks << QStringLiteral("[PDF %1 (p.%2)]\n%3").arg(QFileInfo(pdfPath).fileName()).arg(std::max(0, pdfPage) + 1).arg(pageText);
    }
    const QString trimmedQ = question.trimmed().isEmpty()
                                 ? tr("Explain the key concepts and likely exam questions from this material.")
                                 : question.trimmed();
    askBluWithSelectedSources(trimmedQ, courseId, blocks.join("\n\n"));
}

void Backend::generateFlashcardsWithBlu(const QString &courseId, const QString &sourceTextOrNoteId,
                                        const QString &pdfPath, int pdfPage) {
    if (m_bluBusy) return;
    if (m_bluAutoGuideToStudy) emit bluStudyRequested(courseId);
    QString sourceTitle = tr("AI Flashcard Deck");
    QString sourceBody = sourceTextOrNoteId.trimmed();
    for (const auto &n : m_notes) {
        if (n.id == sourceTextOrNoteId) {
            sourceTitle = n.title + tr(" · Cards");
            sourceBody = n.body;
            break;
        }
    }
    if (!pdfPath.isEmpty()) {
        const QString pdfEx = extractPdfPageRange(pdfPath, std::max(0, pdfPage), 2, 3500);
        if (!pdfEx.isEmpty()) {
            if (!sourceBody.isEmpty())
                sourceBody += "\n\n";
            sourceBody += pdfEx;
            if (sourceTitle == tr("AI Flashcard Deck"))
                sourceTitle = QFileInfo(pdfPath).baseName() + tr(" · Cards");
        }
    }
    if (sourceBody.trimmed().isEmpty()) {
        setError(tr("Open a note or PDF page first to generate flashcards."));
        return;
    }

    auto appendGeneratedCards = [this, courseId, sourceTitle](const QString &markdown) {
        const auto pairs = extractFlashcardsFromMarkdown(markdown);
        if (pairs.isEmpty()) return 0;
        createBluDraft("flashcards", courseId, sourceTitle, markdown);
        return static_cast<int>(pairs.size());
    };

    if (effectiveAiApiKey().isEmpty() && m_aiEndpoint.isEmpty()) {
        // Offline extraction fallback: convert existing Q:/A: or Term :: Definition or bullet lines
        int count = appendGeneratedCards(sourceBody);
        if (count == 0) {
            QString synthesized;
            const QStringList lines = sourceBody.split('\n', Qt::SkipEmptyParts);
            for (const QString &raw : lines) {
                const QString clean = raw.trimmed().remove(QRegularExpression("^[•\\-*0-9.)\\s]+"));
                const int colon = clean.indexOf(':');
                if (colon > 2 && colon < 60 && clean.size() - colon > 8) {
                    synthesized += QStringLiteral("%1 :: %2\n").arg(clean.left(colon).trimmed(), clean.mid(colon + 1).trimmed());
                }
            }
            count = appendGeneratedCards(synthesized);
        }
        if (count == 0)
            setStatus(tr("Add an AI key in Settings or use 'Q:/A:' or 'Term :: Def' lines for offline cards."));
        return;
    }
    if (m_bluBusy)
        return;

    m_bluBusy = true;
    emit bluChanged();
    const QString sysPrompt = QStringLiteral(
        "Generate 5 to 8 concise active-recall flashcards from the student material. "
        "Output ONLY lines formatted as `Question or Term :: Concise Answer` with no preamble or extra prose.");
    postAiPrompt(sysPrompt, sourceBody.left(4500), false, 0.25, 30000,
                 [this, appendGeneratedCards, sourceTitle, courseId](const QString &textOut, const QString &err) {
                     m_bluBusy = false;
                     emit bluChanged();
                     if (!err.isEmpty()) {
                         setError(tr("Flashcard generation failed: %1").arg(err));
                         return;
                     }
                     const int count = appendGeneratedCards(textOut);
                     if (count == 0) {
                         createBluDraft("flashcards", courseId, sourceTitle, textOut);
                         setStatus(tr("Review the flashcard draft format before applying."));
                     }
                 });
}

QString Backend::saveBluResponseAsNote(const QString &courseId, const QString &title, const QString &markdownBody) {
    const QString cleanBody = markdownBody.trimmed();
    if (cleanBody.isEmpty())
        return {};
    const QString noteTitle = title.trimmed().isEmpty() ? tr("Blu Note · %1").arg(now().toString("MMM d HH:mm")) : title.trimmed();
    return saveNote({}, courseId, noteTitle, cleanBody);
}

bool Backend::applyBluScheduleBlock(int index) {
    if (index < 0 || index >= m_bluSchedulePlan.size()) return false;
    auto block = m_bluSchedulePlan[index].toMap();
    if (block.value("applied").toBool()) return false;
    const QDate date = QDate::fromString(block.value("dateIso").toString(), Qt::ISODate);
    const QTime start = QTime::fromString(block.value("startTime").toString(), "HH:mm");
    const int duration = block.value("durationMin").toInt();
    const QTime end = start.addSecs(duration * 60);
    const auto current = now();
    const QDateTime when(date, start, current.timeZone());
    if (!date.isValid() || !start.isValid() || duration < 20 || duration > 120 || end <= start || when <= current) {
        setError(tr("This study block has no valid future time. Generate a new plan."));
        return false;
    }
    const QString courseId = block.value("courseId").toString();
    if (!courseId.isEmpty() && !findCourse(courseId)) {
        setError(tr("This study block belongs to a course that was removed."));
        return false;
    }
    const QString dateIso = date.toString(Qt::ISODate);
    for (const Slot &existing : m_slots) {
        if (existing.dateIso.isEmpty() ? existing.dayOfWeek != date.dayOfWeek() : existing.dateIso != dateIso)
            continue;
        const auto existingStart = QTime::fromString(existing.startTime, "HH:mm");
        const auto existingEnd = QTime::fromString(existing.endTime, "HH:mm");
        if (existingStart.isValid() && existingEnd.isValid() && start < existingEnd && end > existingStart) {
            setError(tr("This block overlaps an existing class or study session."));
            return false;
        }
    }
    const auto previous = exportSnapshot();
    const auto undoBefore = m_undoStack;
    const auto redoBefore = m_redoStack;
    pushUndoSnapshot();

    Slot slot;
    slot.id = makeId();
    slot.courseId = courseId;
    slot.dayOfWeek = date.dayOfWeek();
    slot.startTime = start.toString("HH:mm");
    slot.endTime = end.toString("HH:mm");
    slot.kind = "Study";
    slot.dateIso = dateIso;
    m_slots.append(slot);

    Alarm alarm;
    alarm.id = makeId();
    alarm.title = block.value("title").toString().trimmed();
    if (alarm.title.isEmpty()) alarm.title = tr("Blu study block");
    alarm.timeHHMM = slot.startTime;
    alarm.repeat = "once";
    alarm.scheduledAtIso = when.toUTC().toString(Qt::ISODate);
    alarm.courseId = courseId;
    m_alarms.append(alarm);
    block["applied"] = true;
    m_bluSchedulePlan[index] = block;

    if (!saveToDisk()) {
        restoreSnapshot(previous);
        m_undoStack = undoBefore;
        m_redoStack = redoBefore;
        rebuildDerivedState();
        emit historyChanged();
        return false;
    }
    rebuildDerivedState();
    emit bluChanged();
    setStatus(tr("Saved the study block and its dated reminder."));
    return true;
}

int Backend::applyAllBluScheduleBlocks() {
    int count = 0;
    for (int i = 0; i < m_bluSchedulePlan.size(); ++i) {
        if (applyBluScheduleBlock(i))
            ++count;
    }
    if (count > 0)
        setStatus(tr("Applied %n Blu study blocks + alarms.", "", count));
    return count;
}

void Backend::clearBluChat() {
    for (int i = m_bluMessages.size() - 1; i >= 0; --i)
        if (m_bluMessages[i].toMap().value("conversationId").toString() == m_bluActiveCourseId)
            m_bluMessages.removeAt(i);
    emit bluChanged();
    saveToDisk();
}

QString Backend::matchCourseIdForText(const QString &text, const QString &fallbackId) const {
    const QString upper = text.toUpper();
    QString strippedText = upper;
    strippedText.remove(QRegularExpression("[\\s\\-_]+"));

    for (const auto &c : m_courses) {
        const QString code = c.code.toUpper();
        if (!code.isEmpty() && upper.contains(code))
            return c.id;
        QString compact = code;
        compact.remove(QRegularExpression("[\\s\\-_]+"));
        if (compact.size() >= 3 && strippedText.contains(compact))
            return c.id;
        if (!c.name.isEmpty() && upper.contains(c.name.toUpper()))
            return c.id;
    }

    // Check course acronyms (e.g. "Data Structures and Algorithms" -> "DSA") on word boundaries
    static const QSet<QString> acronymStop = {"AND", "OF", "IN", "FOR", "TO", "THE", "WITH", "&"};
    for (const auto &c : m_courses) {
        const QStringList parts = c.name.toUpper().split(QRegularExpression("[^A-Z0-9]+"), Qt::SkipEmptyParts);
        QString acronym;
        for (const QString &p : parts) {
            if (!acronymStop.contains(p) && !p.isEmpty())
                acronym += p.at(0);
        }
        if (acronym.size() >= 2) {
            const QRegularExpression acrRe(QStringLiteral("\\b%1\\b").arg(QRegularExpression::escape(acronym)));
            if (acrRe.match(upper).hasMatch())
                return c.id;
        }
    }

    // Score significant word overlap across course names & syllabus units
    const QStringList qTokens = text.toLower().split(QRegularExpression("[^a-z0-9]+"), Qt::SkipEmptyParts);
    QSet<QString> queryWords;
    for (const QString &w : qTokens) {
        if (w.size() >= 4)
            queryWords.insert(w);
    }
    if (!queryWords.isEmpty()) {
        QString bestId;
        int bestScore = 0;
        for (const auto &c : m_courses) {
            int score = 0;
            const QString cNameLow = c.name.toLower();
            for (const QString &qw : queryWords) {
                if (cNameLow.contains(qw))
                    score += 2;
            }
            for (const auto &u : m_syllabusUnits) {
                if (u.courseId != c.id)
                    continue;
                const QString uHay = (u.title + " " + u.topics).toLower();
                for (const QString &qw : queryWords) {
                    if (uHay.contains(qw))
                        score += 1;
                }
            }
            if (score > bestScore) {
                bestScore = score;
                bestId = c.id;
            }
        }
        if (bestScore >= 2)
            return bestId;
    }

    return fallbackId;
}

int Backend::importIcsContent(const QString &icsText, const QString &defaultCourseId) {
    QString normalized = icsText;
    normalized.replace("\r\n", "\n");
    normalized.replace(QRegularExpression("\n[ \t]"), "");
    const QStringList lines = normalized.split('\n');

    struct RawEvent {
        QString uid, summary, dtStart, dtEnd, location, description, url, rrule, categories;
    };
    QVector<RawEvent> events;
    RawEvent current;
    bool inEvent = false;

    for (const QString &line : lines) {
        if (line == "BEGIN:VEVENT") {
            inEvent = true;
            current = RawEvent{};
            continue;
        }
        if (line == "END:VEVENT") {
            if (inEvent && !current.summary.isEmpty())
                events.append(current);
            inEvent = false;
            continue;
        }
        if (!inEvent)
            continue;
        const int colon = line.indexOf(':');
        if (colon <= 0)
            continue;
        const QString key = line.left(colon).section(';', 0, 0).toUpper();
        const QString value = line.mid(colon + 1);
        if (key == "UID") current.uid = value.trimmed();
        else if (key == "SUMMARY") current.summary = unescapeIcsText(value);
        else if (key == "DTSTART") current.dtStart = value.trimmed();
        else if (key == "DTEND") current.dtEnd = value.trimmed();
        else if (key == "LOCATION") current.location = unescapeIcsText(value);
        else if (key == "DESCRIPTION") current.description = unescapeIcsText(value);
        else if (key == "URL") current.url = value.trimmed();
        else if (key == "RRULE") current.rrule = value.trimmed();
        else if (key == "CATEGORIES") current.categories = unescapeIcsText(value);
    }

    if (events.isEmpty())
        return 0;

    QSet<QString> existingUids;
    for (const auto &t : m_tasks)
        if (!t.uid.isEmpty())
            existingUids.insert(t.uid);

    int imported = 0;
    pushUndoSnapshot();
    for (const auto &ev : events) {
        const QDateTime start = parseIcsDateTime(ev.dtStart);
        if (!start.isValid())
            continue;
        const QString matchedCourse = matchCourseIdForText(
            ev.summary + " " + ev.categories, defaultCourseId);

        if (ev.rrule.contains("FREQ=WEEKLY", Qt::CaseInsensitive) && !matchedCourse.isEmpty()) {
            const QDateTime end = parseIcsDateTime(ev.dtEnd);
            const QString startStr = start.time().toString("HH:mm");
            const QString endStr = end.isValid() && end.time() > start.time()
                                       ? end.time().toString("HH:mm")
                                       : start.time().addSecs(3600).toString("HH:mm");
            const int dow = start.date().dayOfWeek();
            const bool duplicate = std::any_of(m_slots.begin(), m_slots.end(), [&](const Slot &s) {
                return s.courseId == matchedCourse && s.dayOfWeek == dow && s.startTime == startStr;
            });
            if (!duplicate) {
                Slot s;
                s.id = makeId();
                s.courseId = matchedCourse;
                s.dayOfWeek = dow;
                s.startTime = startStr;
                s.endTime = endStr;
                s.room = ev.location;
                s.kind = "Lecture";
                m_slots.append(s);
                ++imported;
            }
            continue;
        }

        if (!ev.uid.isEmpty() && existingUids.contains(ev.uid))
            continue;
        Task t;
        t.id = makeId();
        t.courseId = matchedCourse;
        t.title = ev.summary;
        const QString lower = ev.summary.toLower();
        if (lower.contains("exam") || lower.contains("midterm") || lower.contains("final"))
            t.kind = "Exam";
        else if (lower.contains("quiz"))
            t.kind = "Quiz";
        else
            t.kind = "Assignment";
        t.dueIso = start.toString("yyyy-MM-dd'T'HH:mm");
        t.url = ev.url;
        t.notes = ev.description;
        t.uid = ev.uid;
        m_tasks.append(t);
        if (!ev.uid.isEmpty())
            existingUids.insert(ev.uid);
        ++imported;
    }

    if (imported > 0) {
        if (!commitMutation()) return 0;
        setStatus(tr("Imported %n calendar items.", "", imported));
    } else {
        m_undoStack.removeLast();
        emit historyChanged();
        setStatus(tr("Calendar is already up to date."));
    }
    return imported;
}

bool Backend::importIcsFromFile(const QString &path, const QString &defaultCourseId) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        setError(tr("Could not open calendar file: %1").arg(file.errorString()));
        return false;
    }
    const int count = importIcsContent(QString::fromUtf8(file.readAll()), defaultCourseId);
    if (count == 0 && m_errorMessage.isEmpty())
        setStatus(tr("No new events found in %1.").arg(QFileInfo(path).fileName()));
    return true;
}

void Backend::pickAndImportIcs() {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFile(tr("Import Moodle / College Calendar (.ics)"),
                       tr("iCalendar (*.ics)"), "*.ics",
                       [this](const QString &path, const QString &err) {
                           if (!err.isEmpty()) {
                               setError(err);
                               return;
                           }
                           if (!path.isEmpty())
                               importIcsFromFile(path);
                       });
}

void Backend::syncMoodleFeed() {
    if (m_busy) return;
    beginConnectionSync("feed");
    if (m_moodleFeedUrl.isEmpty()) {
        setError(tr("Set a Moodle iCal export URL in Portals first."));
        return;
    }
    const QUrl url(m_moodleFeedUrl);
    if (url.scheme() != "https" || url.host().isEmpty()) {
        setError(tr("Moodle feed URL must start with https://."));
        return;
    }
    if (m_busy)
        return;

    m_busy = true;
    emit busyChanged();
    QNetworkRequest req(url);
    req.setTransferTimeout(15000);
    QNetworkReply *reply = m_network.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        m_busy = false;
        emit busyChanged();
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            setError(tr("Calendar feed could not be downloaded. Check that the private export link still works in Moodle."));
            return;
        }
        importIcsContent(QString::fromUtf8(reply->readAll()));
    });
}

void Backend::testMoodleToken() {
    if (m_moodleSiteUrl.isEmpty() || m_moodleToken.isEmpty()) {
        m_moodleAuthStatus = tr("Add a Moodle site URL and webservice token first.");
        emit settingsChanged();
        return;
    }
    const QUrl site(m_moodleSiteUrl);
    if (!site.isValid() || site.scheme() != QStringLiteral("https") || site.host().isEmpty()) {
        m_moodleAuthStatus = tr("Use a valid HTTPS Moodle site URL before testing this token.");
        emit settingsChanged();
        return;
    }
    QUrl endpoint(m_moodleSiteUrl + QStringLiteral("/webservice/rest/server.php"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("wstoken"), m_moodleToken);
    query.addQueryItem(QStringLiteral("wsfunction"), QStringLiteral("core_webservice_get_site_info"));
    query.addQueryItem(QStringLiteral("moodlewsrestformat"), QStringLiteral("json"));

    m_moodleAuthStatus = tr("Checking token…");
    emit settingsChanged();
    QNetworkRequest request(endpoint);
    request.setTransferTimeout(15000);
    request.setHeader(QNetworkRequest::ContentTypeHeader, "application/x-www-form-urlencoded");
    QNetworkReply *reply = m_network.post(request, query.toString(QUrl::FullyEncoded).toUtf8());
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        const QByteArray body = reply->readAll();
        const QNetworkReply::NetworkError networkError = reply->error();
        const QString networkMessage = reply->errorString();
        reply->deleteLater();
        if (networkError != QNetworkReply::NoError) {
            m_moodleAuthStatus = tr("Moodle check failed: %1").arg(networkMessage);
            emit settingsChanged();
            return;
        }
        QJsonParseError parseError;
        const QJsonDocument doc = QJsonDocument::fromJson(body, &parseError);
        const QJsonObject result = doc.object();
        if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
            m_moodleAuthStatus = tr("Moodle returned an unreadable response.");
        } else if (result.contains(QStringLiteral("exception"))) {
            m_moodleAuthStatus = tr("Moodle rejected the token: %1").arg(result.value(QStringLiteral("message")).toString());
        } else {
            m_moodleAuthStatus = tr("Connected to %1").arg(result.value(QStringLiteral("sitename")).toString(m_moodleSiteUrl));
        }
        emit settingsChanged();
    });
}

void Backend::startGoogleOAuth() {
    if (m_googleClientId.isEmpty() || m_googleClientSecret.isEmpty()) {
        m_googleAuthStatus = tr("Add the Google Desktop OAuth client ID and secret first.");
        emit settingsChanged();
        return;
    }
    if (!m_googleOAuthServer.listen(QHostAddress::LocalHost, 0)) {
        m_googleAuthStatus = tr("Could not open the local OAuth callback: %1").arg(m_googleOAuthServer.errorString());
        emit settingsChanged();
        return;
    }

    const QString redirectUri = QStringLiteral("http://127.0.0.1:%1").arg(m_googleOAuthServer.serverPort());
    m_googleOAuthState = randomUrlSafe(24);
    m_googleOAuthVerifier = randomUrlSafe(48);
    const QString challenge = QString::fromLatin1(
        QCryptographicHash::hash(m_googleOAuthVerifier.toUtf8(), QCryptographicHash::Sha256)
            .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));

    disconnect(&m_googleOAuthServer, nullptr, this, nullptr);
    connect(&m_googleOAuthServer, &QTcpServer::newConnection, this, [this, redirectUri] {
        while (m_googleOAuthServer.hasPendingConnections()) {
            QTcpSocket *socket = m_googleOAuthServer.nextPendingConnection();
            connect(socket, &QTcpSocket::readyRead, this, [this, socket, redirectUri] {
                QByteArray request = socket->property("requestBuffer").toByteArray();
                request += socket->readAll();
                socket->setProperty("requestBuffer", request);
                const qsizetype end = request.indexOf("\r\n");
                if (end < 0) return;
                const QList<QByteArray> line = request.left(end).split(' ');
                const QUrl target = line.size() > 1 ? QUrl::fromEncoded(line.at(1)) : QUrl();
                const QUrlQuery query(target);
                const QString code = query.queryItemValue(QStringLiteral("code"));
                const QString returnedState = query.queryItemValue(QStringLiteral("state"));
                const QString oauthError = query.queryItemValue(QStringLiteral("error"));
                const bool valid = target.path() == QStringLiteral("/")
                    && !code.isEmpty() && returnedState == m_googleOAuthState;
                const QByteArray body = valid
                    ? QByteArrayLiteral("<html><body><h2>Google connected</h2><p>Return to Sapphire.</p></body></html>")
                    : QByteArrayLiteral("<html><body><h2>Sign-in did not complete</h2><p>Return to Sapphire for details.</p></body></html>");
                socket->write(QByteArrayLiteral("HTTP/1.1 ") + (valid ? QByteArrayLiteral("200 OK") : QByteArrayLiteral("400 Bad Request"))
                              + QByteArrayLiteral("\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\nContent-Length: ")
                              + QByteArray::number(body.size()) + QByteArrayLiteral("\r\n\r\n") + body);
                socket->disconnectFromHost();
                m_googleOAuthServer.close();
                m_googleOAuthTimeout.stop();
                if (!valid) {
                    m_googleOAuthState.clear();
                    m_googleOAuthVerifier.clear();
                    m_googleAuthStatus = oauthError.isEmpty() ? tr("Google sign-in returned an invalid callback.")
                                                              : tr("Google sign-in failed: %1").arg(oauthError);
                    emit settingsChanged();
                    return;
                }

                QUrl tokenUrl(QStringLiteral("https://oauth2.googleapis.com/token"));
                QNetworkRequest tokenRequest(tokenUrl);
                tokenRequest.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
                tokenRequest.setTransferTimeout(15000);
                QUrlQuery form;
                form.addQueryItem(QStringLiteral("code"), code);
                form.addQueryItem(QStringLiteral("client_id"), m_googleClientId);
                form.addQueryItem(QStringLiteral("client_secret"), m_googleClientSecret);
                form.addQueryItem(QStringLiteral("redirect_uri"), redirectUri);
                form.addQueryItem(QStringLiteral("grant_type"), QStringLiteral("authorization_code"));
                form.addQueryItem(QStringLiteral("code_verifier"), m_googleOAuthVerifier);
                m_googleOAuthState.clear();
                m_googleOAuthVerifier.clear();
                m_googleAuthStatus = tr("Finishing Google sign-in…");
                emit settingsChanged();
                QNetworkReply *reply = m_network.post(tokenRequest, form.toString(QUrl::FullyEncoded).toUtf8());
                connect(reply, &QNetworkReply::finished, this, [this, reply] {
                    const QByteArray payload = reply->readAll();
                    const QNetworkReply::NetworkError networkError = reply->error();
                    const QString networkMessage = reply->errorString();
                    reply->deleteLater();
                    QJsonParseError parseError;
                    const QJsonDocument doc = QJsonDocument::fromJson(payload, &parseError);
                    const QJsonObject token = doc.object();
                    if (networkError != QNetworkReply::NoError || parseError.error != QJsonParseError::NoError
                        || token.contains(QStringLiteral("error"))) {
                        m_googleAuthStatus = tr("Google token exchange failed: %1")
                            .arg(token.value(QStringLiteral("error_description")).toString(networkMessage));
                        emit settingsChanged();
                        return;
                    }
                    const QString refresh = token.value(QStringLiteral("refresh_token")).toString();
                    if (refresh.isEmpty()) {
                        m_googleAuthStatus = tr("Google returned no refresh token. Disconnect the app in Google Account settings, then connect again.");
                        emit settingsChanged();
                        return;
                    }
                    QString error;
                    if (!m_credentials->write(QStringLiteral("google_refresh_token"), refresh, &error)) {
                        m_googleAuthStatus = tr("Sign-in succeeded, but the refresh token could not be saved: %1").arg(error);
                        emit settingsChanged();
                        return;
                    }
                    m_googleRefreshToken = refresh;
                    m_googleAccessToken.clear();
                    m_googleAccessTokenExpiry = {};
                    m_pendingLegacySecrets.remove(QStringLiteral("googleClientSecret"));
                    saveToDisk();
                    m_googleAuthStatus = tr("Connected");
                    emit settingsChanged();
                });
            });
        }
    });

    QUrl authorizeUrl(QStringLiteral("https://accounts.google.com/o/oauth2/v2/auth"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("client_id"), m_googleClientId);
    query.addQueryItem(QStringLiteral("redirect_uri"), redirectUri);
    query.addQueryItem(QStringLiteral("response_type"), QStringLiteral("code"));
    query.addQueryItem(QStringLiteral("access_type"), QStringLiteral("offline"));
    query.addQueryItem(QStringLiteral("prompt"), QStringLiteral("consent"));
    query.addQueryItem(QStringLiteral("state"), m_googleOAuthState);
    query.addQueryItem(QStringLiteral("code_challenge"), challenge);
    query.addQueryItem(QStringLiteral("code_challenge_method"), QStringLiteral("S256"));
    query.addQueryItem(QStringLiteral("scope"), QStringLiteral(
        "openid email https://www.googleapis.com/auth/classroom.courses.readonly "
        "https://www.googleapis.com/auth/classroom.coursework.me.readonly "
        "https://www.googleapis.com/auth/calendar.readonly "
        "https://www.googleapis.com/auth/drive.readonly "
        "https://www.googleapis.com/auth/gmail.readonly"));
    authorizeUrl.setQuery(query);
    m_googleOAuthTimeout.start(180000);
    m_googleAuthStatus = tr("Waiting for Google sign-in in your browser…");
    emit settingsChanged();
    if (!QDesktopServices::openUrl(authorizeUrl)) {
        m_googleOAuthTimeout.stop();
        m_googleOAuthServer.close();
        m_googleOAuthState.clear();
        m_googleOAuthVerifier.clear();
        m_googleAuthStatus = tr("Could not open the system browser.");
        emit settingsChanged();
    }
}

void Backend::disconnectGoogle() {
    if (!m_googleRefreshToken.isEmpty() && !m_credentials->remove(QStringLiteral("google_refresh_token"))) {
        m_googleAuthStatus = tr("Could not remove the Google refresh token from the OS keyring.");
        emit settingsChanged();
        return;
    }
    m_googleRefreshToken.clear();
    m_googleAccessToken.clear();
    m_googleAccessTokenExpiry = {};
    m_googleAuthStatus = tr("Not connected");
    emit settingsChanged();
}

void Backend::googleApiGet(const QUrl &url, std::function<void(QJsonObject, QString)> callback) {
    if (!googleConnected()) {
        callback({}, tr("Connect Google in Settings first."));
        return;
    }
    auto fetch = [this, url, callback](const QString &accessToken) {
        QNetworkRequest request(url);
        request.setRawHeader("Authorization", QByteArrayLiteral("Bearer ") + accessToken.toUtf8());
        request.setTransferTimeout(20000);
        QNetworkReply *reply = m_network.get(request);
        connect(reply, &QNetworkReply::finished, this, [reply, callback] {
            const QByteArray body = reply->readAll();
            const auto error = reply->error();
            const QString message = reply->errorString();
            reply->deleteLater();
            QJsonParseError parseError;
            const QJsonDocument doc = QJsonDocument::fromJson(body, &parseError);
            if (doc.isObject() && doc.object().contains(QStringLiteral("error"))) {
                const QJsonObject apiError = doc.object().value(QStringLiteral("error")).toObject();
                callback({}, apiError.value(QStringLiteral("message")).toString(message.isEmpty() ? QStringLiteral("Google API request failed.") : message));
            }
            else if (error != QNetworkReply::NoError) callback({}, message);
            else if (parseError.error != QJsonParseError::NoError || !doc.isObject()) callback({}, QStringLiteral("Google returned invalid JSON."));
            else callback(doc.object(), {});
        });
    };
    if (!m_googleAccessToken.isEmpty() && now() < m_googleAccessTokenExpiry.addSecs(-30)) {
        fetch(m_googleAccessToken);
        return;
    }
    QNetworkRequest tokenRequest(QUrl(QStringLiteral("https://oauth2.googleapis.com/token")));
    tokenRequest.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
    tokenRequest.setTransferTimeout(20000);
    QUrlQuery form;
    form.addQueryItem(QStringLiteral("client_id"), m_googleClientId);
    form.addQueryItem(QStringLiteral("client_secret"), m_googleClientSecret);
    form.addQueryItem(QStringLiteral("refresh_token"), m_googleRefreshToken);
    form.addQueryItem(QStringLiteral("grant_type"), QStringLiteral("refresh_token"));
    QNetworkReply *tokenReply = m_network.post(tokenRequest, form.toString(QUrl::FullyEncoded).toUtf8());
    connect(tokenReply, &QNetworkReply::finished, this, [this, tokenReply, fetch, callback] {
        const QByteArray payload = tokenReply->readAll();
        const auto networkError = tokenReply->error();
        const QString networkMessage = tokenReply->errorString();
        tokenReply->deleteLater();
        const QJsonDocument tokenDoc = QJsonDocument::fromJson(payload);
        const QJsonObject token = tokenDoc.object();
        const QString accessToken = token.value(QStringLiteral("access_token")).toString();
        if (networkError != QNetworkReply::NoError || accessToken.isEmpty()) {
            callback({}, tr("Google token refresh failed: %1").arg(token.value(QStringLiteral("error_description")).toString(networkMessage)));
            return;
        }
        m_googleAccessToken = accessToken;
        m_googleAccessTokenExpiry = now().addSecs(token.value(QStringLiteral("expires_in")).toInt(3600));
        fetch(accessToken);
    });
}

void Backend::googleApiGetAll(const QUrl &url, const QString &arrayKey,
                              std::function<void(QJsonObject, QString)> callback, int maxItems) {
    auto rows = std::make_shared<QJsonArray>();
    auto pageCount = std::make_shared<int>(0);
    auto requestPage = std::make_shared<std::function<void(QUrl)>>();
    *requestPage = [this, arrayKey, callback, rows, pageCount, requestPage, maxItems](QUrl pageUrl) {
        if (++*pageCount > 1000) { *requestPage = {}; callback({}, tr("Google returned too many result pages.")); return; }
        googleApiGet(pageUrl, [arrayKey, callback, rows, pageCount, requestPage, pageUrl, maxItems](QJsonObject page, QString error) {
            if (!error.isEmpty()) { *requestPage = {}; callback({}, error); return; }
            for (const QJsonValue &value : page.value(arrayKey).toArray()) {
                if (maxItems <= 0 || rows->size() < maxItems) rows->append(value);
            }
            const QString nextToken = page.value(QStringLiteral("nextPageToken")).toString();
            if (nextToken.isEmpty() || (maxItems > 0 && rows->size() >= maxItems)) {
                *requestPage = {};
                callback(QJsonObject{{arrayKey, *rows}}, {});
                return;
            }
            QUrl nextUrl = pageUrl;
            QUrlQuery query(nextUrl);
            query.removeAllQueryItems(QStringLiteral("pageToken"));
            query.addQueryItem(QStringLiteral("pageToken"), nextToken);
            nextUrl.setQuery(query);
            (*requestPage)(nextUrl);
        });
    };
    (*requestPage)(url);
}

void Backend::syncMoodleOfficial() {
    if (m_busy) return;
    beginConnectionSync("moodle");
    if (m_moodleToken.isEmpty()) {
        m_moodleAuthStatus = tr("Add and test a Moodle webservice token in Settings.");
        emit settingsChanged();
        setError(m_moodleAuthStatus);
        return;
    }
    if (m_busy) return;
    const QUrl site(m_moodleSiteUrl);
    if (!site.isValid() || site.scheme() != QStringLiteral("https") || site.host().isEmpty()) {
        setError(tr("Use a valid HTTPS Moodle site URL in Settings.")); return;
    }
    m_busy = true; emit busyChanged();
    auto finish = [this](const QString &error, int count) {
        m_syncItemCount = count;
        m_busy = false; emit busyChanged();
        if (!error.isEmpty()) { m_moodleAuthStatus = tr("Moodle sync partially failed: %1").arg(error); emit settingsChanged(); setError(m_moodleAuthStatus); }
        else {
            m_moodleAuthStatus = tr("Synced"); emit settingsChanged();
            QString message = tr("Moodle sync complete: %n academic items updated.", "", count);
            setStatus(message);
        }
    };
    QUrl endpoint = site; QString basePath = site.path(); while (basePath.endsWith('/')) basePath.chop(1); endpoint.setPath(basePath + QStringLiteral("/webservice/rest/server.php"));
    auto moodlePost = [this, endpoint](const QString &function, const QUrlQuery &args,
                                       std::function<void(QJsonDocument, QString)> done) {
        QUrlQuery form = args;
        form.addQueryItem(QStringLiteral("wstoken"), m_moodleToken);
        form.addQueryItem(QStringLiteral("wsfunction"), function);
        form.addQueryItem(QStringLiteral("moodlewsrestformat"), QStringLiteral("json"));
        QNetworkRequest req(endpoint); req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded")); req.setTransferTimeout(20000);
        QNetworkReply *reply = m_network.post(req, form.toString(QUrl::FullyEncoded).toUtf8());
        connect(reply, &QNetworkReply::finished, this, [reply, done] {
            QByteArray bytes = reply->readAll(); auto netErr = reply->error(); QString netMsg = reply->errorString(); reply->deleteLater();
            QJsonParseError pe; QJsonDocument doc = QJsonDocument::fromJson(bytes, &pe);
            if (doc.isObject() && doc.object().contains(QStringLiteral("exception"))) done({}, doc.object().value(QStringLiteral("message")).toString(QStringLiteral("Moodle rejected this service function.")));
            else if (netErr != QNetworkReply::NoError) done({}, netMsg);
            else if (pe.error != QJsonParseError::NoError) done({}, QStringLiteral("Moodle returned invalid JSON."));
            else done(doc, {});
        });
    };
    moodlePost(QStringLiteral("core_webservice_get_site_info"), {}, [this, moodlePost, finish](QJsonDocument siteInfo, QString siteError) {
      if (!siteError.isEmpty() || !siteInfo.isObject()) {
          finish(siteError.isEmpty() ? tr("Moodle site identity response was invalid.") : siteError, 0);
          return;
      }
      const qint64 authenticatedUserId = siteInfo.object().value(QStringLiteral("userid")).toVariant().toLongLong();
      if (authenticatedUserId <= 0) { finish(tr("Moodle did not return the authenticated user ID needed for attendance sync."), 0); return; }
      const QString userId = QString::number(authenticatedUserId);
      QUrlQuery courseArgs; courseArgs.addQueryItem("userid", userId);
      moodlePost(QStringLiteral("core_enrol_get_users_courses"), courseArgs, [this, moodlePost, finish, userId](QJsonDocument doc, QString error) {
        if (!error.isEmpty() || !doc.isArray()) { finish(error.isEmpty() ? tr("Moodle course response was invalid.") : error, 0); return; }
        const QJsonArray rows = doc.array();
        pushUndoSnapshot();
        QHash<QString, QString> courseIds;
        for (const auto &value : rows) {
            const QJsonObject row = value.toObject(); const QString remote = QString::number(row.value(QStringLiteral("id")).toVariant().toLongLong());
            const QString name = row.value(QStringLiteral("fullname")).toString().trimmed(); if (remote.isEmpty() || name.isEmpty()) continue;
            const QString key = QStringLiteral("moodle:") + remote;
            const QString code = row.value(QStringLiteral("shortname")).toString(name);
            auto it = std::find_if(m_courses.begin(), m_courses.end(), [&key, &code, &name](const Course &c) {
                return c.id == key || c.code.compare(code, Qt::CaseInsensitive) == 0 || c.name.compare(name, Qt::CaseInsensitive) == 0;
            });
            QString localId = key;
            if (it == m_courses.end()) { Course c; c.id = key; c.code = code; c.name = name; c.color = pickCoursePaletteColor(m_courses.size()); c.selected = true; c.moodleCourseUrl = m_moodleSiteUrl + QStringLiteral("/course/view.php?id=") + remote; m_courses.append(c); }
            else { it->name = name; if (it->code.isEmpty()) it->code = code; if (it->moodleCourseUrl.isEmpty()) it->moodleCourseUrl = m_moodleSiteUrl + QStringLiteral("/course/view.php?id=") + remote; localId = it->id; }
            courseIds.insert(remote, localId);
        }
        if (courseIds.isEmpty()) { const bool saved = commitMutation(); finish(saved ? QString() : m_persistenceError, 0); return; }
        auto remaining = std::make_shared<int>(courseIds.size() * 2);
        auto imported = std::make_shared<int>(0);
        auto failed = std::make_shared<QString>();
        auto completeOne = [this, remaining, imported, failed, finish](const QString &error) {
            if (!error.isEmpty() && failed->isEmpty()) *failed = error;
            if (--*remaining == 0) {
                const bool saved = commitMutation();
                finish(saved ? *failed : m_persistenceError, saved ? *imported : 0);
            }
        };
        const qint64 nowSecs = QDateTime::currentDateTimeUtc().toSecsSinceEpoch();
        for (auto it = courseIds.cbegin(); it != courseIds.cend(); ++it) {
            const QString remoteCourse = it.key();
            const QString localCourse = it.value();
            QUrlQuery assignmentArgs;
            assignmentArgs.addQueryItem(QStringLiteral("courseids[0]"), remoteCourse);
            moodlePost(QStringLiteral("mod_assign_get_assignments"), assignmentArgs,
                [this, remoteCourse, localCourse, imported, completeOne](QJsonDocument assignments, QString error) {
                    const QJsonArray groups = assignments.object().value(QStringLiteral("courses")).toArray();
                    for (const auto &group : groups) for (const auto &entry : group.toObject().value(QStringLiteral("assignments")).toArray()) {
                        const QJsonObject a = entry.toObject();
                        const QString remoteId = QString::number(a.value(QStringLiteral("id")).toVariant().toLongLong());
                        const QString title = a.value(QStringLiteral("name")).toString().trimmed();
                        if (remoteId.isEmpty() || title.isEmpty()) continue;
                        const QString uid = QStringLiteral("moodle:assign:") + remoteId;
                        auto task = std::find_if(m_tasks.begin(), m_tasks.end(), [&uid](const Task &t) { return t.uid == uid; });
                        const qint64 due = a.value(QStringLiteral("duedate")).toVariant().toLongLong();
                        const QString dueIso = due > 0 ? QDateTime::fromSecsSinceEpoch(due).toString(Qt::ISODate) : QString();
                        const qint64 moduleId = a.value(QStringLiteral("cmid")).toVariant().toLongLong();
                        const QString link = moduleId > 0
                            ? m_moodleSiteUrl + QStringLiteral("/mod/assign/view.php?id=") + QString::number(moduleId)
                            : m_moodleSiteUrl + QStringLiteral("/course/view.php?id=") + remoteCourse;
                        if (task == m_tasks.end()) { Task t; t.id = uid; t.uid = uid; t.courseId = localCourse; t.title = title; t.kind = QStringLiteral("Assignment"); t.dueIso = dueIso; t.url = link; m_tasks.append(t); }
                        else { task->courseId = localCourse; task->title = title; task->dueIso = dueIso; task->url = link; }
                        ++*imported;
                    }
                    completeOne(error);
                });

            QUrlQuery calendarArgs;
            calendarArgs.addQueryItem(QStringLiteral("events[courseids][0]"), remoteCourse);
            calendarArgs.addQueryItem(QStringLiteral("options[timestart]"), QString::number(nowSecs - 30 * 86400));
            calendarArgs.addQueryItem(QStringLiteral("options[timeend]"), QString::number(nowSecs + 365 * 86400));
            calendarArgs.addQueryItem(QStringLiteral("options[ignorehidden]"), QStringLiteral("1"));
            calendarArgs.addQueryItem(QStringLiteral("options[limitnum]"), QStringLiteral("500"));
            moodlePost(QStringLiteral("core_calendar_get_calendar_events"), calendarArgs,
                [this, localCourse, imported, completeOne](QJsonDocument calendar, QString error) {
                    for (const auto &entry : calendar.object().value(QStringLiteral("events")).toArray()) {
                        const QJsonObject event = entry.toObject();
                        const QString remoteId = event.value(QStringLiteral("id")).toVariant().toString();
                        const QString title = event.value(QStringLiteral("name")).toString().trimmed();
                        if (remoteId.isEmpty() || title.isEmpty()) continue;
                        const QString uid = QStringLiteral("moodle:event:") + remoteId;
                        auto task = std::find_if(m_tasks.begin(), m_tasks.end(), [&uid](const Task &t) { return t.uid == uid; });
                        const qint64 start = event.value(QStringLiteral("timestart")).toVariant().toLongLong();
                        const QString dueIso = start > 0 ? QDateTime::fromSecsSinceEpoch(start).toString(Qt::ISODate) : QString();
                        const QString link = event.value(QStringLiteral("url")).toString();
                        if (task == m_tasks.end()) { Task t; t.id = uid; t.uid = uid; t.courseId = localCourse; t.title = title; t.kind = QStringLiteral("Class event"); t.dueIso = dueIso; t.url = link; m_tasks.append(t); }
                        else { task->courseId = localCourse; task->title = title; task->dueIso = dueIso; task->url = link; }
                        ++*imported;
                    }
                    completeOne(error);
                });

        }
      });
    });
}

void Backend::syncGoogleClassroom() {
    if (m_busy) return;
    beginConnectionSync("classroom");
    if (!googleConnected()) { m_googleAuthStatus = tr("Connect Google in Settings first."); emit settingsChanged(); setError(m_googleAuthStatus); return; }
    if (m_busy) return;
    m_busy = true; emit busyChanged();
    googleApiGetAll(QUrl(QStringLiteral("https://classroom.googleapis.com/v1/courses?courseStates=ACTIVE&pageSize=100")), QStringLiteral("courses"), [this](QJsonObject result, QString error) {
        if (!error.isEmpty()) { m_busy = false; emit busyChanged(); setError(tr("Classroom sync failed: %1").arg(error)); return; }
        const QJsonArray rows = result.value(QStringLiteral("courses")).toArray();
        pushUndoSnapshot();
        QHash<QString, QString> courseIds;
        for (const auto &v : rows) {
            const auto row = v.toObject(); const QString remote = row.value(QStringLiteral("id")).toString();
            const QString title = row.value(QStringLiteral("name")).toString().trimmed(); if (remote.isEmpty() || title.isEmpty()) continue;
            const QString key = QStringLiteral("classroom:") + remote;
            const QString section = row.value(QStringLiteral("section")).toString().trimmed();
            auto it = std::find_if(m_courses.begin(), m_courses.end(), [&key, &title](const Course &c) {
                return c.id == key || c.name.compare(title, Qt::CaseInsensitive) == 0;
            });
            QString localId = key;
            if (it == m_courses.end()) { Course c; c.id = key; c.code = section.isEmpty() ? title : section; c.name = title; c.color = pickCoursePaletteColor(m_courses.size()); c.selected = true; m_courses.append(c); }
            else { it->name = title; if (it->code.isEmpty()) it->code = section; localId = it->id; }
            courseIds.insert(remote, localId);
        }
        if (courseIds.isEmpty()) { commitMutation(); m_busy = false; emit busyChanged(); setStatus(tr("Classroom sync complete: no active courses.")); return; }
        auto remaining = std::make_shared<int>(courseIds.size()); auto imported = std::make_shared<int>(0); auto failed = std::make_shared<QString>();
        for (auto it = courseIds.cbegin(); it != courseIds.cend(); ++it) {
            const QString remoteCourse = it.key(); const QString localCourse = it.value();
            googleApiGetAll(QUrl(QStringLiteral("https://classroom.googleapis.com/v1/courses/") + remoteCourse + QStringLiteral("/courseWork?pageSize=100")), QStringLiteral("courseWork"),
                [this, remoteCourse, localCourse, remaining, imported, failed](QJsonObject work, QString requestError) {
                    if (!requestError.isEmpty() && failed->isEmpty()) *failed = requestError;
                    for (const auto &entry : work.value(QStringLiteral("courseWork")).toArray()) {
                        const QJsonObject item = entry.toObject(); const QString remoteId = item.value(QStringLiteral("id")).toString();
                        const QString title = item.value(QStringLiteral("title")).toString().trimmed(); if (remoteId.isEmpty() || title.isEmpty()) continue;
                        const QString uid = QStringLiteral("classroom:work:") + remoteCourse + QLatin1Char(':') + remoteId;
                        auto task = std::find_if(m_tasks.begin(), m_tasks.end(), [&uid](const Task &t) { return t.uid == uid; });
                        const QJsonObject due = item.value(QStringLiteral("dueDate")).toObject(); const QJsonObject dueTime = item.value(QStringLiteral("dueTime")).toObject();
                        QString dueIso;
                        if (!due.isEmpty()) { QDate date(due.value(QStringLiteral("year")).toInt(), due.value(QStringLiteral("month")).toInt(), due.value(QStringLiteral("day")).toInt());
                            if (date.isValid()) { QTime time(dueTime.value(QStringLiteral("hours")).toInt(), dueTime.value(QStringLiteral("minutes")).toInt()); dueIso = QDateTime(date, time.isValid() ? time : QTime(23, 59)).toString(Qt::ISODate); } }
                        const QString link = item.value(QStringLiteral("alternateLink")).toString();
                        if (task == m_tasks.end()) { Task t; t.id = uid; t.uid = uid; t.courseId = localCourse; t.title = title; t.kind = QStringLiteral("Coursework"); t.dueIso = dueIso; t.url = link; m_tasks.append(t); }
                        else { task->courseId = localCourse; task->title = title; task->dueIso = dueIso; task->url = link; }
                        ++*imported;
                    }
                    if (--*remaining == 0) { commitMutation(); m_busy = false; emit busyChanged();
                        if (!failed->isEmpty()) setError(tr("Classroom coursework sync was partial: %1").arg(*failed));
                        else { m_syncItemCount = *imported; setStatus(tr("Classroom sync complete: %n coursework items updated.", "", *imported)); } }
                });
        }
    });
}

void Backend::syncGoogleCalendar() {
    if (m_busy) return;
    beginConnectionSync("calendar");
    if (!googleConnected()) { m_googleAuthStatus = tr("Connect Google in Settings first."); emit settingsChanged(); setError(m_googleAuthStatus); return; }
    if (m_busy) return;
    m_busy = true; emit busyChanged();
    QUrl url(QStringLiteral("https://www.googleapis.com/calendar/v3/calendars/primary/events")); QUrlQuery query; query.addQueryItem(QStringLiteral("maxResults"), QStringLiteral("250")); query.addQueryItem(QStringLiteral("orderBy"), QStringLiteral("startTime")); query.addQueryItem(QStringLiteral("singleEvents"), QStringLiteral("true")); query.addQueryItem(QStringLiteral("timeMin"), QDateTime::currentDateTimeUtc().toString(Qt::ISODate)); url.setQuery(query);
    googleApiGetAll(url, QStringLiteral("items"), [this](QJsonObject result, QString error) { if (!error.isEmpty()) { m_busy = false; emit busyChanged(); setError(tr("Calendar sync failed: %1").arg(error)); return; }
        pushUndoSnapshot(); int count = 0; for (const auto &v : result.value(QStringLiteral("items")).toArray()) { const auto e = v.toObject(); const QString remote = e.value(QStringLiteral("id")).toString(); const QString title = e.value(QStringLiteral("summary")).toString().trimmed(); const auto start = e.value(QStringLiteral("start")).toObject(); QString due = start.value(QStringLiteral("dateTime")).toString(); if (due.isEmpty()) due = start.value(QStringLiteral("date")).toString(); const QString uid = QStringLiteral("gcal:") + remote; if (remote.isEmpty() || title.isEmpty()) continue; auto it = std::find_if(m_tasks.begin(), m_tasks.end(), [&uid](const Task &t) { return t.uid == uid; }); if (it == m_tasks.end()) { Task t; t.id = uid; t.uid = uid; t.title = title; t.kind = QStringLiteral("Calendar"); t.dueIso = due; t.url = e.value(QStringLiteral("htmlLink")).toString(); m_tasks.append(t); } else { it->title = title; it->dueIso = due; } ++count; }
        commitMutation(); m_busy = false; emit busyChanged(); m_syncItemCount = count; setStatus(tr("Calendar sync complete: %n events updated.", "", count)); });
}

void Backend::syncGoogleDrive() {
    if (m_busy) return;
    beginConnectionSync("drive");
    if (!googleConnected()) { m_googleAuthStatus = tr("Connect Google in Settings first."); emit settingsChanged(); setError(m_googleAuthStatus); return; }
    if (m_busy) return;
    m_busy = true; emit busyChanged(); QUrl url(QStringLiteral("https://www.googleapis.com/drive/v3/files")); QUrlQuery query; query.addQueryItem(QStringLiteral("pageSize"), QStringLiteral("100")); query.addQueryItem(QStringLiteral("fields"), QStringLiteral("files(id,name,mimeType,webViewLink,modifiedTime),nextPageToken")); query.addQueryItem(QStringLiteral("q"), QStringLiteral("trashed = false")); url.setQuery(query);
    googleApiGetAll(url, QStringLiteral("files"), [this](QJsonObject result, QString error) { if (!error.isEmpty()) { m_busy = false; emit busyChanged(); setError(tr("Drive sync failed: %1").arg(error)); return; } pushUndoSnapshot(); int count = 0; for (const auto &v : result.value(QStringLiteral("files")).toArray()) { const auto f = v.toObject(); const QString remote = f.value(QStringLiteral("id")).toString(); const QString link = f.value(QStringLiteral("webViewLink")).toString(); if (remote.isEmpty() || link.isEmpty()) continue; const QString key = QStringLiteral("drive:") + remote; auto it = std::find_if(m_documents.begin(), m_documents.end(), [&key](const Document &d) { return d.id == key; }); if (it == m_documents.end()) { Document d; d.id = key; d.title = f.value(QStringLiteral("name")).toString(); d.pathOrUrl = link; d.kind = QStringLiteral("Drive file"); d.folder = QStringLiteral("Google Drive"); d.addedIso = f.value(QStringLiteral("modifiedTime")).toString(); m_documents.append(d); } else { it->title = f.value(QStringLiteral("name")).toString(it->title); it->pathOrUrl = link; } ++count; } commitMutation(); m_busy = false; emit busyChanged(); m_syncItemCount = count; setStatus(tr("Drive sync complete: %n files updated.", "", count)); });
}

void Backend::syncGmail() {
    if (m_busy) return;
    beginConnectionSync("gmail");
    if (!googleConnected()) { m_googleAuthStatus = tr("Connect Google in Settings first."); emit settingsChanged(); setError(m_googleAuthStatus); return; }
    if (m_busy) return;
    m_busy = true; emit busyChanged(); QUrl url(QStringLiteral("https://gmail.googleapis.com/gmail/v1/users/me/messages")); QUrlQuery query; query.addQueryItem(QStringLiteral("maxResults"), QStringLiteral("100")); query.addQueryItem(QStringLiteral("q"), QStringLiteral("newer_than:90d")); url.setQuery(query);
    googleApiGetAll(url, QStringLiteral("messages"), [this](QJsonObject result, QString error) { if (!error.isEmpty()) { m_busy = false; emit busyChanged(); setError(tr("Gmail sync failed: %1").arg(error)); return; } const QJsonArray rows = result.value(QStringLiteral("messages")).toArray(); if (rows.isEmpty()) { m_busy = false; emit busyChanged(); setStatus(tr("Gmail sync complete: no recent messages.")); return; }
        auto remaining = std::make_shared<int>(rows.size()); auto count = std::make_shared<int>(0); auto firstError = std::make_shared<QString>(); pushUndoSnapshot();
        for (const auto &v : rows) { const QString id = v.toObject().value(QStringLiteral("id")).toString(); QUrl detail(QStringLiteral("https://gmail.googleapis.com/gmail/v1/users/me/messages/") + id); QUrlQuery q; q.addQueryItem(QStringLiteral("format"), QStringLiteral("metadata")); q.addQueryItem(QStringLiteral("metadataHeaders"), QStringLiteral("From")); q.addQueryItem(QStringLiteral("metadataHeaders"), QStringLiteral("Subject")); detail.setQuery(q);
            googleApiGet(detail, [this, id, remaining, count, firstError](QJsonObject message, QString err) { if (!err.isEmpty() && firstError->isEmpty()) *firstError = err; if (err.isEmpty()) { const QJsonArray headers = message.value(QStringLiteral("payload")).toObject().value(QStringLiteral("headers")).toArray(); QString sender, subject; for (const auto &h : headers) { const auto o = h.toObject(); if (o.value(QStringLiteral("name")).toString().compare(QStringLiteral("From"), Qt::CaseInsensitive) == 0) sender = o.value(QStringLiteral("value")).toString(); if (o.value(QStringLiteral("name")).toString().compare(QStringLiteral("Subject"), Qt::CaseInsensitive) == 0) subject = o.value(QStringLiteral("value")).toString(); } const QString key = QStringLiteral("gmail:") + id; auto it = std::find_if(m_mailItems.begin(), m_mailItems.end(), [&key](const MailItem &m) { return m.id == key; }); if (it == m_mailItems.end()) { MailItem m; m.id = key; m.sender = sender; m.subject = subject; m.snippet = message.value(QStringLiteral("snippet")).toString(); m.unread = message.value(QStringLiteral("labelIds")).toArray().contains(QJsonValue(QStringLiteral("UNREAD"))); m.threadUrl = QStringLiteral("https://mail.google.com/mail/u/0/#all/") + id; m_mailItems.append(m); } else { it->sender = sender; it->subject = subject; it->snippet = message.value(QStringLiteral("snippet")).toString(); it->unread = message.value(QStringLiteral("labelIds")).toArray().contains(QJsonValue(QStringLiteral("UNREAD"))); } ++*count; }
                if (--*remaining == 0) { m_mailLastSyncedIso = now().toString(Qt::ISODate); applyHeuristicMailGist(); commitMutation(); m_busy = false; emit busyChanged(); if (!firstError->isEmpty()) setError(tr("Gmail sync partially failed: %1").arg(*firstError)); else { m_syncItemCount = *count; setStatus(tr("Gmail sync complete: up to %n recent messages updated.", "", *count)); } } });
        }
    }, 200);
}

bool Backend::exportDataToFile(const QString &path) const {
    QString err;
    if (!writeAtomicJson(path, exportSnapshot(false), &err)) {
        const_cast<Backend *>(this)->setError(tr("Export failed: %1").arg(err));
        return false;
    }
    const_cast<Backend *>(this)->setStatus(tr("Exported semester backup (secrets redacted)."));
    return true;
}

bool Backend::importDataFromFile(const QString &path) {
    QFile f(path);
    if (!f.exists() || !f.open(QIODevice::ReadOnly)) {
        setError(tr("Could not read backup file: %1").arg(path));
        return false;
    }
    QJsonParseError parseErr;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        setError(tr("Invalid JSON backup: %1").arg(parseErr.errorString()));
        return false;
    }
    const QJsonObject obj = doc.object();
    const int ver = obj.value("version").toInt(1);
    if (ver < 1 || ver > kProfileSchemaVersion || !obj.value("courses").isArray()) {
        setError(tr("Unrecognized Sapphire backup schema."));
        return false;
    }
    const auto previous = exportSnapshot();
    const bool wasReadOnly = m_profileReadOnly;
    if (wasReadOnly) {
        const QString recoveryPath = dataFilePath() + ".unreadable";
        if (QFile::exists(recoveryPath) || !QFile::copy(dataFilePath(), recoveryPath))
            return failPersistence(tr("Could not archive the unreadable profile at %1.").arg(recoveryPath));
        QFile::setPermissions(recoveryPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    }
    m_profileReadOnly = false;
    const QString preservedApiKey = m_aiApiKey;
    restoreSnapshot(obj);
    if (m_aiApiKey.isEmpty() && !preservedApiKey.isEmpty())
        m_aiApiKey = preservedApiKey;
    if (!saveToDisk()) {
        m_profileReadOnly = wasReadOnly;
        restoreSnapshot(previous);
        rebuildDerivedState();
        return false;
    }
    m_undoStack.append(previous);
    if (m_undoStack.size() > kMaxUndoSnapshots) m_undoStack.removeFirst();
    m_redoStack.clear();
    emit historyChanged();
    rebuildDerivedState();
    emit settingsChanged();
    emit focusChanged();
    setStatus(tr("Restored semester data from %1.").arg(QFileInfo(path).fileName()));
    return true;
}

void Backend::pickAndImportData() {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->openFile(tr("Restore Sapphire Backup"), tr("JSON (*.json)"), "*.json",
                       [this](const QString &path, const QString &err) {
                           if (!err.isEmpty()) {
                               setError(err);
                               return;
                           }
                           if (!path.isEmpty())
                               importDataFromFile(path);
                       });
}

void Backend::pickAndExportData() {
    if (!m_picker) {
        setError(tr("File picker is unavailable."));
        return;
    }
    m_picker->saveFile(tr("Export Sapphire Backup"), "sapphire-semester.json",
                       tr("JSON (*.json)"), "*.json",
                       [this](const QString &path, const QString &err) {
                           if (!err.isEmpty()) {
                               setError(err);
                               return;
                           }
                           if (!path.isEmpty())
                               exportDataToFile(path);
                       });
}

bool Backend::openExternalUrl(const QString &rawUrl) {
    const QString trimmed = rawUrl.trimmed();
    if (trimmed.isEmpty()) {
        setError(tr("No URL configured yet."));
        return false;
    }
    const QUrl url(trimmed);
    if (!isAllowedExternalScheme(url)) {
        setError(tr("URL must start with http://, https://, or mailto:."));
        return false;
    }
    return QDesktopServices::openUrl(url);
}

bool Backend::mailInstructor(const QString &courseId) {
    const Course *c = findCourse(courseId);
    if (!c || c->instructorEmail.isEmpty()) {
        setError(tr("No instructor email saved for this course."));
        return false;
    }
    const QString mailto = QStringLiteral("mailto:%1?subject=%2")
                               .arg(c->instructorEmail, QUrl::toPercentEncoding(c->code + ": "));
    return openExternalUrl(mailto);
}

void Backend::startPauseFocus() {
    if (m_focusRunning) {
        m_focusRunning = false;
        m_focusTimer.stop();
    } else {
        if (m_focusSecondsLeft <= 0) {
            m_focusSecondsLeft = (m_focusPhase == "break" ? m_focusBreakMinutes : m_focusDurationMinutes) * 60;
        }
        m_focusRunning = true;
        m_focusTimer.start();
    }
    emit focusChanged();
}

void Backend::resetFocus() {
    m_focusRunning = false;
    m_focusTimer.stop();
    m_focusPhase = "work";
    m_focusSecondsLeft = m_focusDurationMinutes * 60;
    emit focusChanged();
}

void Backend::startBreakPhase() {
    if (m_focusBreakMinutes <= 0)
        return;
    m_focusPhase = "break";
    m_focusSecondsLeft = m_focusBreakMinutes * 60;
    m_focusRunning = true;
    m_focusTimer.start();
    emit focusChanged();
}

void Backend::skipBreakPhase() {
    m_focusRunning = false;
    m_focusTimer.stop();
    m_focusPhase = "work";
    m_focusSecondsLeft = m_focusDurationMinutes * 60;
    emit focusChanged();
}

void Backend::setFocusTaskId(const QString &taskId) {
    if (m_focusTaskId == taskId)
        return;
    m_focusTaskId = taskId;
    emit focusChanged();
}

void Backend::startFocusForCourse(const QString &courseId, int minutes, const QString &taskId) {
    m_focusRunning = false;
    m_focusTimer.stop();
    m_focusPhase = "work";
    m_focusCourseId = courseId;
    m_focusTaskId = taskId;
    if (minutes > 0)
        m_focusDurationMinutes = std::clamp(minutes, 5, 120);
    m_focusSecondsLeft = m_focusDurationMinutes * 60;
    m_focusRunning = true;
    m_focusTimer.start();
    emit focusChanged();
    const Course *c = findCourse(courseId);
    setStatus(tr("Focus started for %1 (%2m).").arg(c ? c->code : tr("General")).arg(m_focusDurationMinutes));
}

void Backend::setFocusMinutes(int minutes) {
    const int clamped = std::clamp(minutes, 5, 120);
    m_focusDurationMinutes = clamped;
    if (!m_focusRunning)
        m_focusSecondsLeft = clamped * 60;
    emit focusChanged();
}

void Backend::setFocusCourseId(const QString &courseId) {
    if (m_focusCourseId == courseId)
        return;
    m_focusCourseId = courseId;
    emit focusChanged();
}

QString Backend::focusCourseCode() const {
    const Course *c = findCourse(m_focusCourseId);
    return c ? c->code : tr("General");
}

int Backend::focusMinutesToday() const {
    const QString todayIso = now().date().toString(Qt::ISODate);
    return m_focusDate == todayIso ? m_focusMinutesToday : 0;
}

void Backend::cycleFocusCourse() {
    if (m_courses.isEmpty()) {
        setFocusCourseId({});
        return;
    }
    if (m_focusCourseId.isEmpty()) {
        setFocusCourseId(m_courses.first().id);
        return;
    }
    for (int i = 0; i < m_courses.size(); ++i) {
        if (m_courses.at(i).id == m_focusCourseId) {
            setFocusCourseId(i + 1 < m_courses.size() ? m_courses.at(i + 1).id : QString());
            return;
        }
    }
    setFocusCourseId(m_courses.first().id);
}

bool Backend::dispatchNotification(const QString &title, const QString &body, const QString &urgency) {
    if (m_notifyBinary.isEmpty()) {
        setError(tr("Notification tool notify-send was not found."));
        return false;
    }
    if (!QProcess::startDetached(m_notifyBinary, {"-a", "Sapphire", "-u", urgency, title, body})) {
        setError(tr("Desktop notification failed."));
        return false;
    }
    return true;
}

int Backend::checkAndNotify(int leadMinutesOverride, bool headless) {
    const int lead = leadMinutesOverride > 0 ? leadMinutesOverride : m_notifyLeadMinutes;
    const QDateTime current = now();
    const QDate today = current.date();
    const QString todayIso = today.toString(Qt::ISODate);
    const int dow = today.dayOfWeek();
    const QTime curTime = current.time();
    if (m_notifiedKeysDate != todayIso) {
        m_notifiedKeys.clear();
        m_notifiedKeysDate = todayIso;
    }
    int sent = 0;
    bool persistedDirty = false;

    // 1. Custom User Alarms (and snoozed alarms) — skip mutating GUI alarm state in headless CLI runs
    if (!headless) {
        for (auto &a : m_alarms) {
            if (!a.enabled)
                continue;
            bool shouldFire = false;
            if (!a.snoozedUntilIso.isEmpty()) {
                const QDateTime snoozeDt = QDateTime::fromString(a.snoozedUntilIso, Qt::ISODate);
                if (snoozeDt.isValid() && current >= snoozeDt) {
                    shouldFire = true;
                    a.snoozedUntilIso.clear();
                }
            } else if (!a.scheduledAtIso.isEmpty()) {
                const QDateTime scheduled = QDateTime::fromString(a.scheduledAtIso, Qt::ISODate);
                shouldFire = scheduled.isValid() && current >= scheduled && scheduled.secsTo(current) <= 90;
            } else if (a.lastFiredDate != todayIso) {
                const bool dayMatch = (a.repeat == "daily" || a.repeat == "once")
                                      || (a.repeat == "weekdays" && dow <= 5);
                const QTime alarmTime = QTime::fromString(a.timeHHMM, "HH:mm");
                if (dayMatch && alarmTime.isValid()) {
                    const int secs = alarmTime.secsTo(curTime);
                    if (secs >= 0 && secs <= 90)
                        shouldFire = true;
                }
            }
            if (shouldFire) {
                a.lastFiredDate = todayIso;
                if (a.repeat == "once")
                    a.enabled = false;
                const Course *c = findCourse(a.courseId);
                const QString sub = c ? QStringLiteral("%1 · %2").arg(c->code, a.timeHHMM) : a.timeHHMM;
                triggerAlarmOverlay(a.id, a.title, sub, "alarm", a.sound);
                persistedDirty = true;
                ++sent;
            }
        }

        // 2. Evening Daily Study Goal Check
        if (!m_goalReminderTime.isEmpty() && focusMinutesToday() < m_dailyStudyGoalMinutes) {
            const QTime goalTime = QTime::fromString(m_goalReminderTime, "HH:mm");
            if (goalTime.isValid()) {
                const int secs = goalTime.secsTo(curTime);
                const QString key = QStringLiteral("goal:%1").arg(todayIso);
                if (secs >= 0 && secs <= 90 && !m_notifiedKeys.contains(key)) {
                    m_notifiedKeys.insert(key);
                    persistedDirty = true;
                    const int left = std::max(0, m_dailyStudyGoalMinutes - focusMinutesToday());
                    triggerAlarmOverlay("daily-goal",
                                        tr("Daily Study Goal"),
                                        tr("%n min remaining to hit today's target.", "", left),
                                        "goal",
                                        m_alarmSoundEnabled);
                    ++sent;
                }
            }
        }
    }

    bool inQuietHours = false;
    if (m_quietHoursEnabled) {
        const QTime qs = QTime::fromString(m_quietHoursStart, "HH:mm");
        const QTime qe = QTime::fromString(m_quietHoursEnd, "HH:mm");
        if (qs.isValid() && qe.isValid()) {
            inQuietHours = (qs <= qe) ? (curTime >= qs && curTime <= qe)
                                      : (curTime >= qs || curTime <= qe);
        }
    }

    // 3. Upcoming Classes
    if (m_notificationsEnabled && !inQuietHours) {
    for (const auto &s : m_slots) {
        const bool matchesToday = s.dateIso.isEmpty() ? (s.dayOfWeek == dow) : (s.dateIso == todayIso);
        if (!matchesToday)
            continue;
        const QTime start = QTime::fromString(s.startTime, "HH:mm");
        if (!start.isValid())
            continue;
        const int mins = static_cast<int>(curTime.secsTo(start) / 60);
        if (mins >= 0 && mins <= lead) {
            const QString key = QStringLiteral("slot:%1:%2").arg(s.id, todayIso);
            if (m_notifiedKeys.contains(key))
                continue;
            const Course *c = findCourse(s.courseId);
            const QString code = c ? c->code : s.kind;
            const QString room = s.room.isEmpty() && c ? c->room : s.room;
            if (dispatchNotification(
                    tr("Class in %n min", "", mins),
                    room.isEmpty() ? code : QStringLiteral("%1 · %2").arg(code, room))) {
                m_notifiedKeys.insert(key);
                persistedDirty = true;
                if (!headless && mins <= 2 && m_alarmSoundEnabled)
                    m_alarmPlayer.playChime();
                ++sent;
            }
        }
    }

    // 4. Imminent Deadlines
    for (const auto &t : m_tasks) {
        if (t.completed)
            continue;
        const QDateTime due = parseDueIso(t.dueIso);
        if (!due.isValid())
            continue;
        const qint64 mins = current.secsTo(due) / 60;
        if (mins >= 0 && mins <= 120) {
            const QString key = QStringLiteral("task:%1:%2").arg(t.id, todayIso);
            if (m_notifiedKeys.contains(key))
                continue;
            const Course *c = findCourse(t.courseId);
            const QString prefix = c ? (c->code + " · ") : QString();
            if (dispatchNotification(
                    tr("Deadline soon"),
                    QStringLiteral("%1%2 (%3)").arg(prefix, t.title, due.time().toString("HH:mm")),
                    "critical")) {
                m_notifiedKeys.insert(key);
                persistedDirty = true;
                ++sent;
            }
        }
    }
    }
    if (persistedDirty) {
        saveToDisk();
        rebuildDerivedState();
    }
    return sent;
}

bool Backend::sendTestNotification() {
    const bool ok = dispatchNotification(
        tr("Sapphire notifications active"),
        tr("Reminders will fire %n min before class.", "", m_notifyLeadMinutes));
    if (ok)
        setStatus(tr("Sent test notification."));
    return ok;
}

void Backend::refreshTranslations() {
    if (!m_statusMessage.isEmpty() || !m_errorMessage.isEmpty())
        clearFeedback();
    rebuildDerivedState();
    emit settingsChanged();
}

void Backend::loadSampleSemester() {
    pushUndoSnapshot();
    m_courses.clear();
    m_slots.clear();
    m_tasks.clear();
    m_documents.clear();
    m_notes.clear();
    m_syllabusUnits.clear();
    m_flashcards.clear();
    m_studySessions.clear();
    m_alarms.clear();

    m_semesterName = "Semester V · SICSR";
    m_moodleUrl.clear();
    m_mailUrl = "https://mail.google.com";
    m_classroomUrl = "https://classroom.google.com";
    m_driveUrl = "https://drive.google.com";
    m_docsUrl = "https://docs.google.com";
    m_dailyStudyGoalMinutes = 120;

    const QDate today = now().date();
    const int dow = today.dayOfWeek();
    const int altDow = (dow % 5) + 1;
    const QString tNow = now().toString(Qt::ISODate);

    Course cs{"cs301", "CS 301", "Data Structures & Algorithms", "Dr. Maya Lin",
              "mlin@example.edu", "Room 303", "#60A5FA", 4.0, 21, 24, 75, 91.5,
              "", -1.0, {}, "Sem V", true, {}};
    Course math{"math214", "MATH 214", "Research Methodology", "Mr. Arun Kumar",
                "akumar@example.edu", "Room 203", "#34D399", 3.0, 14, 19, 75, 84.0,
                "", -1.0, {}, "Sem V", true, {}};
    Course phys{"bpp302", "BPP 302", "Best Programming Practices", "Mr. Saket Patrikar",
                "spatrikar@example.edu", "Lab 305", "#F472B6", 4.0, 18, 21, 75, 88.0,
                "", -1.0, {}, "Sem V", true, {}};
    Course hum{"ls110", "LS 110", "Lean Startup", "Ms. Sayali Bedre",
               "sbedre@example.edu", "Room 207", "#FBBF24", 2.0, 11, 12, 75, 94.0,
               "", -1.0, {}, "Sem V", true, {}};
    m_courses = {cs, math, phys, hum};

    const QTime nextHr = QTime(std::min(20, std::max(8, now().time().hour())), 30);
    m_slots = {
        {"s1", cs.id, dow, nextHr.toString("HH:mm"), nextHr.addSecs(3600).toString("HH:mm"), "Room 303", "Lecture", "", "", ""},
        {"s2", math.id, dow, nextHr.addSecs(4500).toString("HH:mm"), nextHr.addSecs(8100).toString("HH:mm"), "Room 203", "Tutorial", "", "", ""},
        {"s3", phys.id, dow, nextHr.addSecs(9000).toString("HH:mm"), nextHr.addSecs(12600).toString("HH:mm"), "Lab 305", "Lab", "", "", ""},
        {"s4", cs.id, altDow, "09:30", "10:45", "Room 303", "Lecture", "", "", ""},
        {"s5", hum.id, altDow, "11:30", "12:30", "Room 207", "Lecture", "", "", ""},
        {"s6", phys.id, (dow + 1) % 5 + 1, "10:30", "12:30", "Lab 305", "Lab", "", "", ""}
    };

    m_tasks = {
        {"t1", cs.id, "Graph Shortest Paths Lab 4", "Assignment",
         QDateTime(today, QTime(23, 59)).toString("yyyy-MM-dd'T'HH:mm"), false,
         "", "Submit Dijkstra + A* benchmark", ""},
        {"t2", math.id, "Hypothesis Testing Midterm Quiz", "Quiz",
         QDateTime(today.addDays(2), QTime(18, 0)).toString("yyyy-MM-dd'T'HH:mm"), false,
         "", "Chapters 5.1–5.4", ""},
        {"t3", phys.id, "Clean Architecture Refactoring", "Assignment",
         QDateTime(today.addDays(4), QTime(23, 59)).toString("yyyy-MM-dd'T'HH:mm"), false,
         "", "Extract interface adapters + unit tests", ""},
        {"t4", hum.id, "Customer Discovery Canvas", "Project",
         QDateTime(today.addDays(-1), QTime(17, 0)).toString("yyyy-MM-dd'T'HH:mm"), true,
         "", "Submitted on Moodle", ""}
    };

    m_documents = {
        {"d1", cs.id, "CS 301 Syllabus & Grading Rubric", "", "Syllabus", "Syllabus", "", tNow},
        {"d2", cs.id, "CS 301 Endsem 2025 Question Paper", "https://drive.google.com", "Paper", "Past Papers", "2025 Endsem", tNow},
        {"d3", math.id, "Research Methodology 2024 Backlog Paper", "https://drive.google.com", "Paper", "Past Papers", "2024 Endsem", tNow},
        {"d4", phys.id, "SOLID Principles & Testing Slides", "https://docs.google.com", "Slides", "Slides", "", tNow}
    };

    m_syllabusUnits = {
        {"u1", cs.id, "Unit 1: Asymptotic Analysis & Trees", "Big-O, AVL, Red-Black, B-Trees", "done", 1},
        {"u2", cs.id, "Unit 2: Graph Traversal & Shortest Paths", "BFS, DFS, Dijkstra, Bellman-Ford, Floyd-Warshall", "done", 2},
        {"u3", cs.id, "Unit 3: Dynamic Programming", "Knapsack, LCS, Matrix Chain, DAG DP", "doing", 3},
        {"u4", cs.id, "Unit 4: Greedy & NP-Completeness", "Huffman, MST, P vs NP, Reductions", "todo", 4},
        {"u5", math.id, "Unit 1: Research Design & Sampling", "Qualitative vs Quantitative, Stratified Sampling", "done", 1},
        {"u6", math.id, "Unit 2: Hypothesis Testing & ANOVA", "t-test, Chi-square, p-values", "doing", 2},
        {"u7", phys.id, "Unit 1: SOLID & Clean Code", "SRP, OCP, Dependency Inversion", "done", 1},
        {"u8", hum.id, "Unit 1: Build-Measure-Learn Loop", "MVP, Pivot vs Persevere", "done", 1}
    };

    m_notes = {
        {"n1", cs.id, "Dijkstra vs Bellman-Ford Cheat Sheet",
         "• Dijkstra: O((V + E) log V) with binary heap — requires non-negative weights.\n"
         "• Bellman-Ford: O(VE) — handles negative edges and detects negative cycles.\n\n"
         "Q: What is the time complexity of Dijkstra with a binary heap?\n"
         "A: O((V + E) log V), requiring non-negative edge weights.\n\n"
         "Bellman-Ford complexity :: O(V * E), supports negative weights and detects negative cycles.", tNow, true},
        {"n2", math.id, "Hypothesis Testing Summary",
         "1. State H0 (null) and H1 (alternative).\n"
         "2. Pick significance level alpha = 0.05.\n\n"
         "Type I Error :: Rejecting a true null hypothesis (false positive, alpha).", tNow, false}
    };

    m_flashcards.clear();
    for (const auto &n : m_notes)
        syncNoteFlashcards(n);

    m_studySessions = {
        {"ss1", cs.id, today.addDays(-5).toString(Qt::ISODate), 75, tNow, ""},
        {"ss2", math.id, today.addDays(-4).toString(Qt::ISODate), 125, tNow, ""},
        {"ss3", phys.id, today.addDays(-3).toString(Qt::ISODate), 90, tNow, ""},
        {"ss4", cs.id, today.addDays(-2).toString(Qt::ISODate), 130, tNow, ""},
        {"ss5", hum.id, today.addDays(-1).toString(Qt::ISODate), 60, tNow, ""},
        {"ss6", cs.id, today.toString(Qt::ISODate), 50, tNow, ""}
    };
    m_focusDate = today.toString(Qt::ISODate);
    m_focusMinutesToday = 50;

    m_alarms = {
        {"a1", "Morning Flashcard Sprint", "07:30", "weekdays", cs.id, true, true, "", "", {}},
        {"a2", "Evening Revision Block", "19:30", "daily", "", true, true, "", "", {}}
    };

    m_mailItems = {
        {"m1", "Examination Cell", "Endsem Practical Schedule & Room Allocation",
         "CS 301 & BPP 302 practical viva slots published for Dec 2.", "", "10:15",
         "https://mail.google.com/mail/u/0/#inbox", "EXAM",
         "CS 301 & BPP 302 practical viva dates released for Dec 2.",
         today.addDays(5).toString("yyyy-MM-dd") + "T09:30", true, false, false, false},
        {"m2", "Dr. Maya Lin", "CS 301 Graph Lab 4 Submission Reminder",
         "Upload Dijkstra + A* benchmark archive to Moodle before 23:59 tonight.", "", "09:40",
         "https://mail.google.com/mail/u/0/#inbox", "DEADLINE",
         "Submit Graph Lab 4 Dijkstra + A* benchmark by 23:59 tonight.",
         today.toString("yyyy-MM-dd") + "T23:59", true, false, false, false},
        {"m3", "Placement Cell", "Summer Internship Resume Shortlist Window",
         "Submit updated PDF resume on portal before Sunday 18:00.", "", "Yesterday",
         "https://mail.google.com/mail/u/0/#inbox", "PLACEMENT",
         "Upload updated internship resume before Sunday 18:00.",
         today.addDays(2).toString("yyyy-MM-dd") + "T18:00", false, false, false, false}
    };
    m_mailDigest = "2 priority items: Graph Lab 4 due tonight 23:59; practical exam schedule released for Dec 2.";
    m_mailLastSyncedIso = tNow;

    m_focusCourseId = cs.id;
    if (!commitMutation()) return;
    emit focusChanged();
    setStatus(tr("Loaded sample semester."));
}

void Backend::clearAllData() {
    pushUndoSnapshot();
    m_courses.clear();
    m_slots.clear();
    m_tasks.clear();
    m_documents.clear();
    m_notes.clear();
    m_syllabusUnits.clear();
    m_flashcards.clear();
    m_studySessions.clear();
    m_alarms.clear();
    m_assessments.clear();
    m_mailItems.clear();
    m_mailDigest.clear();
    m_mailLastSyncedIso.clear();
    m_attendanceMappings = {}; m_attendancePreview.clear(); m_connectionStates.clear();
    m_bluDrafts.clear(); m_bluActiveCourseId.clear();
    m_bluMessages.clear();
    m_bluSchedulePlan.clear();
    m_bluSummary.clear();
    m_bluLastOptimizedIso.clear();
    m_lmsAttendanceLastSyncedIso.clear();
    m_focusMinutesToday = 0;
    if (!commitMutation()) return;
    emit bluChanged();
    emit focusChanged();
    setStatus(tr("Cleared semester data."));
}
