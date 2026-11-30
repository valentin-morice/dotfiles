import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Settings → Bluetooth:
//
//   [Bluetooth                               (toggle)]
//   [Discoverable as “thinkpad-z13”                   ]
//   My Devices
//   [WH-CH720N        Connected · 80%  [Disconnect] ⓘ]  ⓘ: name (editable),
//   [MX Keys           Not Connected      [Connect] ⓘ]     address, battery,
//   Nearby Devices                         Scanning…     trusted, Forget
//   [JBL Flip 6                                       ]  click = pair
//   Devices that ask for a PIN: pair them in bluetuith…
//
// While the pane is on screen the adapter scans and is discoverable, like
// macOS; leaving the pane stops both (discoverable only if we turned it on).
// Same limitation as the menu: no BlueZ pairing agent, so PIN/passkey devices
// pair through bluetuith.
ColumnLayout {
    id: root

    property bool active: false          // pane on screen: scan + discoverable
    spacing: 0

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false
    readonly property var devices: adapter?.devices.values ?? []

    readonly property var mine: devices
        .filter(d => d.paired || d.connected)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))

    readonly property var nearby: devices
        .filter(d => !d.paired && !d.connected && Devices.hasRealName(d))
        .sort((a, b) => a.name.localeCompare(b.name))

    property string expanded: ""         // address of the device showing details

    // pair → trust → connect, tracked here because the Nearby row is destroyed
    // the moment the device becomes paired (see BluetoothMenu).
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

    property bool madeDiscoverable: false
    function sync() {
        if (!adapter || !powered) { madeDiscoverable = false; return; }
        // Only flip on a real change: BlueZ warns when stopping a scan that
        // never started.
        if (adapter.discovering !== active) adapter.discovering = active;
        if (active && !adapter.discoverable) {
            adapter.discoverable = true;
            madeDiscoverable = true;
        } else if (!active && madeDiscoverable) {
            adapter.discoverable = false;
            madeDiscoverable = false;
        }
    }
    onActiveChanged: { sync(); if (!active) expanded = ""; }
    onPoweredChanged: sync()

    function status(d) {
        if (d.pairing) return "Pairing…";
        if (d.state === BluetoothDeviceState.Connecting) return "Connecting…";
        if (d.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…";
        if (!d.connected) return "Not Connected";
        const b = Devices.battery(d);
        return b ? `Connected · ${b}` : "Connected";
    }

    Label {
        text: "Bluetooth"
        color: Theme.fg
        px: Theme.textTitle
        font.weight: Font.Bold
        Layout.leftMargin: 4
        Layout.bottomMargin: 14
    }

    SettingsGroup {
        SettingsRow {
            icon: "bluetooth"
            title: "Bluetooth"
            active: root.powered
            Toggle {
                checked: root.powered
                busy: root.adapter?.state === BluetoothAdapterState.Enabling
                      || root.adapter?.state === BluetoothAdapterState.Disabling
                onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
            }
        }
        SettingsRow {
            visible: root.powered && (root.adapter?.discoverable ?? false)
            divider: true
            title: `Discoverable as “${root.adapter?.name ?? ""}”`
            dimmed: true
        }
    }

    EmptyState {
        visible: !root.adapter || root.adapter.state === BluetoothAdapterState.Blocked
        icon: "bluetooth_disabled"
        text: !root.adapter ? "No Bluetooth adapter" : "Blocked by rfkill"
    }

    Label {
        visible: root.mine.length > 0
        text: "My Devices"
        color: Theme.muted
        px: Theme.textSmall
        font.weight: Font.DemiBold
        Layout.leftMargin: 10
        Layout.topMargin: 22
        Layout.bottomMargin: 6
    }

    SettingsGroup {
        visible: root.mine.length > 0

        Repeater {
            model: ScriptModel { values: root.mine }
            delegate: ColumnLayout {
                id: dev
                required property BluetoothDevice modelData
                required property int index
                readonly property bool open: root.expanded === modelData.address

                Layout.fillWidth: true
                spacing: 0

                SettingsRow {
                    divider: dev.index > 0
                    icon: Devices.btIcon(dev.modelData)
                    title: dev.modelData.name
                    active: dev.modelData.connected
                    busy: Devices.btBusy(dev.modelData)
                    dimmed: !root.powered
                    trailingText: root.powered ? root.status(dev.modelData) : ""

                    DialogButton {
                        visible: root.powered
                        text: dev.modelData.connected ? "Disconnect" : "Connect"
                        busy: Devices.btBusy(dev.modelData)
                        onClicked: dev.modelData.connected ? dev.modelData.disconnect()
                                                           : dev.modelData.connect()
                    }
                    IconButton {
                        icon: dev.open ? "expand_less" : "info"
                        onClicked: root.expanded = dev.open ? "" : dev.modelData.address
                    }
                }

                // Details, inline under the device.
                SettingsRow {
                    visible: dev.open
                    divider: true
                    title: "Name"

                    Rectangle {
                        implicitWidth: 240
                        implicitHeight: 30
                        radius: Theme.radiusRow
                        color: Theme.bg
                        border.width: 1
                        border.color: nameField.activeFocus ? Theme.accent : Theme.borderSoft

                        TextInput {
                            id: nameField
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            text: dev.modelData.name
                            font.family: Theme.fontUi
                            font.pointSize: Theme.textBody * 0.75
                            color: Theme.fg
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentText
                            selectByMouse: true
                            clip: true

                            // Enter or clicking away renames (BlueZ Alias);
                            // Esc puts the current name back.
                            function save() {
                                const t = text.trim();
                                if (t !== "" && t !== dev.modelData.name) dev.modelData.name = t;
                                else text = dev.modelData.name;
                            }
                            onAccepted: { save(); focus = false; }
                            onEditingFinished: save()
                            Keys.onEscapePressed: { text = dev.modelData.name; focus = false; }
                        }
                    }
                }
                SettingsRow {
                    visible: dev.open
                    divider: true
                    title: "Address"
                    trailingText: dev.modelData.address
                    selectable: true
                }
                SettingsRow {
                    visible: dev.open && dev.modelData.batteryAvailable
                    divider: true
                    title: "Battery"
                    trailingText: `${Math.round(dev.modelData.battery * 100)}%`
                }
                SettingsRow {
                    visible: dev.open
                    divider: true
                    title: "Trusted (may reconnect on its own)"
                    Toggle {
                        checked: dev.modelData.trusted
                        onToggled: dev.modelData.trusted = !dev.modelData.trusted
                    }
                }
                SettingsRow {
                    visible: dev.open
                    divider: true
                    DialogButton {
                        text: "Forget This Device"
                        onClicked: { root.expanded = ""; dev.modelData.forget(); }
                    }
                }
            }
        }
    }

    RowLayout {
        visible: root.powered
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        Layout.topMargin: 22
        Layout.bottomMargin: 6

        Label {
            text: "Nearby Devices"
            color: Theme.muted
            px: Theme.textSmall
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        Label {
            visible: root.adapter?.discovering ?? false
            text: "Scanning…"
            color: Theme.mutedDim
            px: Theme.textSmall
        }
    }

    SettingsGroup {
        visible: root.powered && root.nearby.length > 0

        Repeater {
            model: ScriptModel { values: root.powered ? root.nearby : [] }
            delegate: SettingsRow {
                required property BluetoothDevice modelData
                required property int index

                divider: index > 0
                icon: Devices.btIcon(modelData)
                title: modelData.name
                busy: Devices.btBusy(modelData)
                trailingText: modelData.pairing ? "Pairing…" : ""
                clickable: !modelData.pairing
                onClicked: { root.pairing = modelData; modelData.pair(); }
            }
        }
    }

    Label {
        visible: root.powered && root.nearby.length === 0
        text: "Put a device in pairing mode to see it here."
        dim: true
        px: Theme.textSmall
        Layout.leftMargin: 10
    }

    LinkButton {
        text: "Devices that ask for a PIN: pair them in bluetuith…"
        Layout.leftMargin: 10
        Layout.topMargin: 18
        onClicked: Quickshell.execDetached(["ghostty", "--class=ghostty.netmenu", "-e", "bluetuith"])
    }
}
