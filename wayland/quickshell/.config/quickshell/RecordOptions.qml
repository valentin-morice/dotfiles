import QtQuick
import QtQuick.Layouts

// The Options card of the screenshot UI's Video mode (ScreenshotLayer.qml):
// what goes in the recording. The values live in Recorder, which keeps them.
Rectangle {
    id: root

    readonly property var timers: [0, 3, 10]

    implicitWidth: 300
    implicitHeight: column.implicitHeight + 12
    radius: Theme.radius + 4
    color: Theme.bg
    border.width: 1
    border.color: Theme.borderSoft

    MouseArea { anchors.fill: parent }   // not a drag surface

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 6
        spacing: 0

        SettingsRow {
            title: "Computer sound"
            Toggle { checked: Recorder.computer; onToggled: Recorder.computer = !Recorder.computer }
        }
        SettingsRow {
            title: "Microphone"
            Toggle { checked: Recorder.mic; onToggled: Recorder.mic = !Recorder.mic }
        }
        SettingsRow {
            title: "Show pointer"
            Toggle { checked: Recorder.pointer; onToggled: Recorder.pointer = !Recorder.pointer }
        }
        SettingsRow {
            title: "Timer"
            Segmented {
                Layout.preferredWidth: 180
                options: ["None", "3 s", "10 s"]
                current: Math.max(0, root.timers.indexOf(Recorder.timer))
                onSelected: i => Recorder.timer = root.timers[i]
            }
        }
    }
}
