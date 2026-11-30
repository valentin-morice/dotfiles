import QtQuick

// Segmented control ("Automatic | Manual"), macOS style: a sunken track with
// the selected segment raised. `current` is the selected index; selecting
// emits selected(index). The owner sets `current` (same pattern as Toggle).
Rectangle {
    id: root
    property var options: []
    property int current: 0
    signal selected(int index)

    implicitWidth: row.implicitWidth + 4
    implicitHeight: 28
    radius: Theme.radiusRow
    color: Theme.bg
    border.width: 1
    border.color: Theme.borderSoft

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 0

        Repeater {
            model: root.options
            delegate: Rectangle {
                id: seg
                required property string modelData
                required property int index
                readonly property bool on: root.current === index

                implicitWidth: Math.max(72, text.implicitWidth + 24)
                implicitHeight: 24
                radius: Theme.radiusRow - 2
                color: on ? Theme.bgHover : area.containsMouse ? Theme.bgSel : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Label {
                    id: text
                    anchors.centerIn: parent
                    text: seg.modelData
                    color: seg.on ? Theme.fg : Theme.muted
                    px: Theme.textSmall
                    font.weight: seg.on ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (!seg.on) root.selected(seg.index)
                }
            }
        }
    }
}
