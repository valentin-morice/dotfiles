import QtQuick

// One icon of the screenshot UI's panel (ScreenshotLayer.qml): no box of its
// own, only a fill while it's `selected` and a lighter one on hover. `tip` is
// its name, shown above the panel after a moment's hover.
Item {
    id: root
    property string icon
    property string tip
    property bool selected: false
    signal clicked()

    implicitWidth: 44
    implicitHeight: 44
    opacity: enabled ? 1 : 0.35

    // Fades its opacity, not its colour (BarButton.qml says why).
    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusRow + 2
        color: root.selected ? Theme.bgHover : Theme.bgSel
        opacity: root.selected || area.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
    }
    Icon {
        anchors.centerIn: parent
        name: root.icon
        size: 22
        color: root.selected || area.containsMouse ? Theme.fg : Theme.muted
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
        onContainsMouseChanged: {
            tipBox.up = false;
            if (containsMouse) tipDelay.restart(); else tipDelay.stop();
        }
    }
    Timer { id: tipDelay; interval: 400; onTriggered: tipBox.up = true }

    Rectangle {
        id: tipBox
        property bool up: false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.top
        anchors.bottomMargin: 18
        visible: opacity > 0
        opacity: up && root.tip !== "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
        implicitWidth: tipLabel.implicitWidth + 16
        implicitHeight: tipLabel.implicitHeight + 8
        radius: 6
        color: Theme.bg
        border.width: 1
        border.color: Theme.borderSoft
        Label {
            id: tipLabel
            anchors.centerIn: parent
            text: root.tip
            color: Theme.fg
            px: Theme.textSmall
        }
    }
}
