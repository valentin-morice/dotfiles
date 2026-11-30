import QtQuick
import QtQuick.Layouts

// Control Centre slider (macOS style): a tall rounded track, accent fill, the
// icon sitting inside on the left. Drag, click or scroll to set; the icon is
// its own button (e.g. mute). `value` is 0–1, owned by the caller: moved(v)
// reports the user's change, the caller applies it and feeds `value` back.
Item {
    id: root

    property string icon
    property real value: 0
    property bool dimmed: false          // e.g. muted: grey fill
    signal moved(real v)
    signal iconClicked()

    Layout.fillWidth: true
    implicitHeight: 28

    function setFromX(x) {
        root.moved(Math.max(0, Math.min(1, x / track.width)));
    }

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Theme.bgSel
        border.width: 1
        border.color: Theme.borderSoft
        clip: true

        Rectangle {
            // Never narrower than the round end, so the icon always sits on it.
            width: Math.max(track.height, track.width * root.value)
            height: parent.height
            radius: track.radius
            color: root.dimmed ? Theme.muted : Theme.accent
            Behavior on width { NumberAnimation { duration: 60 } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: m => root.setFromX(m.x)
            onPositionChanged: m => { if (pressed) root.setFromX(m.x); }
            onWheel: w => root.moved(Math.max(0, Math.min(1, root.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }

        Item {
            width: track.height
            height: track.height
            Icon {
                anchors.centerIn: parent
                name: root.icon
                size: 16
                color: Theme.accentText
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.iconClicked()
            }
        }
    }
}
