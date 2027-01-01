// SPDX-FileCopyrightText: 2027 TheCryGirl
// SPDX-FileCopyrightText: 2027 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

#include "platformutil.h"

#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QWidget>

#include <qt_windows.h>
#include <shlobj.h>

namespace PlatformUtil
{

bool isOpenWithSupported()
{
    return true;
}

OpenWithResult openWith(QWidget *parent, const QUrl &localFileUrl)
{
    if (!localFileUrl.isLocalFile()) return OpenWithResult::Failed;

    const QFileInfo fileInfo(localFileUrl.toLocalFile());
    if (!fileInfo.isFile()) return OpenWithResult::Failed;

    const auto path = QDir::toNativeSeparators(fileInfo.absoluteFilePath()).toStdWString();
    // Without OAIF_EXEC, Windows 10 and later only show instructions for changing the default app
    // instead of opening the image with the chosen application.
    const OPENASINFO info{path.c_str(), nullptr, OAIF_EXEC};
    const HWND window = parent ? reinterpret_cast<HWND>(parent->winId()) : nullptr;
    const HRESULT result = SHOpenWithDialog(window, &info);
    if (SUCCEEDED(result)) return OpenWithResult::Ok;
    if (result == HRESULT_FROM_WIN32(ERROR_CANCELLED) || result == E_ABORT) return OpenWithResult::Cancelled;
    return OpenWithResult::Failed;
}

void showInFileManager(const QUrl &localFileUrl)
{
    const QFileInfo fileInfo(localFileUrl.toLocalFile());
    if (!fileInfo.exists()) return;

    QProcess::startDetached("explorer", QStringList() << "/select," << QDir::toNativeSeparators(fileInfo.absoluteFilePath()));
}

} // namespace PlatformUtil
