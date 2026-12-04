import QtQuick

// Segmented control ("Automatic | Manual"), macOS style: a sunken track with
// a raised thumb that slides to the selected segment. `current` is the
// selected index; selecting emits selected(index). The owner sets `current`
// (same pattern as Toggle).
//
// Even 3px inset all round, equal-width segments (sized to the longest
// label), and one font weight for every label: switching never shifts text.
// Given a width (Layout.fillWidth), the segments share it equally instead.
Rectangle {
    id: root
    property var options: []
    property int current: 0
    signal selected(int index)

    readonly property int inset: 3
    readonly property real naturalSegWidth: {
        let w = 64;
        for (let i = 0; i < measure.count; i++)
            w = Math.max(w, measure.itemAt(i)?.implicitWidth ?? 0);
        return Math.ceil(w + 28);
    }
    // = naturalSegWidth unless something sets the width.
    readonly property real segWidth: options.length > 0
        ? (width - 2 * inset) / options.length : naturalSegWidth

    implicitWidth: options.length * naturalSegWidth + 2 * inset
    implicitHeight: 30
    radius: Theme.radiusRow
    color: Theme.bgSel

    // Label widths, for segWidth (never shown).
    Repeater {
        id: measure
        model: root.options
        delegate: Label {
            required property string modelData
            visible: false
            text: modelData
            px: Theme.textSmall
            font.weight: Font.Medium
        }
    }

    // The raised thumb, sliding under the labels.
    Rectangle {
        x: root.inset + root.current * root.segWidth
        y: root.inset
        width: root.segWidth
        height: root.height - 2 * root.inset
        radius: root.radius - root.inset
        color: Theme.bg
        border.width: 1
        border.color: Theme.borderSoft
        visible: root.options.length > 0
        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }

    Row {
        x: root.inset
        y: root.inset
        spacing: 0

        Repeater {
            model: root.options
            delegate: Item {
                id: seg
                required property string modelData
                required property int index
                readonly property bool on: root.current === index

                width: root.segWidth
                height: root.height - 2 * root.inset

                Label {
                    anchors.centerIn: parent
                    text: seg.modelData
                    px: Theme.textSmall
                    font.weight: Font.Medium
                    color: seg.on ? Theme.fg : area.containsMouse ? Theme.fgSoft : Theme.muted
                    Behavior on color { ColorAnimation { duration: 150 } }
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
