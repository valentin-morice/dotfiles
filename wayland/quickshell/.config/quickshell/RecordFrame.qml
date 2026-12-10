import QtQuick
import Quickshell
import Quickshell.Wayland

// A thin frame around the area being recorded, and the countdown before it
// starts. One per screen (shell.qml's Variants), click-through. The frame
// keeps 1px clear of the area, so it never ends up in the video; a whole
// screen gets none.
PanelWindow {
    id: root
    required property ShellScreen modelData

    readonly property var f: Recorder.frame?.out === modelData.name ? Recorder.frame : null

    screen: modelData
    visible: f !== null && (f.kind !== "screen" || Recorder.count > 0)
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-record-frame"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    // White with a dark edge, so it shows on anything.
    Repeater {
        model: root.f !== null && root.f.kind !== "screen"
            ? [{ gap: 4, line: 1, color: Qt.rgba(0, 0, 0, 0.5) }, { gap: 3, line: 2, color: "white" }] : []
        delegate: Rectangle {
            required property var modelData
            x: (root.f?.x ?? 0) - modelData.gap
            y: (root.f?.y ?? 0) - modelData.gap
            width: (root.f?.w ?? 0) + 2 * modelData.gap
            height: (root.f?.h ?? 0) + 2 * modelData.gap
            color: "transparent"
            border.width: modelData.line
            border.color: modelData.color
        }
    }

    Rectangle {
        visible: Recorder.count > 0 && root.f !== null
        x: (root.f?.x ?? 0) + (root.f?.w ?? 0) / 2 - width / 2
        y: (root.f?.y ?? 0) + (root.f?.h ?? 0) / 2 - height / 2
        width: 96; height: 96; radius: 48
        color: Theme.bg
        border.width: 1
        border.color: Theme.borderSoft
        Label {
            anchors.centerIn: parent
            text: Recorder.count
            color: Theme.fg
            px: 44
            font.weight: Font.DemiBold
        }
    }
}
