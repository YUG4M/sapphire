#include "sicsrclient.h"

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QUrl>
#include <QUrlQuery>

namespace {
QString decodeHtmlEntities(QString text) {
    text.replace("&amp;", "&");
    text.replace("&lt;", "<");
    text.replace("&gt;", ">");
    text.replace("&quot;", "\"");
    text.replace("&#039;", "'");
    text.replace("&nbsp;", " ");
    return text.trimmed();
}

// Parses RFC-4180 CSV rows, handling quoted fields with commas or embedded quotes.
QVector<QStringList> parseCsvRows(const QString &csvText) {
    QVector<QStringList> rows;
    QStringList currentRow;
    QString field;
    bool inQuotes = false;

    const QString clean = csvText;
    for (int i = 0; i < clean.size(); ++i) {
        const QChar ch = clean.at(i);
        if (inQuotes) {
            if (ch == '"') {
                if (i + 1 < clean.size() && clean.at(i + 1) == '"') {
                    field.append('"');
                    ++i;
                } else {
                    inQuotes = false;
                }
            } else {
                field.append(ch);
            }
        } else {
            if (ch == '"') {
                inQuotes = true;
            } else if (ch == ',') {
                currentRow.append(field);
                field.clear();
            } else if (ch == '\r') {
                continue;
            } else if (ch == '\n') {
                currentRow.append(field);
                field.clear();
                if (!currentRow.isEmpty() && !(currentRow.size() == 1 && currentRow.first().isEmpty()))
                    rows.append(currentRow);
                currentRow.clear();
            } else {
                field.append(ch);
            }
        }
    }
    if (!field.isEmpty() || !currentRow.isEmpty()) {
        currentRow.append(field);
        rows.append(currentRow);
    }
    return rows;
}

QString deriveCourseCode(const QString &title) {
    static const QSet<QString> stopWords = {
        "AND", "OF", "THE", "IN", "FOR", "TO", "WITH", "ON", "BY", "AN", "A", "USING", "LAB", "PRACTICAL"
    };
    const QStringList words = title.split(QRegularExpression("[^A-Za-z0-9]+"), Qt::SkipEmptyParts);
    if (words.isEmpty())
        return "COURSE";
    if (words.size() == 1)
        return words.first().left(6).toUpper();

    QString initials;
    for (const QString &w : words) {
        const QString up = w.toUpper();
        if (stopWords.contains(up))
            continue;
        if (up.at(0).isDigit()) {
            initials.append(up);
        } else {
            initials.append(up.at(0));
        }
        if (initials.size() >= 5)
            break;
    }
    if (initials.size() < 2)
        initials = words.first().left(4).toUpper();
    return initials;
}
}  // namespace

QVector<SicsrClient::BatchOption> SicsrClient::parseBatchOptionsFromHtml(const QString &html) {
    QVector<BatchOption> out;
    const QRegularExpression selectRe(
        R"(<select[^>]*id=["']typematch["'][^>]*>([\s\S]*?)</select>)",
        QRegularExpression::CaseInsensitiveOption);
    const QRegularExpressionMatch selectMatch = selectRe.match(html);
    if (!selectMatch.hasMatch())
        return out;

    const QString block = selectMatch.captured(1);
    const QRegularExpression optRe(
        R"(<option\b[^>]*\bvalue=["']([^"']+)["'][^>]*>([^<]+)</option>)",
        QRegularExpression::CaseInsensitiveOption);
    auto it = optRe.globalMatch(block);
    while (it.hasNext()) {
        const QRegularExpressionMatch m = it.next();
        const QString code = m.captured(1).trimmed();
        const QString label = decodeHtmlEntities(m.captured(2));
        if (code.isEmpty() || label.isEmpty() || label.startsWith("type.", Qt::CaseInsensitive))
            continue;
        out.append({code, label});
    }
    return out;
}

QDateTime SicsrClient::parseMrbsTimestamp(const QString &raw) {
    // Format from MRBS CSV: "11:30:00 - Tuesday 13 October 2026"
    const QString trimmed = raw.trimmed();
    const int sep = trimmed.indexOf(" - ");
    if (sep <= 0)
        return {};
    const QString timePart = trimmed.left(sep).trimmed();
    QString datePart = trimmed.mid(sep + 3).trimmed();
    // Drop weekday prefix ("Tuesday ") so QDate::fromString parses deterministically regardless of locale.
    const int firstSpace = datePart.indexOf(' ');
    if (firstSpace > 0)
        datePart = datePart.mid(firstSpace + 1).trimmed();

    const QTime t = QTime::fromString(timePart, "HH:mm:ss");
    const QDate d = QLocale::c().toDate(datePart, "dd MMMM yyyy");
    if (!t.isValid() || !d.isValid())
        return {};
    return QDateTime(d, t);
}

