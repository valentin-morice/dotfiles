import QtQuick

// A Material Symbols glyph by ligature name: Icon { name: "bluetooth" }.
Text {
    property string name
    property real size: 20

    text: name
    font.family: Theme.fontIcon
    font.weight: 500
    font.pixelSize: size
    color: Theme.fgSoft
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
