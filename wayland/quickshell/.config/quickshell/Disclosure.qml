import QtQuick
import QtQuick.Layouts

// Collapsible section header ("Other Networks ›"), like macOS menus: the
// chevron turns down when expanded. The owner shows/hides its rows on `expanded`.
Rectangle {
    id: root
    property string text
    property string note: ""
    property bool expanded: false

    Layout.fillWidth: true
    implicitHeight: 32
    // Same gap below as the menu puts above (topMargin 4 after a group), so
    // the header sits centred between the two lists when expanded.
    Layout.bottomMargin: expanded ? 4 : 0
    radius: Theme.radiusRow
    color: hover.hovered ? Theme.bgSel : "transparent"

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: root.expanded = !root.expanded }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 6
        spacing: 6

        Label {
            text: root.text
            color: Theme.muted
            font.pixelSize: Theme.textSmall
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        Label {
            visible: text !== ""
            text: root.note
            color: Theme.mutedDim
            font.pixelSize: Theme.textSmall
        }
        Icon {
            name: "chevron_right"
            size: 18
            color: Theme.muted
            rotation: root.expanded ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
    }
}
