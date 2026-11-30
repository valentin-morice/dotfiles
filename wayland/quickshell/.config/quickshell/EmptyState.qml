import QtQuick
import QtQuick.Layouts

// Centred icon + one line, for "radio off" / "nothing found" states, so a menu
// never collapses to a bare title row.
ColumnLayout {
    property string icon
    property string text

    Layout.fillWidth: true
    Layout.topMargin: 14
    Layout.bottomMargin: 10
    spacing: 8

    Icon {
        name: parent.icon
        size: 30
        color: Theme.mutedDim
        Layout.alignment: Qt.AlignHCenter
    }
    Label {
        text: parent.text
        dim: true
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
}
