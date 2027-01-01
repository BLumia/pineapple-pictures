// SPDX-FileCopyrightText: None
// SPDX-License-Identifier: MIT

#include "imagepreloader.h"

#include <QDateTime>
#include <QDir>
#include <QImageReader>
#include <QThread>
#include <utility>

ImagePreloader::ImagePreloader()
{
    m_pool.setMaxThreadCount(1);
    m_pool.setThreadPriority(QThread::LowPriority);
}

ImagePreloader::~ImagePreloader()
{
    m_pool.clear();
    m_pool.waitForDone();
}

void ImagePreloader::preload(const QStringList &paths)
{
    m_pool.clear();
    QMutexLocker lock(&m_mutex);
    m_entries.removeIf([&paths](auto it) { return !paths.contains(it.key()); });

    for (const QString &path : paths) {
        if (path.isEmpty() || !m_entries.value(path).image.isNull()) continue;
        m_entries.insert(path, {});
        m_pool.start([this, path]() {
            Entry entry = read(path);
            QMutexLocker lock(&m_mutex);
            // Navigating while decoding may have removed this neighbor.
            auto it = m_entries.find(path);
            if (it != m_entries.end()) *it = std::move(entry);
        });
    }
}

ImagePreloader::Entry ImagePreloader::read(const QString &path)
{
    // Only speculate on common still images with predictable memory usage.
    constexpr qint64 maxBytes = 32 * 1024 * 1024;
    const QFileInfo file(path);
    QByteArray format = file.suffix().toLower().toLatin1();
    if (format == "jpg" || format == "jfif") format = "jpeg";
    if (format != "jpeg" && format != "png") return {};
    if (QDir::fromNativeSeparators(path).startsWith("//") || file.isSymLink() || !file.isFile()
            || file.size() <= 0 || file.size() > maxBytes || !file.lastModified().isValid()) return {};

    QImageReader reader(path, format);
    reader.setAutoDetectImageFormat(false);
    reader.setAutoTransform(true);
    if (!reader.canRead()) return {};
    const QSize size = reader.size();
    if (size.isEmpty() || qint64(size.width()) * size.height() > maxBytes / 4
            || (reader.supportsAnimation() && reader.imageCount() > 1)) return {};

    QImage image = reader.read();
    if (image.isNull() || image.sizeInBytes() > maxBytes) return {};
    return {file, std::move(image)};
}

QImage ImagePreloader::take(const QString &path)
{
    QMutexLocker lock(&m_mutex);
    Entry entry = m_entries.take(path);
    lock.unlock();

    if (entry.image.isNull()) return {};
    const QFileInfo current(path);
    if (!current.isFile() || current.size() != entry.file.size()
            || current.lastModified() != entry.file.lastModified()) return {};
    return entry.image;
}
