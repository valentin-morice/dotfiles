import QtQuick
import QtQuick.Layouts

// One device / network row, macOS menu style, always a single line: round
// icon chip, name, quiet trailing info. State lives on the chip — accent fill
// when connected, a pulse while connecting/pairing — so no status line.
// Borderless; the only chrome is a fill on hover.
Rectangle {
    id: root

    property string icon
    property string title
    property bool active: false       // connected: chip fills with the accent
    property bool busy: false         // connecting / pairing: chip pulses
    property bool dimmed: false       // unavailable right now (e.g. radio off)
    property string trailingText: ""  // quiet right-side text, e.g. "80%"
    property string trailingIcon: ""  // quiet right-side glyph, e.g. a lock
    property color trailingColor: Theme.mutedDim
    property string actionIcon: ""    // hover-only trailing button ("" = none)
    property bool interactive: true   // false: a readout (no hover fill, cursor or clicks)
    signal clicked()
    signal actionClicked()

    Layout.fillWidth: true
    implicitHeight: 36
    radius: Theme.radiusRow
    color: hover.hovered ? Theme.bgSel : "transparent"

    HoverHandler { id: hover; enabled: root.interactive; cursorShape: Qt.PointingHandCursor }
    TapHandler { enabled: root.interactive; onTapped: root.clicked() }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 10

        Rectangle {
            id: chip
            implicitWidth: 28
            implicitHeight: 28
            radius: width / 2

            SequentialAnimation on opacity {
                running: root.busy
                loops: Animation.Infinite
                onRunningChanged: if (!running) chip.opacity = 1
                NumberAnimation { to: 0.35; duration: 500; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
            }
            color: root.active ? Theme.accent
                 : hover.hovered ? Theme.bgHover : Theme.bgSel
            Behavior on color { ColorAnimation { duration: 150 } }

            Icon {
                anchors.centerIn: parent
                name: root.icon
                size: 16
                color: root.active ? Theme.accentText
                     : root.dimmed ? Theme.muted : Theme.fgSoft
            }
        }

        Label {
            text: root.title
            color: root.dimmed ? Theme.fgSoft : Theme.fg
            Layout.fillWidth: true
        }

        // Trailing info gives way to the hover action, so the row never shifts.
        Label {
            visible: text !== "" && !(root.actionIcon !== "" && hover.hovered)
            text: root.trailingText
            color: root.trailingColor
            px: Theme.textSmall
            Layout.rightMargin: 4
        }

        Icon {
            visible: root.trailingIcon !== "" && !(root.actionIcon !== "" && hover.hovered)
            name: root.trailingIcon
            size: 15
            color: root.trailingColor
            Layout.rightMargin: 4
        }

        Rectangle {
            visible: root.actionIcon !== "" && hover.hovered
            implicitWidth: 26
            implicitHeight: 26
            radius: Theme.radiusRow
            color: actHover.hovered ? Theme.bgHover : "transparent"
            Icon {
                anchors.centerIn: parent
                name: root.actionIcon
                size: 16
                color: actHover.hovered ? Theme.urgent : Theme.muted
            }
            HoverHandler { id: actHover }
            TapHandler { onTapped: root.actionClicked() }
        }
    }
}
