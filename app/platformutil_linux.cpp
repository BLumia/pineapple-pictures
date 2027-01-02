// SPDX-FileCopyrightText: 2027 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

// Linux (and, as the fallback for other desktop Unixes, which take the same code paths).

#include "platformutil.h"

#include <QDesktopServices>
#include <QFile>
#include <QFileInfo>

#ifdef HAVE_QTDBUS
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QDebug>
#include <QEventLoop>
#include <QGuiApplication>
#include <QWidget>
#include <QUuid>
#endif // HAVE_QTDBUS

using namespace Qt::Literals::StringLiterals;

#ifdef HAVE_QTDBUS
namespace
{

const QString PortalService = u"org.freedesktop.portal.Desktop"_s;
const QString PortalPath = u"/org/freedesktop/portal/desktop"_s;
const QString OpenUriInterface = u"org.freedesktop.portal.OpenURI"_s;
const QString RequestInterface = u"org.freedesktop.portal.Request"_s;

// The "ask" option of OpenURI was introduced in version 3 of the portal interface.
constexpr uint MinimumOpenUriVersion = 3;

int portalOpenUriVersion()
{
    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return -1;

    QDBusInterface portalInterface(PortalService, PortalPath, OpenUriInterface, bus);
    if (!portalInterface.isValid()) return -1;
    portalInterface.setTimeout(1000);
    bool ok = false;
    const uint version = portalInterface.property("version").toUInt(&ok);
    return ok ? static_cast<int>(version) : -1;
}

class PortalRequest : public QObject
{
    Q_OBJECT
public:
    explicit PortalRequest(QObject *parent = nullptr) : QObject(parent) {}

    bool done = false;
    uint response = 2;

public slots:
    void onResponse(uint responseCode, const QVariantMap &results)
    {
        Q_UNUSED(results)
        response = responseCode;
        done = true;
        emit finished();
    }

signals:
    void finished();
};

} // namespace
#endif // HAVE_QTDBUS

