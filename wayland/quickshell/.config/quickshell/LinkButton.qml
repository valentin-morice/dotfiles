import QtQuick

// Accent text link ("Advanced settings in nmtui…").
Label {
    id: root
    signal clicked()

    color: Theme.accent
    px: Theme.textSmall
    font.underline: area.containsMouse

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
