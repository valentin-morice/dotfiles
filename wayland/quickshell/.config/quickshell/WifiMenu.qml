import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking

// Live Wi-Fi menu over NetworkManager, laid out like the macOS one:
//
//   Wi-Fi                        [toggle]
//   ─────────────────────────────────────
//   (●) home-5G                             ← connected: accent chip
//   Other Networks                      ›   ← collapsed unless nothing known is near
//   ─────────────────────────────────────
//   Wi-Fi Settings…                         ← nmtui in a floating terminal
//
// The list rescans and re-sorts in place while open (no fixed rescan_delay).
// Click: saved/open network → connect; secured new network → the password
// dialog (PasswordDialog.qml), which also opens when a saved network's
// password stops working. Hover the connected network to disconnect, a saved
// one to forget it.
Popup {
    id: root
    title: "Wi-Fi"
    footerText: "Wi-Fi Settings…"
    onFooterClicked: Quickshell.execDetached(["ghostty", "--class=ghostty.netmenu", "-e", "nmtui"])

    readonly property WifiDevice wifi:
        Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null

    // Strongest first, but the connected network and saved ones lead. Hidden
    // SSIDs (no name) can't be picked from a list anyway.
    readonly property var networks: (wifi?.networks.values ?? [])
        .filter(n => n.name !== "")
        .sort((a, b) => (b.connected - a.connected)
                     || (b.known - a.known)
                     || (b.signalStrength - a.signalStrength))

    readonly property var knownNets: networks.filter(n => n.known || n.connected)
    readonly property var otherNets: networks.filter(n => !n.known && !n.connected)

    // The shell's single password dialog (set in shell.qml).
    property PasswordDialog passwordDialog

    function strength(n) {
        const s = n.signalStrength > 1 ? n.signalStrength / 100 : n.signalStrength;
        return s > 0.75 ? "signal_wifi_4_bar" : s > 0.5 ? "network_wifi_3_bar"
             : s > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
    }

    function secured(n) {
        return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe;
    }

    // The saved network the user just clicked. Only ITS failure may open the
    // password dialog: NetworkManager also auto-connects to saved networks in
    // the background, and those failures must never pop a dialog unprompted.
    property WifiNetwork clicked: null

    function activate(n) {
        if (n.connected || n.state === ConnectionState.Connecting) return;
        if (n.known || !secured(n)) { clicked = n; n.connect(); return; }
        // New protected network: hand over to the dialog, like macOS.
        root.open = false;
        passwordDialog.ask(n);
    }

    onShown: if (wifi) wifi.scannerEnabled = true
    onHidden: { if (wifi) wifi.scannerEnabled = false; otherSection.expanded = false; }

    header: Toggle {
        checked: Networking.wifiEnabled
        onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
    }

    EmptyState {
        visible: !root.wifi || !Networking.wifiHardwareEnabled
        icon: "wifi_off"
        text: !root.wifi ? "No Wi-Fi device" : "Wi-Fi is blocked (rfkill)"
    }

    Label {
        visible: Networking.wifiEnabled && root.wifi !== null && root.networks.length === 0
        text: "Looking for networks…"
        dim: true
        font.pixelSize: Theme.textSmall
        Layout.leftMargin: 10
        Layout.preferredHeight: 32
    }

    Repeater {
        model: ScriptModel { values: Networking.wifiEnabled ? root.knownNets : [] }
        delegate: networkEntry
    }

    Disclosure {
        id: otherSection
        visible: Networking.wifiEnabled && root.otherNets.length > 0
        text: "Other Networks"
        Layout.topMargin: root.knownNets.length ? 4 : 0
        // Nothing saved in range → the other networks are the point; show them.
        Binding on expanded {
            when: root.open && root.knownNets.length === 0
            value: true
        }
    }

    Repeater {
        model: ScriptModel { values: Networking.wifiEnabled && otherSection.expanded ? root.otherNets : [] }
        delegate: networkEntry
    }

    Component {
        id: networkEntry

        MenuRow {
            id: entry
            required property WifiNetwork modelData

            // A saved network you clicked whose password no longer works
            // (changed on the router): close the menu and ask for the new one.
            // The dialog handles failures of its own Join attempts itself.
            Connections {
                target: entry.modelData
                function onConnectionFailed(reason) {
                    const n = entry.modelData;
                    if (root.clicked !== n) return;
                    root.clicked = null;
                    if (n.known && root.secured(n) && reason === ConnectionFailReason.NoSecrets
                        && !root.passwordDialog.open) {
                        root.open = false;
                        root.passwordDialog.ask(n, "The saved password didn't work.");
                    }
                }
                function onConnectedChanged() {
                    if (entry.modelData.connected && root.clicked === entry.modelData)
                        root.clicked = null;
                }
            }

            icon: root.strength(modelData)
            title: modelData.name
            active: modelData.connected
            busy: modelData.state === ConnectionState.Connecting
                  || modelData.state === ConnectionState.Disconnecting
            trailingIcon: root.secured(modelData) && !modelData.known ? "lock" : ""
            actionIcon: modelData.connected ? "link_off" : modelData.known ? "delete" : ""
            onClicked: root.activate(modelData)
            onActionClicked: modelData.connected ? modelData.disconnect() : modelData.forget()
        }
    }
}
