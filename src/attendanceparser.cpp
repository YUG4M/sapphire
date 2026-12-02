#include "attendanceparser.h"
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QSet>
#include <cmath>

QVariantList AttendanceParser::parse(const QString &json, QString *error) {
    QJsonParseError parseError;
    const auto doc = QJsonDocument::fromJson(json.toUtf8(), &parseError);
    auto fail = [error](const QString &message) { if (error) *error = message; return QVariantList{}; };
    if (parseError.error != QJsonParseError::NoError || !doc.isObject())
        return fail(QObject::tr("The attendance page returned unreadable data."));
    const auto root = doc.object();
    if (root.value("needsLogin").toBool())
        return fail(QObject::tr("Sign in to Moodle, open your attendance report, and import again."));
    QVariantList rows;
    QSet<QString> seen;
    for (const auto &value : root.value("rows").toArray()) {
        const auto row = value.toObject();
        const auto name = row.value("courseName").toString().simplified();
        if (name.isEmpty()) continue;
        const QString measure = row.value("measure").toString("percentage");
        double percent = row.value("percent").toDouble(-1);
        const double attended = row.value("attended").toDouble(-1);
        const double total = row.value("total").toDouble(-1);
        const double points = row.value("pointsEarned").toDouble(-1);
        const double possible = row.value("pointsPossible").toDouble(-1);
        if (measure == "sessions") {
            if (!std::isfinite(attended) || !std::isfinite(total) || attended < 0 || total <= 0 || attended > total
                || attended != std::floor(attended) || total != std::floor(total) || total > 100000)
                return fail(QObject::tr("Invalid session counts for %1; nothing was imported.").arg(name));
            const double countPercent = 100.0 * attended / total;
            if (percent >= 0 && std::abs(percent - countPercent) > 0.51)
                return fail(QObject::tr("Counts and percentage disagree for %1. Review this report before importing.").arg(name));
            percent = countPercent;
        } else if (measure == "points") {
            if (!std::isfinite(points) || !std::isfinite(possible) || points < 0 || possible <= 0 || points > possible)
                return fail(QObject::tr("Invalid attendance points for %1.").arg(name));
            if (percent < 0) percent = 100.0 * points / possible;
        } else if (measure != "percentage") {
            return fail(QObject::tr("Unknown attendance measurement for %1.").arg(name));
        }
        if (!std::isfinite(percent) || percent < 0 || percent > 100)
            return fail(QObject::tr("Invalid attendance percentage for %1.").arg(name));
        const QString url = row.value("courseUrl").toString();
        const QString key = url + "|" + name.toCaseFolded();
        if (seen.contains(key)) return fail(QObject::tr("Multiple attendance rows describe %1. Open one complete report before importing.").arg(name));
        seen.insert(key);
        rows.append(QVariantMap{{"courseName", name}, {"courseUrl", url}, {"measure", measure},
            {"percent", percent}, {"attended", attended}, {"total", total},
            {"pointsEarned", points}, {"pointsPossible", possible}, {"selected", true}, {"targetCourseId", ""}});
    }
    if (rows.isEmpty()) return fail(QObject::tr("No supported attendance rows found. Open the course overview attendance table; your saved data is unchanged."));
    return rows;
}
