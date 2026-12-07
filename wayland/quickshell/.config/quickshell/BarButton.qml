import QtQuick
import Quickshell

// One menubar item: a Material icon and/or text, with the macOS rounded hover
// highlight. Clicks, right-clicks and the scroll wheel are signals; the bar
// wires them.
Item {
    id: root

    property string icon: ""
    property string text: ""
    property string image: ""           // tray icons
    property color color: Theme.fg
    property bool bold: false
    property bool dim: false            // "stale": information, not alarm
    property bool pulse: false          // something in flight (VPN connecting…)
    property bool active: false         // its menu is open: keep highlighted
    property int iconSize: 18
    property real textSize: Theme.textBody   // px; fractional allowed

    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal scrolled(bool up)

    implicitWidth: row.implicitWidth + 14
    implicitHeight: 24

    // Hover highlight. Fade its OPACITY, never its colour to "transparent":
    // Qt's "transparent" is transparent *black*, so a colour animation from
    // light grey to it passes through a darker grey — the grey flash on leave.
    Rectangle {
        anchors.fill: parent
        radius: 6
        color: mouse.pressed || root.active ? Theme.bgHover : Theme.bgSel
        opacity: mouse.pressed || root.active || mouse.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        opacity: root.dim ? 0.55 : 1

        Image {
            visible: root.image !== ""
            anchors.verticalCenter: parent.verticalCenter
            source: root.image
            width: 18
            height: 18
            sourceSize: Qt.size(36, 36)
            smooth: true
        }
        Icon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: root.iconSize
            color: root.color
        }
        Label {
            visible: root.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.color
            // pointSize because pixelSize is integer-only; 0.75 pt/px at 96 dpi.
            px: root.textSize
            font.weight: root.bold ? Font.Bold : Font.Medium
        }

        SequentialAnimation on opacity {
            running: root.pulse
            loops: Animation.Infinite
            onRunningChanged: if (!running) row.opacity = Qt.binding(() => root.dim ? 0.55 : 1)
            NumberAnimation { to: 0.5; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => {
            if (m.button === Qt.RightButton) root.rightClicked();
            else if (m.button === Qt.MiddleButton) root.middleClicked();
            else root.clicked();
        }
        onWheel: w => root.scrolled(w.angleDelta.y > 0)
    }
}