void SicsrClient::parseBriefDescription(const QString &brief, QString *courseTitleOut,
                                        QString *courseCodeOut, QString *instructorOut) {
    // Typical format: "BCA Sem V Div A - Lean Startup - Ms. Sayali Bedre"
    const QStringList parts = brief.split(" - ", Qt::SkipEmptyParts);
    QString title;
    QString instructor;
    if (parts.size() >= 3) {
        instructor = parts.last().trimmed();
        // Middle segments form the subject name (skip leading batch tag if it mentions Sem/Div/BCA/BBA/MBA/MSC).
        const QString first = parts.first().trimmed();
        const bool firstIsBatch = first.contains(QRegularExpression(
            "\\b(Sem|Div|BCA|BBA|MBA|MSC|Honours|Major|Minor)\\b", QRegularExpression::CaseInsensitiveOption));
        const int startIdx = firstIsBatch ? 1 : 0;
        QStringList mid;
        for (int i = startIdx; i < parts.size() - 1; ++i)
            mid.append(parts.at(i).trimmed());
        title = mid.join(" - ");
    } else if (parts.size() == 2) {
        const QString last = parts.last().trimmed();
        const bool lastIsTeacher = last.contains(QRegularExpression(
            "^(Dr\\.|Mr\\.|Ms\\.|Mrs\\.|Prof\\.)", QRegularExpression::CaseInsensitiveOption));
        if (lastIsTeacher) {
            title = parts.first().trimmed();
            instructor = last;
        } else {
            title = parts.last().trimmed();
        }
    } else {
        title = brief.trimmed();
    }

    if (title.isEmpty())
        title = brief.trimmed();
    if (courseTitleOut)
        *courseTitleOut = title;
    if (courseCodeOut)
        *courseCodeOut = deriveCourseCode(title);
    if (instructorOut)
        *instructorOut = instructor;
}

QVector<SicsrClient::MrbsEntry> SicsrClient::parseReportCsv(const QString &csvText) {
    QVector<MrbsEntry> out;
    const QVector<QStringList> rows = parseCsvRows(csvText);
    if (rows.size() <= 1)
        return out;

    const QStringList header = rows.first();
    auto colIndex = [&](const QString &name) {
        for (int i = 0; i < header.size(); ++i)
            if (header.at(i).trimmed().compare(name, Qt::CaseInsensitive) == 0)
                return i;
        return -1;
    };

    const int iBrief = colIndex("Brief description");
    const int iArea = colIndex("Area");
    const int iRoom = colIndex("Room");
    const int iStart = colIndex("Start time");
    const int iEnd = colIndex("End time");
    const int iType = colIndex("Type");
    if (iBrief < 0 || iStart < 0 || iEnd < 0)
        return out;

    for (int r = 1; r < rows.size(); ++r) {
        const QStringList &row = rows.at(r);
        if (row.size() <= std::max({iBrief, iStart, iEnd}))
            continue;
        const QDateTime start = parseMrbsTimestamp(row.at(iStart));
        const QDateTime end = parseMrbsTimestamp(row.at(iEnd));
        if (!start.isValid() || !end.isValid())
            continue;

        MrbsEntry entry;
        entry.briefDescription = row.at(iBrief).trimmed();
        entry.area = (iArea >= 0 && iArea < row.size()) ? row.at(iArea).trimmed() : QString();
        entry.room = (iRoom >= 0 && iRoom < row.size()) ? row.at(iRoom).trimmed() : QString();
        entry.typeLabel = (iType >= 0 && iType < row.size()) ? row.at(iType).trimmed() : QString();
        entry.startTime = start;
        entry.endTime = end;
        entry.dayOfWeek = start.date().dayOfWeek();
        entry.isExam = entry.typeLabel.compare("EXAM", Qt::CaseInsensitive) == 0
                       || entry.briefDescription.contains(QRegularExpression("\\bEXAM\\b", QRegularExpression::CaseInsensitiveOption));
        entry.semester = extractSemesterTag(entry.briefDescription);
        parseBriefDescription(entry.briefDescription, &entry.courseTitle, &entry.courseCode, &entry.instructor);
        out.append(entry);
    }
    return out;
}

