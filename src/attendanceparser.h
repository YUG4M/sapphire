#pragma once
#include <QString>
#include <QVariantList>

namespace AttendanceParser {
// Parse extracted rows without mutating the student's saved records.
QVariantList parse(const QString &json, QString *error);
}
