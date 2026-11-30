import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Bluetooth pairing prompts. Runs qs-bt-agent (btagent/main.go), the BlueZ
// pairing agent, and answers its requests (JSON lines over its stdin/stdout;
// the protocol is documented there):
//
//   confirm            "Pair with “Pixel 8”?"  shows the code both sides display
//   enter-passkey      6-digit code shown on the device
//   enter-pin          legacy PIN (often 0000)
//   display            "Type 123456 on “MX Keys”, then Enter": digits light up
//                      as they're typed; closes when pairing ends
//   authorize          an incoming pairing request
//   authorize-service  an untrusted device connecting a profile
//
// Requests queue if a second one arrives while one is up. The agent is
// restarted if it exits; if the binary isn't built (btagent/build), only
// "just works" devices pair, as before.
Dialog {
    id: root

    property var req: null          // the request on screen
    property var queue: []
    readonly property string kind: req?.kind ?? ""
    readonly property string name: req?.name ?? ""
    readonly property bool needsField: kind === "enter-pin" || kind === "enter-passkey"
    readonly property bool canPair: kind === "enter-passkey" ? /^\d{6}$/.test(field.text)
                                  : kind === "enter-pin" ? field.text.length >= 1 && field.text.length <= 16
                                  : true

    // The device being displayed-to, to close the code once pairing ends.
    readonly property BluetoothDevice device:
        req ? Bluetooth.devices.values.find(d => d.dbusPath === req.device) ?? null : null

    icon: kind === "authorize-service" ? "bluetooth_connected" : "bluetooth"
    title: {
        switch (kind) {
        case "confirm": return `Pair with “${name}”?`;
        case "enter-passkey": return `Enter the code shown on “${name}”`;
        case "enter-pin": return `Enter the PIN for “${name}”`;
        case "display": return `Type this code on “${name}”`;
        case "authorize": return `“${name}” wants to pair`;
        case "authorize-service": return `Allow “${name}” to connect?`;
        default: return "";
        }
    }
    message: {
        switch (kind) {
        case "confirm": return "Make sure it shows the same code.";
        case "enter-passkey": return "Type the 6-digit code it displays.";
        case "enter-pin": return "Usually printed in its manual. Many devices use 0000.";
        case "display": return "Then press Enter on it.";
        case "authorize": return "Pair only if you started this from the device.";
        case "authorize-service": return `It wants to use ${req?.service ?? "a Bluetooth service"}.`;
        default: return "";
        }
    }

    function handle(line) {
        let ev;
        try { ev = JSON.parse(line); } catch (e) { console.warn(`btagent: bad line ${line}`); return; }
        switch (ev.kind) {
        case "ready":
            console.info("btagent: registered as the BlueZ pairing agent");
            return;
        case "cancel":
            // BlueZ gave up on the request on screen (timeout, device left).
            next();
            return;
        case "display":
            // Repeated with a growing `entered` count as keys are typed.
            if (req?.kind === "display" && req.device === ev.device) { req = ev; return; }
            break;
        }
        if (req) queue = queue.concat([ev]);
        else show(ev);
    }

    function show(ev) {
        req = ev;
        field.text = "";
        open = true;
        if (needsField) Qt.callLater(() => field.focusField());
    }

    function next() {
        if (queue.length) {
            const [first, ...rest] = queue;
            queue = rest;
            show(first);
        } else {
            open = false;
        }
    }

    function answer(ok) {
        if (!req) return;
        if (req.id) {
            const r = { id: req.id, ok: ok };
            if (ok && needsField) r.value = field.text;
            agent.write(JSON.stringify(r) + "\n");
        } else if (!ok && kind === "display") {
            // Nothing to reply to; stop the pairing itself.
            device?.cancelPair();
        }
        next();
    }

    onDismissed: answer(false)
    onHidden: if (!open) { req = null; field.text = ""; }

    // Close the code display once pairing finishes either way.
    Connections {
        target: root.kind === "display" ? root.device : null
        function onPairingChanged() { if (!root.device.pairing) root.next(); }
        function onPairedChanged() { if (root.device.paired) root.next(); }
    }

    Process {
        id: agent
        command: [Quickshell.env("HOME") + "/.local/bin/qs-bt-agent"]
        running: true
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.handle(line) }
        onExited: code => {
            console.warn(`btagent: exited (${code}); restarting in ${restart.interval / 1000}s`);
            root.queue = [];
            if (root.req?.id) root.open = false;
            restart.start();
        }
    }
    // Backs off to a minute so a broken build doesn't spin.
    Timer {
        id: restart
        interval: 2000
        onTriggered: {
            agent.running = true;
            interval = Math.min(interval * 2, 60000);
        }
    }

    // The code, big: for "display" its digits light up as they're typed.
    Row {
        visible: root.kind === "confirm" || root.kind === "display"
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 16
        spacing: 6

        Repeater {
            model: (root.req?.code ?? "").split("")
            delegate: Text {
                required property string modelData
                required property int index
                text: modelData
                font.family: Theme.fontMono
                font.pixelSize: 28
                font.weight: Font.DemiBold
                color: root.kind === "display" && root.req?.entered !== undefined
                       && index >= root.req.entered ? Theme.mutedDim : Theme.fg
                Behavior on color { ColorAnimation { duration: 120 } }
            }
        }
    }

    TextField {
        id: field
        visible: root.needsField
        Layout.fillWidth: true
        Layout.topMargin: 16
        monospace: root.kind === "enter-passkey"
        placeholder: root.kind === "enter-passkey" ? "123456" : "PIN"
        field.maximumLength: root.kind === "enter-passkey" ? 6 : 16
        field.validator: RegularExpressionValidator {
            regularExpression: root.kind === "enter-passkey" ? /\d{0,6}/ : /.{0,16}/
        }
        onAccepted: if (root.canPair) root.answer(true)
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 20
        spacing: 8

        DialogButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: root.kind === "authorize-service" || root.kind === "authorize" ? "Decline" : "Cancel"
            onClicked: root.answer(false)
        }
        DialogButton {
            visible: root.kind !== "display"
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: root.kind === "authorize-service" ? "Allow" : "Pair"
            primary: true
            enabled: root.canPair
            onClicked: root.answer(true)
        }
    }
}
