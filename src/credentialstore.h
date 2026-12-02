#pragma once

#include <QString>

class CredentialStore {
public:
    virtual ~CredentialStore() = default;

    virtual QString read(const QString &key) = 0;
    virtual bool write(const QString &key, const QString &secret, QString *error = nullptr) = 0;
    virtual bool remove(const QString &key, QString *error = nullptr) = 0;
};

class SystemCredentialStore final : public CredentialStore {
public:
    QString read(const QString &key) override;
    bool write(const QString &key, const QString &secret, QString *error = nullptr) override;
    bool remove(const QString &key, QString *error = nullptr) override;

private:
    QString toolPath() const;
};
