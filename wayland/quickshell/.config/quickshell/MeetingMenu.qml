import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Meeting recorder picker, shown before a recording starts (the Control
// Centre's meeting button, $mod+Shift+m):
//
//   Record Meeting
//   ─────────────────────────────────────
//   (●) Digital Microphone                 ← your side ("Me", left channel)
//   ( ) WH-CH720N              call mode
//       ▮▮▮▮▮▮▮▯▯▯▯▯▯▯▯▯▯▯                 ← live level of the selected mic
//   Call Audio       Default (WH-CH720N) › ← collapsed: what you hear ("Them")
//                         [Start Recording]
//
// While a recording runs, activate() stops it straight away instead: stopping
// never needs a choice. Everything about the sources comes from
// `meeting-record --list` (pactl): it drops ports with nothing plugged in and
// picks the preselection (last pick > config MIC_SOURCE > default source), so
// the bash fallback and this menu agree. Start passes --mic/--call, and
// meeting-record remembers them once the recorder is actually up.
Popup {
    id: root
    title: "Record Meeting"

    signal openRequested()      // the shell closes the other menus, then opens us

    property string bin: Quickshell.env("HOME") + "/.local/bin/meeting-record"

    property var mics: []           // [{name, label, bt}]
    property var outputs: []        // [{name, sink, label}]
    property string defaultOutput: ""
    property string mic: ""
    property string call: "@DEFAULT_MONITOR@"
    property bool loaded: false

    readonly property var micEntry: mics.find(m => m.name === mic) ?? null
    readonly property string callLabel: call === "@DEFAULT_MONITOR@"
        ? (defaultOutput ? `Default (${defaultOutput})` : "Default output")
        : (outputs.find(o => o.name === call)?.label ?? call)

    // Bar click / keybind: stop a running recording, else open the picker.
    function activate() {
        if (!recCheck.running) recCheck.running = true;
    }

    function start() {
        if (!mic) return;
        Quickshell.execDetached(["setsid", "-f", bin, "--mic", mic, "--call", call]);
        open = false;
    }

    Process {
        id: recCheck
        command: [root.bin, "--is-recording"]
        onExited: code => {
            if (code === 0) Quickshell.execDetached(["setsid", "-f", root.bin]);
            else root.openRequested();
        }
    }

    Process {
        id: lister
        command: [root.bin, "--list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.mics = d.mics ?? [];
                    root.outputs = d.outputs ?? [];
                    root.defaultOutput = d.defaultOutput ?? "";
                    root.mic = d.mic ?? "";
                    root.call = d.call ?? "@DEFAULT_MONITOR@";
                } catch (e) {
                    console.warn("meeting: --list: not JSON:", text);
                    root.mics = [];
                }
                root.loaded = true;
            }
        }
    }

    // Re-read on every open: headsets come and go between meetings.
    onShown: { loaded = false; lister.running = true; }
    onHidden: callSection.expanded = false

    // --- live level of the selected mic --------------------------------------
    // Only while the menu is open. For a Bluetooth headset this may be the
    // thing that flips it to call mode (WirePlumber switches on any capture
    // link), which is what recording from it does anyway.
    readonly property PwNode micNode: Pipewire.nodes.values.find(n => n.name === root.mic) ?? null
    PwObjectTracker { objects: root.micNode ? [root.micNode] : [] }
    PwNodePeakMonitor {
        id: meter
        node: root.micNode
        enabled: root.open && root.micNode !== null
    }

    // -60 dB .. 0 dB → 0 .. 1, so speech lands mid-bar instead of hugging zero.
    readonly property real level: meter.peak > 0
        ? Math.max(0, Math.min(1, (20 * Math.log10(meter.peak) + 60) / 60)) : 0

    // "No signal": nothing above -80 dB for 2.5s. Catches a muted or absent
    // mic before the meeting rather than after. Not for Bluetooth: its mic is
    // silent until the headset has switched to call mode.
    property bool silent: false
    onMicChanged: { silent = false; if (open) silence.restart(); }
    Connections {
        target: meter
        function onPeakChanged() { if (meter.peak > 1e-4) { root.silent = false; silence.restart(); } }
    }
    Timer {
        id: silence
        interval: 2500
        onTriggered: if (root.open) root.silent = true
    }
    onOpenChanged: {
        silent = false;
        if (open) silence.restart(); else silence.stop();
    }

    // --- body ------------------------------------------------------------------
    // Return starts from anywhere in the card; Esc (the Popup's) closes.
    Item {
        focus: true
        implicitHeight: 0
        Keys.onReturnPressed: root.start()
        Keys.onEnterPressed: root.start()
    }

    EmptyState {
        visible: root.loaded && root.mics.length === 0
        icon: "mic_off"
        text: "No microphone found"
    }

    Repeater {
        model: ScriptModel { values: root.mics }
        delegate: MenuRow {
            required property var modelData
            icon: modelData.bt ? "headset_mic" : "mic"
            title: modelData.label
            active: modelData.name === root.mic
            trailingText: modelData.bt ? "call mode" : ""
            onClicked: root.mic = modelData.name
        }
    }

    // Level meter + its one-line status.
    ColumnLayout {
        visible: root.micEntry !== null
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        Layout.topMargin: 6
        Layout.bottomMargin: 4
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: Theme.bgSel
            Rectangle {
                width: parent.width * root.level
                height: parent.height
                radius: 2
                color: root.silent && !root.micEntry?.bt ? Theme.urgent : Theme.accent
                Behavior on width { NumberAnimation { duration: 80 } }
            }
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            px: Theme.textSmall
            color: root.silent && !root.micEntry?.bt ? Theme.urgent : Theme.mutedDim
            text: root.micEntry?.bt
                ? "Recording switches the headset to call mode (lower quality audio)."
                : root.silent ? "No signal: check mute, or reboot if the mic died."
                : "Speak to check the level."
        }
    }

    Disclosure {
        id: callSection
        visible: root.loaded
        text: "Call Audio"
        note: expanded ? "" : root.callLabel
        Layout.topMargin: 4
    }

    MenuRow {
        visible: callSection.expanded
        icon: "volume_up"
        title: root.defaultOutput ? `Default (${root.defaultOutput})` : "Default output"
        active: root.call === "@DEFAULT_MONITOR@"
        onClicked: root.call = "@DEFAULT_MONITOR@"
    }
    Repeater {
        model: ScriptModel { values: callSection.expanded ? root.outputs : [] }
        delegate: MenuRow {
            required property var modelData
            icon: modelData.name.startsWith("bluez_") ? "headphones" : "speaker"
            title: modelData.label
            active: modelData.name === root.call
            onClicked: root.call = modelData.name
        }
    }

    RowLayout {
        visible: root.loaded
        Layout.fillWidth: true
        Layout.topMargin: 8
        Layout.bottomMargin: 4
        Layout.rightMargin: 4
        Item { Layout.fillWidth: true }
        DialogButton {
            text: "Start Recording"
            primary: true
            enabled: root.mic !== ""
            onClicked: root.start()
        }
    }
}
