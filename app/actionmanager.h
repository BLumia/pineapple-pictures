// SPDX-FileCopyrightText: 2025 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

#ifndef ACTIONMANAGER_H
#define ACTIONMANAGER_H

#include <QAction>

class MainWindow;

class ActionManager
{
public:
    explicit ActionManager() = default;
    ~ActionManager() = default;

    void setupAction(MainWindow * mainWindow);
    void retranslateUi(MainWindow *MainWindow);
    void setupShortcuts();

    // actionToggleActualSizeFit shows what clicking it will do: "Actual Size"
    // unless the view is already at 100%, in which case it offers "Fit to View".
    void updateZoomToggleAction(bool atActualSize);

    static QIcon loadHidpiIcon(const QString &resp, QSize sz = QSize(32, 32));

private:
    QIcon m_iconActualSize;
    QIcon m_iconZoomFit;
    bool m_zoomToggleAtActualSize = false;

public:
    QAction *actionOpen;
    QAction *actionSaveAs;

    QAction *actionActualSize;
    QAction *actionToggleActualSizeFit;
    QAction *actionToggleMaximize;
    QAction *actionZoomIn;
    QAction *actionZoomOut;
    QAction *actionToggleCheckerboard;
    QAction *actionRotateClockwise;
    QAction *actionRotateCounterClockwise;

    QAction *actionPrevPicture;
    QAction *actionNextPicture;

    QAction *actionTogglePauseAnimation;
    QAction *actionAnimationNextFrame;

    QAction *actionHorizontalFlip;
    QAction *actionFitInView;
    QAction *actionFitByWidth;
    QAction *actionFitLongImage;
    QAction *actionCopyPixmap;
    QAction *actionCopyFilePath;
    QAction *actionPaste;
    QAction *actionTrash;
    QAction *actionToggleStayOnTop;
    QAction *actionToggleProtectMode;
    QAction *actionToggleAvoidResetTransform;
    QAction *actionSettings;
    QAction *actionHelp;
#ifdef Q_OS_WIN
    QAction *actionOpenWith;
#endif // Q_OS_WIN
    QAction *actionLocateInFileManager;
    QAction *actionProperties;
    QAction *actionQuitApp;
};

#endif // ACTIONMANAGER_H
