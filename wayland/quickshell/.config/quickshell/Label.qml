import QtQuick

// UI text. Proportional face, body size; set `px` (fractional allowed, e.g.
// 13.5) for the other steps of Theme's type scale, never font.pixelSize.
Text {
    property bool dim: false

    font.family: Theme.fontUi
    property real px: Theme.textBody
    // pointSize, because pixelSize is integer-only: 0.75 pt per px at 96 dpi.
    font.pointSize: px * 0.75
    // Tabular figures so "Connected · 80%" doesn't jitter as numbers change.
    font.features: ({ "tnum": 1 })
    color: dim ? Theme.muted : Theme.fgSoft
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
}
