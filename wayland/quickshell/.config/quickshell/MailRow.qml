import QtQuick
import QtQuick.Layouts

// One unread message in the mail menu: the sender's initial on a round chip
// (MenuRow's size), sender + quiet time on the first line, subject under it.
// Same borderless hover fill as MenuRow.
Rectangle {
    id: root

    property string sender
    property string subject
    property string time
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 52
    radius: Theme.radiusRow
    color: hover.hovered ? Theme.bgSel : "transparent"

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: root.clicked() }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 12
        spacing: 10

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 28
            implicitHeight: 28
            radius: width / 2
            color: hover.hovered ? Theme.bgHover : Theme.bgSel
            Behavior on color { ColorAnimation { duration: 150 } }

            Label {
                anchors.centerIn: parent
                // First letter or digit, skipping quotes and punctuation.
                text: (root.sender.replace(/^[^0-9A-Za-z\u00C0-\uFFFF]+/, "").charAt(0) || "?").toUpperCase()
                color: Theme.fgSoft
                font.weight: Font.DemiBold
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    Layout.fillWidth: true
                    text: root.sender || "Unknown sender"
                    color: Theme.fg
                    font.weight: Font.DemiBold
                }
                Label {
                    visible: text !== ""
                    text: root.time
                    color: Theme.mutedDim
                    px: Theme.textSmall
                }
            }
            Label {
                Layout.fillWidth: true
                text: root.subject || "(no subject)"
                color: Theme.fgSoft
                px: Theme.textSmall
            }
        }
    }
}
