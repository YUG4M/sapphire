#include "backend.h"
#include "attendanceparser.h"
#include <QFile>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QUrl>
#include <QQuickWebEngineProfile>
#include <QWebEngineCookieStore>
#include <cmath>

namespace {
bool sameSite(const QUrl &a, const QUrl &b) {
    return a.isValid() && b.isValid() && a.scheme() == "https" && b.scheme() == "https"
        && !a.host().isEmpty() && a.host() == b.host() && a.port(443) == b.port(443);
}
QString mappingKey(const QString &source, const QVariantMap &row) {
    const QUrl url(source);
    return url.scheme() + "://" + url.authority() + "|" + row.value("courseUrl").toString()
        + "|" + row.value("courseName").toString().toCaseFolded();
}
QString courseCode(const QString &name) {
    static const QRegularExpression re(R"(^\s*([A-Za-z]{1,8}\s*\d{2,4})\b)");
    const auto match = re.match(name);
    return match.hasMatch() ? match.captured(1).simplified().toUpper() : name.left(24);
}
}

void Backend::clearMoodleSession(QObject *profile) {
    auto *webProfile = qobject_cast<QQuickWebEngineProfile *>(profile);
    if (!webProfile || webProfile->persistentStoragePath() != webEngineProfilePath()) return;
    webProfile->cookieStore()->deleteAllCookies();
    webProfile->clearHttpCache();
    discardAttendancePreview();
    m_attendanceImportStatus = tr("Session cookies cleared. Sign in again to import attendance.");
    emit attendancePreviewChanged();
}

QString Backend::attendanceExtractionScript() const {
    QFile file(":/attendance-extract.js");
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
}

QString Backend::moodleAttendanceUrl() const {
    return QStringLiteral("https://lms.sicsr.ac.in/mod/attendance/view.php?mode=2&sesscourses=all&id=10139&view=5");
}

bool Backend::isAttendanceReportUrl(const QString &url) const {
    return QUrl(url) == QUrl(moodleAttendanceUrl());
}

bool Backend::previewMoodleAttendanceJson(const QString &json, const QString &sourceUrl) {
    m_attendancePreview.clear();
    m_attendancePreviewSource.clear();
    const QUrl base(moodleAttendanceUrl());
    if (!isAttendanceReportUrl(sourceUrl)) {
        m_attendanceImportStatus = tr("Open the SICSR attendance report before importing.");
        emit attendancePreviewChanged();
        return false;
    }
    QString error;
    auto rows = AttendanceParser::parse(json, &error);
    if (rows.isEmpty()) {
        m_attendanceImportStatus = error; emit attendancePreviewChanged(); return false;
    }
    for (auto &value : rows) {
        auto row = value.toMap();
        const QString remoteUrl = row.value("courseUrl").toString();
        if (!remoteUrl.isEmpty() && !sameSite(QUrl(remoteUrl), base)) {
            m_attendanceImportStatus = tr("The report contains a course link outside your Moodle site.");
            emit attendancePreviewChanged(); return false;
        }
        QString id = m_attendanceMappings.value(mappingKey(sourceUrl, row)).toString();
        if (!findCourse(id)) id.clear();
        if (id.isEmpty()) {
            QStringList matches;
            for (const auto &c : m_courses) {
                if ((!remoteUrl.isEmpty() && c.moodleCourseUrl == remoteUrl)
                    || (!c.code.isEmpty() && c.code.compare(courseCode(row.value("courseName").toString()), Qt::CaseInsensitive) == 0)
                    || c.name.compare(row.value("courseName").toString(), Qt::CaseInsensitive) == 0)
                    matches.append(c.id);
            }
            if (matches.size() == 1) id = matches.first();
        }
        row["targetCourseId"] = id;
        const Course *course = findCourse(id);
        row["previous"] = course && attendancePercent(*course) >= 0
            ? QString::number(attendancePercent(*course), 'f', 1) + "%" : tr("No matched snapshot");
        value = row;
    }
    m_attendancePreview = rows; m_attendancePreviewSource = moodleAttendanceUrl();
    m_attendanceImportStatus = tr("Review %n rows and resolve course matches before applying.", "", rows.size());
    emit attendancePreviewChanged(); return true;
}

void Backend::setAttendancePreviewTarget(int index, const QString &id) {
    if (index < 0 || index >= m_attendancePreview.size() || (!id.isEmpty() && id != "__new__" && !findCourse(id))) return;
    auto row = m_attendancePreview[index].toMap(); row["targetCourseId"] = id;
    const auto *c = findCourse(id);
    row["previous"] = c && attendancePercent(*c) >= 0 ? QString::number(attendancePercent(*c), 'f', 1) + "%" : tr("New course");
    m_attendancePreview[index] = row; emit attendancePreviewChanged();
}
void Backend::setAttendancePreviewSelected(int index, bool selected) {
    if (index < 0 || index >= m_attendancePreview.size()) return;
    auto row = m_attendancePreview[index].toMap(); row["selected"] = selected;
    m_attendancePreview[index] = row; emit attendancePreviewChanged();
}
void Backend::discardAttendancePreview() {
    m_attendancePreview.clear(); m_attendancePreviewSource.clear(); emit attendancePreviewChanged();
}

