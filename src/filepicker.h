#pragma once

#include <QObject>
#include <QString>
#include <functional>

// Abstract file picker so the app uses xdg-desktop-portal in production while
// tests can inject a deterministic fake without touching D-Bus.
class FilePicker : public QObject {
    Q_OBJECT

public:
    using Callback = std::function<void(const QString &path, const QString &error)>;

    explicit FilePicker(QObject *parent = nullptr) : QObject(parent) {}
    ~FilePicker() override = default;

    virtual void openFile(const QString &title, const QString &filterName,
                          const QString &filterPattern, Callback callback) = 0;
    virtual void openFolder(const QString &title, Callback callback) {
        Q_UNUSED(title);
        callback({}, tr("Folder picker is unavailable."));
    }
    virtual void saveFile(const QString &title, const QString &suggestedName,
                          const QString &filterName, const QString &filterPattern,
                          Callback callback) = 0;
};
