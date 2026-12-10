pragma Singleton

// Screen recording state, for the bar's timer, the frame around what's being
// recorded (RecordFrame.qml) and the Video half of the screenshot UI
// (Screenshot.qml). The recorder itself is ~/.local/bin/screenrecord: it
// outlives a shell reload, and says when to re-read `screenrecord status`
// with bar-refresh 8.
//
//   begin(target)   the UI's shutter: the countdown if there is one, a beat
//                   for our own surfaces to leave the screen, then go()
//   stop()          ends the recording, or calls the countdown off

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/screenrecord"

    property bool recording: false
    property real started: 0            // ms
    property var frame: null            // { kind, out, x, y, w, h }: logical px, relative to the output
    property int count: 0               // seconds left of the countdown
    readonly property bool pending: count > 0 || settle.running

    signal go()                         // start recording now
    signal cancelled()

    // The Options card, remembered across restarts.
    property alias computer: opts.computer
    property alias mic: opts.mic
    property alias pointer: opts.pointer
    property alias timer: opts.timer
    readonly property string sound: computer ? (mic ? "both" : "computer") : mic ? "mic" : "none"

    property real now: 0
    readonly property string elapsed: {
        const s = Math.max(0, Math.floor((now - started) / 1000));
        const two = n => String(n).padStart(2, "0");
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return h > 0 ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`;
    }

    function begin(target) {
        frame = target;
        count = timer;
        if (count > 0) tick.restart(); else settle.restart();
    }

    function stop() {
        if (pending) {
            tick.stop();
            settle.stop();
            count = 0;
            frame = null;
            cancelled();
        } else {
            Quickshell.execDetached([bin, "stop"]);
        }
    }

    function refresh() { status.running = true; }

    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: if (--root.count <= 0) { stop(); settle.restart(); }
    }
    // The overlay / the countdown must be off the screen before the first
    // frame is taken.
    Timer {
        id: settle
        interval: 150
        onTriggered: { root.go(); check.restart(); }
    }
    // A recorder that never came up must not leave its frame behind.
    Timer { id: check; interval: 4000; onTriggered: root.refresh() }

    Timer {
        interval: 500
        repeat: true
        running: root.recording
        onTriggered: root.now = Date.now()
    }

    Process {
        id: status
        command: [root.bin, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = {};
                try { d = JSON.parse(text || "{}"); } catch (e) {}
                root.now = Date.now();
                root.started = d.started ?? 0;
                root.recording = !!d.started;
                if (root.recording) root.frame = d;
                else if (!root.pending) root.frame = null;
            }
        }
    }
    Connections {
        target: BarState
        function onRefresh(n) { if (n === 8) root.refresh(); }
    }
    Component.onCompleted: refresh()

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell-screenrecord.json"
        blockLoading: true
        printErrors: false
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: opts
            property bool computer: true
            property bool mic: false
            property bool pointer: true
            property int timer: 0
        }
    }
}