bool Backend::applyAttendancePreview() {
    if (m_busy) {
        setError(tr("Wait for the current sync before applying attendance."));
        return false;
    }
    QSet<QString> targets;
    int count = 0;
    for (const auto &v : m_attendancePreview) {
        const auto row = v.toMap(); if (!row.value("selected").toBool()) continue;
        const QString id = row.value("targetCourseId").toString();
        if (id.isEmpty() || (id != "__new__" && !findCourse(id)) || (id != "__new__" && targets.contains(id))) {
            m_attendanceImportStatus = tr("Match each selected row to a distinct course, or choose Create course.");
            emit attendancePreviewChanged(); return false;
        }
        targets.insert(id); ++count;
    }
    if (!count) return false;
    const auto before = exportSnapshot();
    pushUndoSnapshot();
    for (const auto &v : m_attendancePreview) {
        auto row = v.toMap(); if (!row.value("selected").toBool()) continue;
        QString id = row.value("targetCourseId").toString();
        if (id == "__new__") {
            Course c; c.id = makeId(); c.code = courseCode(row.value("courseName").toString());
            c.name = row.value("courseName").toString(); c.moodleCourseUrl = row.value("courseUrl").toString();
            c.minAttendance = m_defaultMinAttendance; c.color = "#7DD3FC"; id = c.id; m_courses.append(c);
        }
        auto *c = findCourseMutable(id);
        row["sourceUrl"] = m_attendancePreviewSource; row["syncedAt"] = now().toString(Qt::ISODate);
        row.remove("selected"); row.remove("previous"); row.remove("targetCourseId");
        c->attendanceSnapshot = row;
        c->lmsAttendancePercent = row.value("percent").toDouble();
        c->lmsSyncIso = row.value("syncedAt").toString();
        m_attendanceMappings[mappingKey(m_attendancePreviewSource, row)] = id;
    }
    m_lmsAttendanceLastSyncedIso = now().toString(Qt::ISODate);
    const QString message = tr("Applied %n attendance snapshots. Local check-ins were preserved. Undo is available.", "", count);
    m_connectionStates["attendance"] = QVariantMap{{"state", "updated"}, {"message", message},
        {"lastAttempt", m_lmsAttendanceLastSyncedIso}, {"lastSuccess", m_lmsAttendanceLastSyncedIso}, {"itemCount", count}};
    if (!saveToDisk()) {
        restoreSnapshot(before); m_undoStack.removeLast(); rebuildDerivedState(); emit historyChanged();
        m_attendanceImportStatus = tr("Could not save attendance; the previous data was restored.");
        emit attendancePreviewChanged(); return false;
    }
    rebuildDerivedState(); emit settingsChanged();
    discardAttendancePreview();
    m_attendanceImportStatus = message;
    emit attendancePreviewChanged(); setStatus(m_attendanceImportStatus); return true;
}

bool Backend::attendanceCountsKnown(const Course &c) {
    if (c.attendanceSnapshot.isEmpty()) return c.totalClasses > 0;
    return c.attendanceSnapshot.value("measure").toString() == "sessions"
        && c.attendanceSnapshot.value("total").toInt() > 0;
}
int Backend::attendanceAttended(const Course &c) {
    return c.attendanceSnapshot.isEmpty() ? c.attended : c.attendanceSnapshot.value("attended", 0).toInt();
}
int Backend::attendanceTotal(const Course &c) {
    return c.attendanceSnapshot.isEmpty() ? c.totalClasses : c.attendanceSnapshot.value("total", 0).toInt();
}
double Backend::attendancePercent(const Course &c) {
    if (!c.attendanceSnapshot.isEmpty()) return c.attendanceSnapshot.value("percent", -1).toDouble();
    return c.totalClasses > 0 ? 100.0 * c.attended / c.totalClasses : -1;
}
int Backend::attendanceSkip(const Course &c) {
    return attendanceCountsKnown(c) ? safeSkipCount(attendanceAttended(c), attendanceTotal(c), c.minAttendance) : -1;
}
int Backend::attendanceNeed(const Course &c) {
    return attendanceCountsKnown(c) ? mustAttendCount(attendanceAttended(c), attendanceTotal(c), c.minAttendance) : -1;
}

void Backend::beginConnectionSync(const QString &source) {
    m_activeSyncSource = source; m_syncItemCount = -1;
    auto state = m_connectionStates.value(source).toMap();
    state["state"] = "working"; state["message"] = tr("Working…");
    m_connectionStates[source] = state; emit settingsChanged();
}
void Backend::finishConnectionSync(const QString &message, bool success) {
    const QString source = m_activeSyncSource; m_activeSyncSource.clear();
    auto state = m_connectionStates.value(source).toMap();
    state["state"] = success ? "updated" : "failed";
    state["message"] = message; state["lastAttempt"] = now().toString(Qt::ISODate);
    state["itemCount"] = m_syncItemCount;
    if (success) state["lastSuccess"] = now().toString(Qt::ISODate);
    m_connectionStates[source] = state; saveToDisk(); emit settingsChanged();
}
