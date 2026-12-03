import QtQuick
import Quickshell
import Quickshell.Wayland

// "Which screen is this?" for SharePicker.qml: while the pointer is over a
// screen tile, the real monitor shows its name in an accent pill, top-left.
// One per screen (shell.qml's Variants). Click-through (empty input mask) and
// corner-only, so it never hides the picker when the hovered screen is the
// one the picker is on.
PanelWindow {
    id: root
    required property ShellScreen modelData
    property SharePicker picker

    screen: modelData
    visible: (picker?.open ?? false) && picker.hoverScreen === modelData.name
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-share-identify"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    // Fade in (and the label drops 6px into place) each time it appears.
    property real shown: 0
    onVisibleChanged: if (visible) { shown = 0; fadeIn.restart(); }
    NumberAnimation {
        id: fadeIn
        target: root; property: "shown"
        from: 0; to: 1
        duration: 180; easing.type: Easing.OutCubic
    }

    Rectangle {
        opacity: root.shown
        transform: Translate { y: -6 * (1 - root.shown) }
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 24
        implicitWidth: label.implicitWidth + 32
        implicitHeight: label.implicitHeight + 18
        radius: Theme.radius
        color: Theme.accent
        Label {
            id: label
            anchors.centerIn: parent
            text: root.picker?.screenLabel(root.modelData.name, root.modelData) ?? root.modelData.name
            color: Theme.accentText
            px: 20
            font.weight: Font.DemiBold
        }
    }
}
