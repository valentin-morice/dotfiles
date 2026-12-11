import QtQuick
import Quickshell

// Who's using the microphone, or watching the screen (Privacy.qml): one menu
// for each of the bar's two indicators.
//
//   Microphone                Screen Sharing
//   ──────────────────        ──────────────────
//   (mic)  Vesktop            (▭)  Firefox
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
}
