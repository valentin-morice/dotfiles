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
// Click: saved/open network → connect; secured new network → inline password
// field; a failed connect (wrong/missing password) reopens that field. Hover
// the connected network to disconnect, a saved one to forget it.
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

    property string askingFor: ""       // SSID whose password field is open
    property string failedFor: ""       // SSID whose last attempt failed

    function strength(n) {
        const s = n.signalStrength > 1 ? n.signalStrength / 100 : n.signalStrength;
        return s > 0.75 ? "signal_wifi_4_bar" : s > 0.5 ? "network_wifi_3_bar"
             : s > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
    }

    function secured(n) {
        return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe;
    }

    // Rows are one line: the chip shows connected (fill) and in-flight (pulse),
    // the right edge shows a lock for a password-protected network, or a red
    // warning after a failed attempt.
    function trailingIcon(n) {
        if (root.failedFor === n.name) return "error";
        return secured(n) && !n.known ? "lock" : "";
    }

    function activate(n) {
        if (n.connected || n.state === ConnectionState.Connecting) return;
        failedFor = "";
        if (n.known || !secured(n)) { askingFor = ""; n.connect(); }
        else askingFor = (askingFor === n.name) ? "" : n.name;
    }

    onShown: if (wifi) wifi.scannerEnabled = true
    onHidden: { if (wifi) wifi.scannerEnabled = false; askingFor = ""; otherSection.expanded = false; }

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

        ColumnLayout {
            id: entry
            required property WifiNetwork modelData
            readonly property bool asking: root.askingFor === modelData.name
            Layout.fillWidth: true
            spacing: 6

            Connections {
                target: entry.modelData
                function onConnectionFailed(reason) {
                    root.failedFor = entry.modelData.name;
                    // Missing or rejected secrets: ask again instead of failing silently.
                    if (root.secured(entry.modelData)) root.askingFor = entry.modelData.name;
                }
                function onConnectedChanged() {
                    if (entry.modelData.connected && root.failedFor === entry.modelData.name)
                        root.failedFor = "";
                }
            }

            MenuRow {
                icon: root.strength(entry.modelData)
                title: entry.modelData.name
                active: entry.modelData.connected
                busy: entry.modelData.state === ConnectionState.Connecting
                      || entry.modelData.state === ConnectionState.Disconnecting
                actionIcon: entry.modelData.connected ? "link_off"
                          : entry.modelData.known ? "delete" : ""
                trailingIcon: root.trailingIcon(entry.modelData)
                trailingColor: root.failedFor === entry.modelData.name ? Theme.urgent : Theme.mutedDim
                onClicked: root.activate(entry.modelData)
                onActionClicked: entry.modelData.connected ? entry.modelData.disconnect()
                                                           : entry.modelData.forget()
            }

            Rectangle {
                visible: entry.asking
                Layout.fillWidth: true
                implicitHeight: 34
                Layout.leftMargin: 48     // under the network name: 10 inset + 28 chip + 10 gap
                Layout.rightMargin: 8
                Layout.bottomMargin: 6
                radius: Theme.radiusRow
                color: Theme.bgAlt
                border.width: 1
                border.color: psk.activeFocus ? Theme.accent : Theme.borderSoft

                TextInput {
                    id: psk
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.textBody
                    color: Theme.fg
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    clip: true

                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                    onAccepted: {
                        if (text.length === 0) return;
                        root.failedFor = "";
                        root.askingFor = "";
                        entry.modelData.connectWithPsk(text);
                        text = "";
                    }
                    Keys.onEscapePressed: event => { root.askingFor = ""; event.accepted = true; }

                    Label {
                        visible: psk.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Password, then Enter"
                        dim: true
                    }
                }
            }
        }
    }
}
