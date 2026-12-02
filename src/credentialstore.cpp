#include "credentialstore.h"

#include <QProcess>
#include <QStandardPaths>

QString SystemCredentialStore::toolPath() const {
    return QStandardPaths::findExecutable(QStringLiteral("secret-tool"));
}

QString SystemCredentialStore::read(const QString &key) {
    if (key.isEmpty())
        return {};

    const QString tool = toolPath();
    if (tool.isEmpty())
        return {};

    QProcess process;
    process.start(tool, {QStringLiteral("lookup"), QStringLiteral("application"),
                         QStringLiteral("sapphire"), QStringLiteral("key"), key});
    if (!process.waitForStarted(2000) || !process.waitForFinished(5000)) {
        process.kill();
        process.waitForFinished(1000);
        return {};
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0)
        return {};

    return QString::fromUtf8(process.readAllStandardOutput()).trimmed();
}

bool SystemCredentialStore::write(const QString &key, const QString &secret, QString *error) {
    auto fail = [error](const QString &message) {
        if (error)
            *error = message;
        return false;
    };
    if (key.isEmpty())
        return fail(QObject::tr("Credential key is empty."));

    const QString tool = toolPath();
    if (tool.isEmpty())
        return fail(QObject::tr("The OS keyring helper (secret-tool) is unavailable."));

    QProcess process;
    process.start(tool, {QStringLiteral("store"), QStringLiteral("--label=Sapphire credential"),
                         QStringLiteral("application"), QStringLiteral("sapphire"),
                         QStringLiteral("key"), key});
    if (!process.waitForStarted(2000))
        return fail(QObject::tr("Could not start the OS keyring helper."));

    const QByteArray payload = secret.toUtf8() + '\n';
    if (process.write(payload) != payload.size()) {
        process.kill();
        process.waitForFinished(1000);
        return fail(QObject::tr("Could not send the credential to the OS keyring."));
    }
    process.closeWriteChannel();
    if (!process.waitForFinished(10000)) {
        process.kill();
        process.waitForFinished(1000);
        return fail(QObject::tr("The OS keyring did not respond."));
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0)
        return fail(QObject::tr("Could not save the credential to the OS keyring."));

    if (error)
        error->clear();
    return true;
}

bool SystemCredentialStore::remove(const QString &key, QString *error) {
    auto fail = [error](const QString &message) {
        if (error)
            *error = message;
        return false;
    };
    if (key.isEmpty())
        return fail(QObject::tr("Credential key is empty."));

    const QString tool = toolPath();
    if (tool.isEmpty())
        return fail(QObject::tr("The OS keyring helper (secret-tool) is unavailable."));

    QProcess process;
    process.start(tool, {QStringLiteral("clear"), QStringLiteral("application"),
                         QStringLiteral("sapphire"), QStringLiteral("key"), key});
    if (!process.waitForStarted(2000))
        return fail(QObject::tr("Could not start the OS keyring helper."));
    if (!process.waitForFinished(5000)) {
        process.kill();
        process.waitForFinished(1000);
        return fail(QObject::tr("The OS keyring did not respond."));
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0)
        return fail(QObject::tr("Could not remove the credential from the OS keyring."));

    if (error)
        error->clear();
    return true;
}
