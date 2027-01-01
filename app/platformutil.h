// SPDX-FileCopyrightText: 2027 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

#ifndef PLATFORMUTIL_H
#define PLATFORMUTIL_H

#include <QUrl>

class QWidget;

// Interactions with the desktop shell that revolve around files: choosing an application
// to open a file with, and revealing a file in the file manager. Each platform provides
// its own implementation file (platformutil_*.cpp / .mm), so the shared code never needs
// platform ifdefs for this. Keep this limited to shell interactions; it is not a place
// for platform-specific code in general.
namespace PlatformUtil
{
enum class OpenWithResult {
    Ok,
    Cancelled,
    Failed,
    NotSupported,
};

// Whether there is a native "open with" chooser on this platform.
bool isOpenWithSupported();

// Lets the user pick an application to open the given local file with, and opens it.
// Where the platform allows it the chooser is modal to parent; dismissing it without
// a choice is reported as Cancelled, not as an error.
OpenWithResult openWith(QWidget *parent, const QUrl &localFileUrl);

// Reveals the given local file in the desktop's file manager. If the file manager can't
// be asked to select the file, its folder is opened instead.
void showInFileManager(const QUrl &localFileUrl);
}

#endif // PLATFORMUTIL_H
