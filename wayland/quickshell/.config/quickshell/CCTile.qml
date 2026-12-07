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
    color: hover.hovered ? Theme.bgSel : Theme.bgAlt
    border.width: 1
    border.color: Theme.borderSoft

    // HoverHandler, not the MouseArea's containsMouse: the chip's own MouseArea
    // would steal hover and un-highlight the tile while over the icon.
    HoverHandler { id: hover }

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

        CCButton {
            size: 32
            icon: root.icon
            on: root.on
            busy: root.busy
            onClicked: root.toggled()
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
