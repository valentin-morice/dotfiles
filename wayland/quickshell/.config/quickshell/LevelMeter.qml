import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// Live input level of one PipeWire node, as a thin track + fill: the meeting
// picker's selected mic, the mic menu's sources being listened to.
//
//   ▮▮▮▮▮▮▮▯▯▯▯▯▯▯▯▯▯▯
//
// Only reads the node while `running` (the menu is open). The peak monitor's
// own stream is "Peak detect", which Privacy.qml doesn't count as a listener,
// so watching the mic never lights the bar's mic indicator by itself.
Rectangle {
    id: root

    property PwNode node: null
    property bool running: true
    // Fill colour turns urgent while this holds. Callers narrow it: Bluetooth
    // mics are silent until call mode, a muted mic is silent on purpose.
    property bool warn: silent

    // PwNodePeakMonitor reports on PipeWire's CUBIC volume scale (what volume
    // sliders show), not linear amplitude: cube it back first. Read as linear,
    // the Z13 mic's -48 dB noise floor showed as -16 dB, a bar stuck at ~70%.
    readonly property real amplitude: Math.pow(meter.peak, 3)
    // -45 dB .. 0 dB → 0 .. 1: speech lands mid-bar, and room noise (the Ryzen
    // mic idles around -48 dB) reads as an empty bar, not a flicker.
    readonly property real level: amplitude > 0
        ? Math.max(0, Math.min(1, (20 * Math.log10(amplitude) + 45) / 45)) : 0

    // What's drawn: eased toward `level` every frame, quick up and slower
    // down (time constants in seconds). Peak readings arrive in steps every
    // few tens of ms; jumping to each one made the bar stutter.
    property real shown: 0
    readonly property real attack: 0.06
    readonly property real release: 0.35
    FrameAnimation {
        running: root.running && Math.abs(root.shown - root.level) > 0.002
        onTriggered: {
            const tau = root.level > root.shown ? root.attack : root.release;
            root.shown += (root.level - root.shown) * (1 - Math.exp(-frameTime / tau));
        }
    }

    // "No signal": nothing above -80 dB for 2.5s while running. Catches a
    // muted or dead mic (the ACP63 DMIC dropout) at a glance.
    property bool silent: false

    Layout.fillWidth: true
    implicitHeight: 4
    radius: 2
    color: Theme.bgSel

    PwObjectTracker { objects: root.node ? [root.node] : [] }
    PwNodePeakMonitor {
        id: meter
        node: root.node
        enabled: root.running && root.node !== null
    }

    function reset() {
        silent = false;
        if (!running) shown = 0;
        if (running && node) silence.restart(); else silence.stop();
    }
    onNodeChanged: reset()
    onRunningChanged: reset()
    Component.onCompleted: reset()

    Connections {
        target: meter
        function onPeakChanged() { if (root.amplitude > 1e-4) { root.silent = false; silence.restart(); } }
    }
    Timer {
        id: silence
        interval: 2500
        onTriggered: if (root.running) root.silent = true
    }

    Rectangle {
        width: parent.width * root.shown
        height: parent.height
        radius: parent.radius
        color: root.warn ? Theme.urgent : Theme.accent
    }
}
