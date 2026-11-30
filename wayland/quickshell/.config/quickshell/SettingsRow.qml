import QtQuick
import QtQuick.Layouts

// One line of a SettingsGroup: optional icon chip (MenuRow's: accent fill when
// connected, a pulse while busy), the title, quiet trailing text, then any
// trailing controls (the default property: toggles, buttons).
//
// `clickable` adds the hover fill and emits clicked(). That's a MouseArea under
// the controls, not a TapHandler: buttons and toggles accept the press, so
// clicking one never also clicks the row. `divider` draws the hairline above
// the row, starting at the title like macOS.
Rectangle {
    id: root

    property string icon: ""
    property string title
    property bool active: false
    property bool busy: false
    property bool dimmed: false
    property bool clickable: false
    property bool divider: false
    property string trailingText: ""
    property bool selectable: false    // trailing text can be selected (addresses)
    default property alias trailing: trail.data
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 44
    radius: Theme.radiusRow
    color: clickable && area.containsMouse ? Theme.bgSel : "transparent"

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.clickable
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Rectangle {
        visible: root.divider
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.icon !== "" ? 48 : 10
        anchors.rightMargin: 10
        height: 1
        color: Theme.border
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        Rectangle {
            id: chip
            visible: root.icon !== ""
            implicitWidth: 28
            implicitHeight: 28
            radius: width / 2
            color: root.active ? Theme.accent : Theme.bgSel
            Behavior on color { ColorAnimation { duration: 150 } }

            SequentialAnimation on opacity {
                running: root.busy
                loops: Animation.Infinite
                onRunningChanged: if (!running) chip.opacity = 1
                NumberAnimation { to: 0.35; duration: 500; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
            }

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
            color: root.dimmed ? Theme.muted : Theme.fg
            Layout.fillWidth: true
        }

        Label {
            visible: !root.selectable && text !== ""
            text: root.trailingText
            color: Theme.muted
        }

        TextEdit {
            visible: root.selectable && text !== ""
            text: root.trailingText
            readOnly: true
            selectByMouse: true
            font.family: Theme.fontUi
            font.pointSize: Theme.textBody * 0.75
            font.features: ({ "tnum": 1 })
            color: Theme.muted
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentText
            horizontalAlignment: TextEdit.AlignRight
        }

        RowLayout {
            id: trail
            spacing: 8
        }
    }
}
