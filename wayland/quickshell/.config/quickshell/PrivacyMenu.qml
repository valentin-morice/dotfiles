import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// Who's using the microphone, or watching the screen (Privacy.qml): one menu
// for each of the bar's two indicators.
//
//   Microphone                Screen Sharing
//   ──────────────────        ──────────────────
//   (mic)  Vesktop            (▭)  Firefox
//   ▮▮▮▮▮▯▯▯▯▯▯▯▯▯▯▯▯▯  ← live level: is it hearing you?
//   ──────────────────
//   Mute Microphone
//
// Closes by itself once nothing is.
Popup {
    id: root

    required property string kind       // mic | screen
    readonly property bool isMic: kind === "mic"
    readonly property bool inUse: isMic ? Privacy.mic : Privacy.screen

    title: isMic ? "Microphone" : "Screen Sharing"
    footerText: !isMic ? "" : Privacy.muted ? "Unmute Microphone" : "Mute Microphone"
    onFooterClicked: Privacy.toggleMute()
    onInUseChanged: if (!inUse) open = false

    Repeater {
        model: ScriptModel { values: root.isMic ? Privacy.micApps : Privacy.screenApps }
        delegate: MenuRow {
            required property string modelData
            interactive: false
            icon: !root.isMic ? "screen_share" : Privacy.muted ? "mic_off" : "mic"
            title: modelData || "Unknown app"
            trailingText: root.isMic && Privacy.muted ? "Muted" : ""
        }
    }

    // Live level of each mic being listened to (LevelMeter.qml), so you can
    // see it's picking you up. Usually one; with several, each gets its name.
    // A muted mic reads flat on purpose, so only an unmuted one warns.
    Repeater {
        model: ScriptModel { values: root.isMic ? Privacy.sources : [] }
        delegate: ColumnLayout {
            id: source
            required property PwNode modelData
            readonly property bool muted: modelData.audio?.muted ?? false
            readonly property bool silent: meter.silent && !muted

            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 6
            Layout.bottomMargin: 4
            spacing: 6

            Label {
                visible: Privacy.sources.length > 1
                Layout.fillWidth: true
                elide: Text.ElideRight
                px: Theme.textSmall
                color: Theme.mutedDim
                text: source.modelData.description || source.modelData.name
            }
            LevelMeter {
                id: meter
                node: source.modelData
                running: root.open
                warn: source.silent
            }
            Label {
                visible: source.silent
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                px: Theme.textSmall
                color: Theme.urgent
                text: "No signal: check mute, or reboot if the mic died."
            }
        }
    }
}
