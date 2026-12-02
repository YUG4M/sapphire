#pragma once

#include <QDate>
#include <QDateTime>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVector>
#include <functional>

class QNetworkAccessManager;

// Client and parser for SICSR's MRBS timetable portal (time-table.sicsr.ac.in).
class SicsrClient {
public:
    struct BatchOption {
        QString code;
        QString label;
    };

    struct MrbsEntry {
        QString briefDescription;
        QString area;
        QString room;
        QDateTime startTime;
        QDateTime endTime;
        QString typeLabel;
        QString courseTitle;
        QString courseCode;
        QString instructor;
        QString semester;
        int dayOfWeek = 1;
        bool isExam = false;
    };

    static QString extractSemesterTag(const QString &text);
    static int semesterSortRank(const QString &semester);

    static QVector<BatchOption> parseBatchOptionsFromHtml(const QString &html);
    static QVector<MrbsEntry> parseReportCsv(const QString &csvText);
    static QDateTime parseMrbsTimestamp(const QString &raw);
    static void parseBriefDescription(const QString &brief, QString *courseTitleOut,
                                      QString *courseCodeOut, QString *instructorOut);

    static void fetchBatchOptions(QNetworkAccessManager *nam, QObject *context,
                                  std::function<void(const QVector<BatchOption> &, const QString &error)> callback);

    static void fetchWeekTimetable(QNetworkAccessManager *nam, QObject *context,
                                   const QStringList &typeCodes, const QDate &fromDate, const QDate &toDate,
                                   std::function<void(const QVector<MrbsEntry> &, const QString &error)> callback);
};