namespace PlatformUtil
{

bool isOpenWithSupported()
{
#ifdef HAVE_QTDBUS
    return portalOpenUriVersion() >= static_cast<int>(MinimumOpenUriVersion);
#else
    return false;
#endif // HAVE_QTDBUS
}

OpenWithResult openWith(QWidget *parent, const QUrl &localFileUrl)
{
#ifdef HAVE_QTDBUS
    if (!localFileUrl.isLocalFile()) return OpenWithResult::Failed;

    const QFileInfo fileInfo(localFileUrl.toLocalFile());
    if (!fileInfo.isFile()) return OpenWithResult::Failed;

    if (portalOpenUriVersion() < static_cast<int>(MinimumOpenUriVersion)) {
        return OpenWithResult::NotSupported;
    }

    QFile file(fileInfo.absoluteFilePath());
    if (!file.open(QIODevice::ReadOnly)) return OpenWithResult::Failed;

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return OpenWithResult::NotSupported;

    // The portal creates the Request object at a predictable path so that the caller can
    // subscribe to its Response signal before making the call, avoiding a race condition.
    const QString token = u"ppic_"_s + QUuid::createUuid().toString(QUuid::Id128);
    QString sender = bus.baseService();
    if (sender.startsWith(u':')) sender.remove(0, 1);
    sender.replace(u'.', u'_');
    const QString predictedRequestPath =
        u"/org/freedesktop/portal/desktop/request/"_s + sender + u'/' + token;

    PortalRequest request;
    QEventLoop loop;
    QObject::connect(&request, &PortalRequest::finished, &loop, &QEventLoop::quit);

    QString subscribedPath;
    auto subscribeToRequest = [&](const QString &path) {
        const char *slot = SLOT(onResponse(uint,QVariantMap));
        if (!bus.connect(PortalService, path, RequestInterface, u"Response"_s, &request, slot)) {
            return false;
        }
        subscribedPath = path;
        return true;
    };
    auto unsubscribeFromRequest = [&]() {
        if (subscribedPath.isEmpty()) return;
        bus.disconnect(PortalService, subscribedPath, RequestInterface, u"Response"_s,
                       &request, SLOT(onResponse(uint,QVariantMap)));
        subscribedPath.clear();
    };

    if (!subscribeToRequest(predictedRequestPath)) return OpenWithResult::Failed;

    QVariantMap options;
    options.insert(u"handle_token"_s, token);
    options.insert(u"ask"_s, true);

    // The portal only tells the compositor the window identifier format it understands.
    // Wayland would need an xdg-foreign handle, so let the chooser be unparented there.
    QString parentWindow;
    if (parent && QGuiApplication::platformName() == u"xcb"_s) {
        parentWindow = u"x11:"_s + QString::number(parent->window()->winId(), 16);
    }

    // file:// URIs are not supported by OpenURI.OpenURI, so use OpenFile for local files.
    QDBusMessage message = QDBusMessage::createMethodCall(
        PortalService, PortalPath, OpenUriInterface, u"OpenFile"_s);
    message << parentWindow
            << QVariant::fromValue(QDBusUnixFileDescriptor(file.handle()))
            << options;

    QDBusPendingCall pending = bus.asyncCall(message, 5000);
    QDBusPendingCallWatcher watcher(pending);
    bool callFailed = false;
    QObject::connect(&watcher, &QDBusPendingCallWatcher::finished, &loop,
                     [&](QDBusPendingCallWatcher *self) {
        const QDBusMessage reply = self->reply();
        if (reply.type() != QDBusMessage::ReplyMessage) {
            qWarning() << "Failed to call the OpenURI portal:" << reply.errorMessage();
            callFailed = true;
            loop.quit();
            return;
        }

        if (request.done) {
            loop.quit();
            return;
        }

        const QString handle = reply.arguments().value(0).toString();
        if (!handle.isEmpty() && handle != subscribedPath) {
            // Old portal versions may not honor the predicted handle path.
            unsubscribeFromRequest();
            if (!subscribeToRequest(handle)) {
                callFailed = true;
                loop.quit();
            }
        }
    });

    if (!request.done && !callFailed) loop.exec();

    unsubscribeFromRequest();

    if (callFailed) return OpenWithResult::Failed;

    switch (request.response) {
    case 0:
        return OpenWithResult::Ok;
    case 1:
        return OpenWithResult::Cancelled;
    default:
        return OpenWithResult::Failed;
    }
#else
    Q_UNUSED(parent)
    Q_UNUSED(localFileUrl)
    return OpenWithResult::NotSupported;
#endif // HAVE_QTDBUS
}

void showInFileManager(const QUrl &localFileUrl)
{
    const QFileInfo fileInfo(localFileUrl.toLocalFile());
    if (!fileInfo.exists()) return;

    const QUrl folderUrl = QUrl::fromLocalFile(fileInfo.absolutePath());

#ifdef HAVE_QTDBUS
    // Use https://www.freedesktop.org/wiki/Specifications/file-manager-interface/ if possible
    const QDBusConnectionInterface * dbusIface = QDBusConnection::sessionBus().interface();
    if (!dbusIface || !dbusIface->isServiceRegistered(QLatin1String("org.freedesktop.FileManager1"))) {
        QDesktopServices::openUrl(folderUrl);
        return;
    }
    QDBusInterface fm1Iface(u"org.freedesktop.FileManager1"_s,
                            u"/org/freedesktop/FileManager1"_s,
                            u"org.freedesktop.FileManager1"_s);
    fm1Iface.setTimeout(1000);
    fm1Iface.callWithArgumentList(QDBus::Block, "ShowItems", {
                                      QStringList{localFileUrl.toString()},
                                      QString()
                                  });
    if (fm1Iface.lastError().isValid()) {
        QDesktopServices::openUrl(folderUrl);
    }
#else
    QDesktopServices::openUrl(folderUrl);
#endif // HAVE_QTDBUS
}

} // namespace PlatformUtil

#ifdef HAVE_QTDBUS
#include "platformutil_linux.moc"
#endif // HAVE_QTDBUS
