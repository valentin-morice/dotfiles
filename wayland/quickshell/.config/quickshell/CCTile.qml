import QtQuick
import QtQuick.Layouts

// Control Centre tile: a round icon chip (accent fill = on) with a title and
// a status line. Clicking the chip toggles; clicking the rest of the tile
// opens its detail (e.g. the Wi-Fi menu). MouseAreas, so the chip's click
// never also fires the tile's.
Rectangle {
    id: root

    property string icon
    property string title
    property string status: ""
    property bool on: false
    property bool busy: false
    signal toggled()
    signal opened()

    Layout.fillWidth: true
    implicitHeight: 56
    radius: Theme.radius
    color: body.containsMouse ? Theme.bgSel : Theme.bgAlt
    border.width: 1
    border.color: Theme.borderSoft

    MouseArea {
        id: body
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.opened()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        Rectangle {
            id: chip
            implicitWidth: 32
            implicitHeight: 32
            radius: 16
            color: root.on ? Theme.accent : (chipMouse.containsMouse ? Theme.bgHover : Theme.bgSel)
            Behavior on color { ColorAnimation { duration: 120 } }

            SequentialAnimation on opacity {
                running: root.busy
                loops: Animation.Infinite
                onRunningChanged: if (!running) chip.opacity = 1
                NumberAnimation { to: 0.4; duration: 500 }
                NumberAnimation { to: 1; duration: 500 }
            }

            Icon {
                anchors.centerIn: parent
                name: root.icon
                size: 18
                color: root.on ? Theme.accentText : Theme.fgSoft
            }
            MouseArea {
                id: chipMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggled()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label {
                Layout.fillWidth: true
                text: root.title
                color: Theme.fg
                font.weight: Font.DemiBold
            }
            Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.status
                color: Theme.muted
                px: Theme.textSmall
            }
        }
    }
}
