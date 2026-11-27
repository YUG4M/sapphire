#pragma once

#include "filepicker.h"

#include <QDBusContext>
#include <QHash>

// XDG Desktop Portal file picker adapted from Omacut's portalfilepicker pattern.
class PortalFilePicker : public FilePicker, protected QDBusContext {
    Q_OBJECT

public:
    explicit PortalFilePicker(QObject *parent = nullptr);

    void openFile(const QString &title, const QString &filterName,
                  const QString &filterPattern, Callback callback) override;
    void openFolder(const QString &title, Callback callback) override;
    void saveFile(const QString &title, const QString &suggestedName,
                  const QString &filterName, const QString &filterPattern,
                  Callback callback) override;

private slots:
    void onPortalResponse(uint response, const QVariantMap &results);

private:
    void startRequest(const QString &method, const QString &title,
                      const QVariantMap &options, Callback callback);

    QHash<QString, Callback> m_pending;
    int m_counter = 0;
};
