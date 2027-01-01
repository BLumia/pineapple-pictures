// SPDX-FileCopyrightText: None
// SPDX-License-Identifier: MIT

#pragma once

#include <QFileInfo>
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QThreadPool>

class ImagePreloader
{
public:
    ImagePreloader();
    ~ImagePreloader();

    void preload(const QStringList &paths);
    QImage take(const QString &path);

private:
    struct Entry {
        QFileInfo file;
        QImage image;
    };

    static Entry read(const QString &path);

    QMutex m_mutex;
    QHash<QString, Entry> m_entries;
    QThreadPool m_pool;
};
