// SPDX-FileCopyrightText: 2026 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

#include "colorbutton.h"

#include <QColorDialog>
#include <QPainter>

ColorButton::ColorButton(QWidget *parent)
    : QToolButton(parent)
    , m_color(Qt::transparent)
{
    setFixedSize(32, 22);
    setCursor(Qt::PointingHandCursor);

    connect(this, &QToolButton::clicked, this, [this](){
        const QColor color = QColorDialog::getColor(m_color, window(), QString(), QColorDialog::ShowAlphaChannel);
        if (color.isValid()) {
            setColor(color);
        }
    });
}

QColor ColorButton::color() const
{
    return m_color;
}

void ColorButton::setColor(const QColor &color)
{
    if (!color.isValid() || color == m_color) {
        return;
    }

    m_color = color;
    setToolTip(color.name(QColor::HexArgb));
    update();
    emit colorChanged(m_color);
}

void ColorButton::paintEvent(QPaintEvent *event)
{
    // Let the style draw the frame first so the hover/press feedback is kept,
    // then paint the color inside it.
    QToolButton::paintEvent(event);

    QPainter painter(this);
    const QRect colorRect = rect().adjusted(3, 3, -3, -3);
    painter.fillRect(colorRect, m_color);
    // a thin border, so light colors stay visible on a light button face (and vice versa)
    painter.setPen(QPen(palette().mid().color()));
    painter.drawRect(colorRect.adjusted(0, 0, -1, -1));
}
