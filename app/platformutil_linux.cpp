// SPDX-FileCopyrightText: 2027 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

// Linux (and, as the fallback for other desktop Unixes, which take the same code paths).

#include "platformutil.h"

#include <QDesktopServices>
#include <QFileInfo>

#ifdef HAVE_QTDBUS
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#endif // HAVE_QTDBUS

using namespace Qt::Literals::StringLiterals;

namespace PlatformUtil
{

bool isOpenWithSupported()
{
    // TODO: xdg-desktop-portal's OpenURI with "ask" set to true, or a chooser built from
    // the desktop entry files. Until then the action stays hidden.
    return false;
}

OpenWithResult openWith(QWidget *parent, const QUrl &localFileUrl)
{
    Q_UNUSED(parent)
    Q_UNUSED(localFileUrl)
    return OpenWithResult::NotSupported;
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
