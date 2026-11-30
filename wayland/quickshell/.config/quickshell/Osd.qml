import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Volume / brightness / mic overlay (macOS Sonoma HUD style), replacing the
// progress-bar notifications. Driven by the key scripts in ~/.local/bin
// (volume-notify, brightness-notify, toggle-mic-mute) over IPC — keys only, so
// dragging a slider in pavucontrol doesn't flash it.
//
//   ( icon )  Sound                    45%
//   ━━━━━━━━━━━━━━━━━━━━━━──────────────────
//
// Sits where the menus open (under the bar's right end, same width), never
// takes clicks or focus, hides itself 1.5s after the last update.
PanelWindow {
    id: root

    property string kind: "volume"     // volume | brightness | mic
    property int level: 0              // 0–100
    property bool muted: false
    property bool open: false

    function show(k, lvl, m) {
        kind = k;
        level = Math.max(0, Math.min(100, lvl));
        muted = m;
        open = true;
        hideTimer.restart();
    }

    readonly property bool hasBar: kind !== "mic"

    readonly property string title:
        kind === "volume" ? "Sound" : kind === "brightness" ? "Display" : "Microphone"

    readonly property string value:
        kind === "mic" ? (muted ? "Muted" : "On")
      : kind === "volume" && muted ? "Muted"
      : `${level}%`

    readonly property string icon: {
        if (kind === "mic") return muted ? "mic_off" : "mic";
        if (kind === "brightness")
            return level >= 66 ? "brightness_high" : level >= 33 ? "brightness_medium" : "brightness_low";
        if (muted || level === 0) return "volume_off";
        return level >= 66 ? "volume_up" : level >= 33 ? "volume_down" : "volume_mute";
    }

    Timer { id: hideTimer; interval: 1500; onTriggered: root.open = false }

    // Same motion as Popup: fade + 8px slide, window mapped until fade-out ends.
    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 180 : 160
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
        }
    }

    visible: open || progress > 0
    screen: Compositor.focusedScreen
    color: "transparent"
    // A strip across the top, tall enough for the card + its shadow. The empty
    // mask makes the whole window click-through, so it never blocks the bar or
    // whatever is under it while showing.
    anchors { top: true; left: true; right: true }
    implicitHeight: Compositor.topInset + card.height + 32
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        opacity: root.progress
        transform: Translate { y: -8 * (1 - root.progress) }

        MultiEffect {
            source: card
            anchors.fill: card
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.45
            shadowBlur: 1.0
            shadowVerticalOffset: 6
            blurMax: 32
        }

        Rectangle {
            id: card
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Compositor.topInset   // under the bar, or 8px over fullscreen
            anchors.rightMargin: 8
            width: 320
            height: layout.implicitHeight + 2 * 12
            radius: Theme.radius
            color: Theme.bg
            border.width: 1
            border.color: Theme.borderSoft

            ColumnLayout {
                id: layout
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 14
                        // Accent = "on"; grey when muted.
                        color: root.muted ? Theme.bgSel : Theme.accent
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Icon {
                            anchors.centerIn: parent
                            name: root.icon
                            size: 16
                            color: root.muted ? Theme.muted : Theme.accentText
                        }
                    }

                    Label {
                        text: root.title
                        color: Theme.fg
                        font.weight: Font.Bold
                        Layout.fillWidth: true
                    }

                    Label {
                        text: root.value
                        color: Theme.muted
                        px: Theme.textSmall
                        Layout.rightMargin: 2
                    }
                }

                // Level bar: track + accent fill that glides to the new value.
                Rectangle {
                    visible: root.hasBar
                    Layout.fillWidth: true
                    Layout.bottomMargin: 2
                    implicitHeight: 6
                    radius: 3
                    color: Theme.bgHover

                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        width: parent.width * (root.kind === "volume" && root.muted ? 0 : root.level / 100)
                        color: Theme.accent
                        Behavior on width {
                            enabled: root.progress === 1
                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }
}
