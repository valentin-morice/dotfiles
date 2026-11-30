import QtQuick

// Small borderless glyph button (info, forget). `danger` turns the glyph red
// on hover, for destructive actions.
Rectangle {
    id: root
    property string icon
    property bool danger: false
    signal clicked()

    implicitWidth: 28
    implicitHeight: 28
    radius: Theme.radiusRow
    color: area.containsMouse ? Theme.bgHover : "transparent"

    Icon {
        anchors.centerIn: parent
        name: root.icon
        size: 17
        color: area.containsMouse ? (root.danger ? Theme.urgent : Theme.fg) : Theme.muted
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
