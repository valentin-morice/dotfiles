import QtQuick
import QtQuick.Layouts

// Hairline between menu groups. Spans the same width as the rows' hover fill,
// so lines and highlights share one left and one right edge, and keeps 5px
// clear above and below so a highlighted row never touches it.
Rectangle {
    Layout.fillWidth: true
    Layout.topMargin: 5
    Layout.bottomMargin: 5
    implicitHeight: 1
    Layout.minimumHeight: 1     // never squeezed by a card height animation
    color: Theme.borderSoft
}
