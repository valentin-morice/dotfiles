import QtQuick

// On/off switch. Purely visual + click; the owner binds `checked` to the real
// state and flips the real state in onToggled, so the switch can never drift
// from what BlueZ / NetworkManager report.
Rectangle {
    id: root
    property bool checked: false
    property bool busy: false
    signal toggled()

    implicitWidth: 38
    implicitHeight: 22
    radius: height / 2
    color: checked ? Theme.accent : Theme.bgHover
    opacity: busy ? 0.6 : 1
    Behavior on color { ColorAnimation { duration: 150 } }

    Rectangle {
        width: 16
        height: 16
        radius: 8
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        color: root.checked ? Theme.accentText : Theme.fgSoft
        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (!root.busy) root.toggled()
    }
}
