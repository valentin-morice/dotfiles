import QtQuick

// UI text. Proportional face, body size; override font.pixelSize / weight for
// the other steps of Theme's type scale.
Text {
    property bool dim: false

    font.family: Theme.fontUi
    font.pixelSize: Theme.textBody
    // Tabular figures so "Connected · 80%" doesn't jitter as numbers change.
    font.features: ({ "tnum": 1 })
    color: dim ? Theme.muted : Theme.fgSoft
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
}
