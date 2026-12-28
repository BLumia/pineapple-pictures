// SPDX-FileCopyrightText: 2026 Gary Wang <git@blumia.net>
//
// SPDX-License-Identifier: MIT

#ifndef COLORBUTTON_H
#define COLORBUTTON_H

#include <QColor>
#include <QToolButton>

// A small swatch that shows a color. Clicking it opens a QColorDialog (with
// the alpha channel, since e.g. the checkerboard colors are semi-transparent)
// and emits colorChanged() once a color has been picked.
class ColorButton : public QToolButton
{
    Q_OBJECT
public:
    explicit ColorButton(QWidget *parent = nullptr);

    QColor color() const;
    void setColor(const QColor &color);

signals:
    void colorChanged(const QColor &color);

protected:
    void paintEvent(QPaintEvent *event) override;

private:
    QColor m_color;
};

#endif // COLORBUTTON_H
