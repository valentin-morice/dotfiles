import QtQuick

// Dialog push button. `primary` = the default action (accent fill).
Rectangle {
    id: root
    property string text
    property bool primary: false
    property bool busy: false
    signal clicked()

    implicitWidth: Math.max(84, content.implicitWidth + 28)
    implicitHeight: 32
    radius: Theme.radiusRow
    color: primary ? Theme.accent : (hover.hovered && enabled ? Theme.bgHover : Theme.bgSel)
    opacity: enabled || busy ? 1 : 0.45
    Behavior on opacity { NumberAnimation { duration: 120 } }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 6

        // Spinner while busy: a rotating Material "progress_activity" arc.
        Icon {
            visible: root.busy
            anchors.verticalCenter: parent.verticalCenter
            name: "progress_activity"
            size: 16
            color: root.primary ? Theme.accentText : Theme.fg
            RotationAnimator on rotation {
                running: root.busy
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
            }
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.primary ? Theme.accentText : Theme.fg
            font.weight: Font.Medium
        }
    }

    // A subtle lift on hover for the primary button (its fill can't change).
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "#ffffff"
        opacity: root.primary && hover.hovered && root.enabled ? 0.08 : 0
    }

    HoverHandler {
        id: hover
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
    // MouseArea (not TapHandler): accepts the press, so a button inside a
    // clickable card doesn't also trigger the card.
    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        onClicked: root.clicked()
    }
}