QString SicsrClient::extractSemesterTag(const QString &text) {
    static const QRegularExpression semRe(
        R"(\bSem(?:ester)?\s*[:\-]?\s*(VIII|VII|VI|IV|V|III|II|I|[1-8])\b)",
        QRegularExpression::CaseInsensitiveOption);
    const QRegularExpressionMatch m = semRe.match(text);
    if (!m.hasMatch())
        return {};
    const QString token = m.captured(1).toUpper();
    static const QHash<QString, QString> numToRoman = {
        {"1", "I"}, {"2", "II"}, {"3", "III"}, {"4", "IV"},
        {"5", "V"}, {"6", "VI"}, {"7", "VII"}, {"8", "VIII"}
    };
    const QString roman = numToRoman.value(token, token);
    return QStringLiteral("Sem ") + roman;
}

int SicsrClient::semesterSortRank(const QString &semester) {
    const QString clean = semester.trimmed().toUpper();
    if (clean.isEmpty())
        return 99;
    static const QHash<QString, int> ranks = {
        {"SEM I", 1}, {"SEM II", 2}, {"SEM III", 3}, {"SEM IV", 4},
        {"SEM V", 5}, {"SEM VI", 6}, {"SEM VII", 7}, {"SEM VIII", 8},
        {"I", 1}, {"II", 2}, {"III", 3}, {"IV", 4},
        {"V", 5}, {"VI", 6}, {"VII", 7}, {"VIII", 8}
    };
    if (ranks.contains(clean))
        return ranks.value(clean);
    const QString parsed = extractSemesterTag(clean).toUpper();
    if (!parsed.isEmpty() && ranks.contains(parsed))
        return ranks.value(parsed);
    return 50;
}

void SicsrClient::fetchBatchOptions(
    QNetworkAccessManager *nam, QObject *context,
    std::function<void(const QVector<BatchOption> &, const QString &)> callback) {
    QNetworkRequest req(QUrl("http://time-table.sicsr.ac.in/report.php"));
    req.setTransferTimeout(15000);
    QNetworkReply *reply = nam->get(req);
    QObject::connect(reply, &QNetworkReply::finished, context, [reply, cb = std::move(callback)] {
        reply->deleteLater();
        const int statusCode = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() != QNetworkReply::NoError || (statusCode >= 400 && statusCode > 0)) {
            cb({}, statusCode > 0 ? QStringLiteral("HTTP %1: %2").arg(statusCode).arg(reply->errorString()) : reply->errorString());
            return;
        }
        const QVector<BatchOption> opts = parseBatchOptionsFromHtml(QString::fromUtf8(reply->readAll()));
        if (opts.isEmpty()) {
            cb({}, QStringLiteral("No batch options found on time-table.sicsr.ac.in."));
            return;
        }
        cb(opts, {});
    });
}

void SicsrClient::fetchWeekTimetable(
    QNetworkAccessManager *nam, QObject *context,
    const QStringList &typeCodes, const QDate &fromDate, const QDate &toDate,
    std::function<void(const QVector<MrbsEntry> &, const QString &)> callback) {
    if (typeCodes.isEmpty()) {
        callback({}, QStringLiteral("Select at least one SICSR batch or division."));
        return;
    }

    QUrl url("http://time-table.sicsr.ac.in/report.php");
    QUrlQuery q;
    q.addQueryItem("phase", "2");
    q.addQueryItem("from_day", QString::number(fromDate.day()));
    q.addQueryItem("from_month", QString::number(fromDate.month()));
    q.addQueryItem("from_year", QString::number(fromDate.year()));
    q.addQueryItem("to_day", QString::number(toDate.day()));
    q.addQueryItem("to_month", QString::number(toDate.month()));
    q.addQueryItem("to_year", QString::number(toDate.year()));
    for (const QString &code : typeCodes)
        q.addQueryItem("typematch[]", code);
    q.addQueryItem("output", "0");
    q.addQueryItem("output_format", "1"); // CSV
    q.addQueryItem("sortby", "s");
    url.setQuery(q);

    QNetworkRequest req(url);
    req.setTransferTimeout(15000);
    QNetworkReply *reply = nam->get(req);
    QObject::connect(reply, &QNetworkReply::finished, context, [reply, cb = std::move(callback)] {
        reply->deleteLater();
        const int statusCode = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() != QNetworkReply::NoError || (statusCode >= 400 && statusCode > 0)) {
            cb({}, statusCode > 0 ? QStringLiteral("HTTP %1: %2").arg(statusCode).arg(reply->errorString()) : reply->errorString());
            return;
        }
        const QString csv = QString::fromUtf8(reply->readAll());
        const QVector<MrbsEntry> entries = parseReportCsv(csv);
        cb(entries, {});
    });
}
