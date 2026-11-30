import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Live Bluetooth menu, laid out like the macOS Control Center one:
//
//   Bluetooth                    [toggle]
//   ─────────────────────────────────────
//   (●) WH-CH720N                    80%
//   Nearby Devices                      ›   ← collapsed; expanding it scans
//   ─────────────────────────────────────
//   Bluetooth Settings…                     ← bluetuith in a floating terminal
//
// Everything is a binding on BlueZ's D-Bus objects, so devices connect and
// report battery in place while the menu is open.
//
// Click: paired → connect / connected → disconnect / nearby → pair, trust,
// connect. Hover a paired device for the forget button. With the radio off,
// paired devices stay listed (greyed): clicking one turns Bluetooth on and
// connects it.
//
// Limitation: Quickshell registers no BlueZ pairing agent, so only "just works"
// pairing (headphones, speakers, mice) succeeds here. Devices that show or ask
// for a PIN (most keyboards) go through Bluetooth Settings… / rofi-bluetooth.
Popup {
    id: root
    title: "Bluetooth"
    footerText: "Bluetooth Settings…"
    onFooterClicked: Quickshell.execDetached(["ghostty", "--class=ghostty.netmenu", "-e", "bluetuith"])

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false
    readonly property var devices: adapter?.devices.values ?? []

    // BlueZ names a device with no advertised name after its address.
    function hasRealName(d) {
        return d.deviceName !== "" && !/^([0-9A-F]{2}[:-]){5}[0-9A-F]{2}$/i.test(d.name);
    }

    readonly property var known: devices
        .filter(d => d.paired || d.connected)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))

    readonly property var nearby: devices
        .filter(d => !d.paired && !d.connected && hasRealName(d))
        .sort((a, b) => a.name.localeCompare(b.name))

    // The device we're pair→trust→connect-ing. Tracked here, not in its row:
    // the row is destroyed the moment the device moves from Nearby to the
    // paired list, which is exactly when the follow-up has to run.
    property BluetoothDevice pairing: null

    Connections {
        target: root.pairing
        function onPairedChanged() {
            const d = root.pairing;
            if (!d?.paired) return;
            root.pairing = null;
            d.trusted = true;
            d.connect();
        }
    }

    // Device to connect once the radio finishes powering on.
    property BluetoothDevice afterPowerOn: null

    // BlueZ flips Powered before the controller is fully up; a Connect sent in
    // the same instant can fail with "not ready", so give it a beat.
    Timer {
        id: connectSoon
        interval: 400
        onTriggered: {
            root.afterPowerOn?.connect();
            root.afterPowerOn = null;
        }
    }

    function iconFor(d) {
        const i = d.icon ?? "";
        if (i.startsWith("audio-head")) return "headphones";
        if (i.startsWith("audio")) return "speaker";
        if (i === "input-mouse") return "mouse";
        if (i === "input-keyboard") return "keyboard";
        if (i === "input-gaming") return "sports_esports";
        if (i === "input-tablet") return "stylus";
        if (i.startsWith("phone")) return "smartphone";
        if (i === "computer") return "computer";
        return "bluetooth";
    }

    // Anything in flight (powering on to connect, pairing, (dis)connecting)
    // pulses the row's chip.
    function busy(d) {
        return root.afterPowerOn === d || d.pairing
            || d.state === BluetoothDeviceState.Connecting
            || d.state === BluetoothDeviceState.Disconnecting;
    }

    function battery(d) {
        return d.connected && d.batteryAvailable ? `${Math.round(d.battery * 100)}%` : "";
    }

    function activate(d) {
        if (!powered) {
            if (!adapter || adapter.state === BluetoothAdapterState.Blocked) return;
            afterPowerOn = d;
            adapter.enabled = true;
            return;
        }
        if (d.connected) d.disconnect();
        else if (d.paired) d.connect();
        else { root.pairing = d; d.pair(); }
    }

    // Scan only while "Nearby Devices" is expanded in an open menu.
    function syncScan() {
        if (!adapter || !powered) return;
        // Only flip on a real change: stopping a scan that never started makes
        // BlueZ answer "No discovery started" (logged as a warning).
        const want = root.open && nearbySection.expanded;
        if (adapter.discovering !== want) adapter.discovering = want;
    }
    onShown: syncScan()
    onHidden: { nearbySection.expanded = false; syncScan(); }  // a pair in flight still finishes
    onPoweredChanged: {
        syncScan();
        if (powered && afterPowerOn) connectSoon.restart();
    }

    header: Toggle {
        checked: root.powered
        busy: root.adapter?.state === BluetoothAdapterState.Enabling
              || root.adapter?.state === BluetoothAdapterState.Disabling
        onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
    }

    EmptyState {
        visible: !root.adapter || root.adapter.state === BluetoothAdapterState.Blocked
        icon: "bluetooth_disabled"
        text: !root.adapter ? "No Bluetooth adapter" : "Blocked by rfkill"
    }

    Repeater {
        model: ScriptModel { values: root.known }
        delegate: MenuRow {
            required property BluetoothDevice modelData
            icon: root.iconFor(modelData)
            title: modelData.name
            trailingText: root.battery(modelData)
            active: modelData.connected
            dimmed: !root.powered && root.afterPowerOn !== modelData
            busy: root.busy(modelData)
            actionIcon: root.powered ? "delete" : ""
            onClicked: root.activate(modelData)
            onActionClicked: modelData.forget()
        }
    }

    Disclosure {
        id: nearbySection
        visible: root.powered
        text: "Nearby Devices"
        note: expanded && root.adapter?.discovering ? "Scanning…" : ""
        Layout.topMargin: root.known.length ? 4 : 0
        onExpandedChanged: root.syncScan()
    }

    Repeater {
        model: ScriptModel { values: root.powered && nearbySection.expanded ? root.nearby : [] }
        delegate: MenuRow {
            required property BluetoothDevice modelData
            icon: root.iconFor(modelData)
            title: modelData.name
            busy: root.busy(modelData)
            onClicked: root.activate(modelData)
        }
    }

    Label {
        visible: root.powered && nearbySection.expanded && root.nearby.length === 0
        text: "Put a device in pairing mode to see it here"
        dim: true
        font.pixelSize: Theme.textSmall
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        Layout.topMargin: 2
        Layout.bottomMargin: 8
    }
}
