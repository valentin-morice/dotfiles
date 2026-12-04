import QtQuick

// Round icon button, GNOME quick-settings style: the Control Centre's top row,
// and the toggle chip in its tiles. Accent fill = on; red = something running
// that a click stops (a recording); pulsing = in flight.
Rectangle {
    id: root

    property string icon
    property int size: 36
    property bool on: false
    property bool alert: false
    property bool busy: false
    signal clicked()

    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: alert ? Theme.urgent
         : on ? Theme.accent
         : mouse.containsMouse ? Theme.bgHover : Theme.bgSel
    Behavior on color { ColorAnimation { duration: 120 } }

    SequentialAnimation on opacity {
        running: root.busy
        loops: Animation.Infinite
        onRunningChanged: if (!running) root.opacity = 1
        NumberAnimation { to: 0.4; duration: 500 }
        NumberAnimation { to: 1; duration: 500 }
    }

    Icon {
        anchors.centerIn: parent
        name: root.icon
        size: 18
        color: root.alert || root.on ? Theme.accentText : Theme.fgSoft
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
