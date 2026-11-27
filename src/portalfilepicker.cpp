// Portal file chooser pattern follows Omacut (MIT, David Heinemeier Hansson).
#include "portalfilepicker.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QUrl>

struct PortalFilterRule {
    uint type;
    QString pattern;
};

struct PortalFilter {
    QString name;
    QList<PortalFilterRule> rules;
};

Q_DECLARE_METATYPE(PortalFilterRule)
Q_DECLARE_METATYPE(PortalFilter)

QDBusArgument &operator<<(QDBusArgument &arg, const PortalFilterRule &rule) {
    arg.beginStructure();
    arg << rule.type << rule.pattern;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalFilterRule &rule) {
    arg.beginStructure();
    arg >> rule.type >> rule.pattern;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const PortalFilter &filter) {
    arg.beginStructure();
    arg << filter.name << filter.rules;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalFilter &filter) {
    arg.beginStructure();
    arg >> filter.name >> filter.rules;
    arg.endStructure();
    return arg;
}

namespace {
void registerPortalMetaTypes() {
    static const bool registered = [] {
        qDBusRegisterMetaType<PortalFilterRule>();
        qDBusRegisterMetaType<QList<PortalFilterRule>>();
        qDBusRegisterMetaType<PortalFilter>();
        qDBusRegisterMetaType<QList<PortalFilter>>();
        return true;
    }();
    Q_UNUSED(registered);
}
}  // namespace

PortalFilePicker::PortalFilePicker(QObject *parent) : FilePicker(parent) {
    registerPortalMetaTypes();
}

void PortalFilePicker::openFile(const QString &title, const QString &filterName,
                                const QString &filterPattern, Callback callback) {
    QVariantMap options;
    if (!filterPattern.isEmpty()) {
        PortalFilter filter{filterName, {}};
        const QStringList parts = filterPattern.split(' ', Qt::SkipEmptyParts);
        for (const QString &p : parts)
            filter.rules.append({0u, p});
        options.insert("filters", QVariant::fromValue(QList<PortalFilter>{filter}));
    }
    startRequest("OpenFile", title, options, std::move(callback));
}

void PortalFilePicker::openFolder(const QString &title, Callback callback) {
    QVariantMap options;
    options.insert("directory", true);
    startRequest("OpenFile", title, options, std::move(callback));
}

void PortalFilePicker::saveFile(const QString &title, const QString &suggestedName,
                                const QString &filterName, const QString &filterPattern,
                                Callback callback) {
    QVariantMap options;
    if (!suggestedName.isEmpty())
        options.insert("current_name", suggestedName);
    if (!filterPattern.isEmpty()) {
        PortalFilter filter{filterName, {}};
        const QStringList parts = filterPattern.split(' ', Qt::SkipEmptyParts);
        for (const QString &p : parts)
            filter.rules.append({0u, p});
        options.insert("filters", QVariant::fromValue(QList<PortalFilter>{filter}));
    }
    startRequest("SaveFile", title, options, std::move(callback));
}

void PortalFilePicker::startRequest(const QString &method, const QString &title,
                                    const QVariantMap &options, Callback callback) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        callback({}, tr("D-Bus session bus is unavailable for file picker."));
        return;
    }

    const QString token = QStringLiteral("sapphire_%1").arg(++m_counter);
    QVariantMap opts = options;
    opts.insert("handle_token", token);
    opts.insert("modal", true);

    const QString sender = bus.baseService().mid(1).replace('.', '_');
    const QString expectedPath = QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2")
                                     .arg(sender, token);
    m_pending.insert(expectedPath, callback);

    bus.connect("org.freedesktop.portal.Desktop", expectedPath,
                "org.freedesktop.portal.Request", "Response",
                this, SLOT(onPortalResponse(uint,QVariantMap)));

    QDBusMessage msg = QDBusMessage::createMethodCall(
        "org.freedesktop.portal.Desktop",
        "/org/freedesktop/portal/desktop",
        "org.freedesktop.portal.FileChooser",
        method);
    msg << QString() << title << opts;

    QDBusReply<QDBusObjectPath> reply = bus.call(msg);
    if (!reply.isValid()) {
        m_pending.remove(expectedPath);
        bus.disconnect("org.freedesktop.portal.Desktop", expectedPath,
                       "org.freedesktop.portal.Request", "Response",
                       this, SLOT(onPortalResponse(uint,QVariantMap)));
        callback({}, tr("Could not open portal file dialog: %1").arg(reply.error().message()));
        return;
    }

    const QString actualPath = reply.value().path();
    if (actualPath != expectedPath) {
        m_pending.remove(expectedPath);
        bus.disconnect("org.freedesktop.portal.Desktop", expectedPath,
                       "org.freedesktop.portal.Request", "Response",
                       this, SLOT(onPortalResponse(uint,QVariantMap)));
        m_pending.insert(actualPath, callback);
        bus.connect("org.freedesktop.portal.Desktop", actualPath,
                    "org.freedesktop.portal.Request", "Response",
                    this, SLOT(onPortalResponse(uint,QVariantMap)));
    }
}

void PortalFilePicker::onPortalResponse(uint response, const QVariantMap &results) {
    const QString path = message().path();
    const Callback callback = m_pending.take(path);
    QDBusConnection::sessionBus().disconnect(
        "org.freedesktop.portal.Desktop", path,
        "org.freedesktop.portal.Request", "Response",
        this, SLOT(onPortalResponse(uint,QVariantMap)));

    if (!callback)
        return;
    if (response != 0) {
        callback({}, {});
        return;
    }
    const QStringList uris = results.value("uris").toStringList();
    if (uris.isEmpty()) {
        callback({}, {});
        return;
    }
    const QUrl url(uris.first());
    callback(url.isLocalFile() ? url.toLocalFile() : uris.first(), {});
}
