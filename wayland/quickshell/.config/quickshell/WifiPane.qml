import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// Settings → Wi-Fi:
//
//   [Wi-Fi                                   (toggle)]
//   [home-5G               Connected     [Details…]]   details: IP, router,
//                                                      DNS, security, signal,
//                                                      MAC, Disconnect / Forget
//   Known Networks
//   [home-5G                     Auto-Join (toggle) 🗑]  every saved profile,
//   [office            Not in range  Auto-Join (…) 🗑]  in range or not
//   Other Networks
//   [cafe-free                                    🔒]  click = join
//   Advanced settings in nmtui…
//
// Live state (in range, connected, signal) comes from Quickshell.Networking.
// What it doesn't expose comes from nmcli: saved profiles that are out of
// range, per-network auto-join, and the IP details. Profiles are matched to
// networks by name, which is the SSID unless the profile was renamed by hand.
ColumnLayout {
    id: root

    property bool active: false          // pane on screen: scan + refresh
    property PasswordDialog passwordDialog
    spacing: 0

    readonly property WifiDevice wifi:
        Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool on: Networking.wifiEnabled && wifi !== null
    readonly property var inRange: (wifi?.networks.values ?? []).filter(n => n.name !== "")
    readonly property WifiNetwork current: inRange.find(n => n.connected) ?? null
    readonly property var others: inRange
        .filter(n => !n.known && !n.connected)
        .sort((a, b) => b.signalStrength - a.signalStrength)
    readonly property int knownInRange: inRange.filter(n => n.known).length

    function net(name) { return root.inRange.find(n => n.name === name) ?? null; }

    // Saved Wi-Fi profiles from nmcli: [{name, uuid, autoconnect, last}].
    // Connected first, then the ones in range, then most recently used.
    property var saved: []
    readonly property var savedSorted: saved.slice().sort((a, b) => {
        const na = root.net(a.name), nb = root.net(b.name);
        return ((nb?.connected ?? false) - (na?.connected ?? false))
            || ((nb !== null) - (na !== null))
            || (b.last - a.last);
    })

    property var info: ({ ip: [], router: "", dns: [] })
    property bool detailsOpen: false

    // The fields of one `nmcli -t` line: split on ':', except escaped "\:"
    // (MAC addresses, SSIDs with colons); "\\" is a literal backslash.
    function fields(line) {
        const out = [];
        let cur = "";
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue; }
            if (c === ":") { out.push(cur); cur = ""; continue; }
            cur += c;
        }
        out.push(cur);
        return out;
    }

    function refresh() {
        if (!listSaved.running) listSaved.running = true;
        if (root.current && root.wifi && !details.running) details.running = true;
    }

    // Fire-and-forget nmcli change; the lists re-read when it exits.
    function nmcli(args) {
        nmcliAction.createObject(root, { command: ["nmcli"].concat(args) });
    }

    function join(n) {
        if (n.connected || n.state === ConnectionState.Connecting) return;
        if (n.known || !Devices.secured(n)) n.connect();
        else root.passwordDialog.ask(n);
    }

    onActiveChanged: {
        if (wifi) wifi.scannerEnabled = active;
        if (active) refresh();
        else detailsOpen = false;
    }
    onCurrentChanged: refresh()
    onKnownInRangeChanged: refresh()

    Component {
        id: nmcliAction
        Process {
            running: true
            onExited: (code) => {
                if (code !== 0) console.warn(`wifi settings: ${command.join(" ")} exited ${code}`);
                root.refresh();
                destroy();
            }
        }
    }

    Process {
        id: listSaved
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE,AUTOCONNECT,TIMESTAMP", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: root.saved = text.split("\n")
                .filter(l => l !== "")
                .map(l => root.fields(l))
                .filter(f => f[2] === "802-11-wireless")
                .map(f => ({ name: f[0], uuid: f[1], autoconnect: f[3] === "yes", last: Number(f[4]) || 0 }))
        }
    }

    Process {
        id: details
        command: ["nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS", "device", "show", root.wifi?.name ?? ""]
        stdout: StdioCollector {
            onStreamFinished: {
                const i = { ip: [], router: "", dns: [] };
                for (const line of text.split("\n")) {
                    const f = root.fields(line);
                    const k = f[0], v = f.slice(1).join(":");
                    if (!v) continue;
                    if (k.startsWith("IP4.ADDRESS")) i.ip.push(v.replace(/\/\d+$/, ""));
                    else if (k === "IP4.GATEWAY") i.router = v;
                    else if (k.startsWith("IP4.DNS")) i.dns.push(v);
                }
                root.info = i;
            }
        }
    }

    Label {
        text: "Wi-Fi"
        color: Theme.fg
        px: Theme.textTitle
        font.weight: Font.Bold
        Layout.leftMargin: 4
        Layout.bottomMargin: 14
    }

    SettingsGroup {
        SettingsRow {
            icon: "wifi"
            title: "Wi-Fi"
            active: Networking.wifiEnabled
            Toggle {
                checked: Networking.wifiEnabled
                onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
            }
        }

        SettingsRow {
            visible: root.on && root.current !== null
            divider: true
            icon: root.current ? Devices.wifiIcon(root.current) : "wifi"
            title: root.current?.name ?? ""
            active: true
            busy: root.current ? Devices.wifiBusy(root.current) : false
            trailingText: "Connected"
            DialogButton {
                text: root.detailsOpen ? "Hide Details" : "Details…"
                onClicked: {
                    root.detailsOpen = !root.detailsOpen;
                    if (root.detailsOpen) root.refresh();
                }
            }
        }

        Repeater {
            model: root.on && root.current && root.detailsOpen ? [
                ["IP Address", root.info.ip.join(", ")],
                ["Router", root.info.router],
                ["DNS Servers", root.info.dns.join(", ")],
                ["Security", Devices.securityName(root.current)],
                ["Signal", `${Devices.signalPercent(root.current)}%`],
                ["Hardware Address", root.wifi?.address ?? ""],
            ] : []
            delegate: SettingsRow {
                required property var modelData
                divider: true
                title: modelData[0]
                trailingText: modelData[1] || "—"
                selectable: true
            }
        }

        SettingsRow {
            visible: root.on && root.current !== null && root.detailsOpen
            divider: true
            DialogButton {
                text: "Forget This Network"
                onClicked: { root.detailsOpen = false; root.current.forget(); }
            }
            DialogButton {
                text: "Disconnect"
                onClicked: { root.detailsOpen = false; root.current.disconnect(); }
            }
        }
    }

    EmptyState {
        visible: !root.wifi || !Networking.wifiHardwareEnabled
        icon: "wifi_off"
        text: !root.wifi ? "No Wi-Fi device" : "Wi-Fi is blocked (rfkill)"
    }

    Label {
        visible: root.saved.length > 0
        text: "Known Networks"
        color: Theme.muted
        px: Theme.textSmall
        font.weight: Font.DemiBold
        Layout.leftMargin: 10
        Layout.topMargin: 22
        Layout.bottomMargin: 6
    }

    SettingsGroup {
        visible: root.saved.length > 0

        Repeater {
            model: ScriptModel { values: root.savedSorted }
            delegate: SettingsRow {
                id: knownRow
                required property var modelData
                required property int index
                readonly property WifiNetwork n: root.on ? root.net(modelData.name) : null

                divider: index > 0
                icon: n ? Devices.wifiIcon(n) : "wifi"
                title: modelData.name
                active: n?.connected ?? false
                busy: n ? Devices.wifiBusy(n) : false
                dimmed: n === null
                clickable: n !== null && !n.connected
                trailingText: n ? "" : "Not in range"
                onClicked: root.join(n)

                Label {
                    text: "Auto-Join"
                    color: Theme.muted
                    px: Theme.textSmall
                }
                Toggle {
                    checked: knownRow.modelData.autoconnect
                    onToggled: root.nmcli(["connection", "modify", "uuid", knownRow.modelData.uuid,
                                           "connection.autoconnect", checked ? "no" : "yes"])
                }
                IconButton {
                    icon: "delete"
                    danger: true
                    onClicked: root.nmcli(["connection", "delete", "uuid", knownRow.modelData.uuid])
                }
            }
        }
    }

    RowLayout {
        visible: root.on
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        Layout.topMargin: 22
        Layout.bottomMargin: 6

        Label {
            text: "Other Networks"
            color: Theme.muted
            px: Theme.textSmall
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        Label {
            visible: root.inRange.length === 0
            text: "Looking for networks…"
            color: Theme.mutedDim
            px: Theme.textSmall
        }
    }

    SettingsGroup {
        visible: root.on && root.others.length > 0

        Repeater {
            model: ScriptModel { values: root.on ? root.others : [] }
            delegate: SettingsRow {
                required property WifiNetwork modelData
                required property int index

                divider: index > 0
                icon: Devices.wifiIcon(modelData)
                title: modelData.name
                busy: Devices.wifiBusy(modelData)
                clickable: true
                onClicked: root.join(modelData)

                Icon {
                    visible: Devices.secured(modelData)
                    name: "lock"
                    size: 15
                    color: Theme.mutedDim
                }
            }
        }
    }

    LinkButton {
        text: "Advanced settings in nmtui…"
        Layout.leftMargin: 10
        Layout.topMargin: 18
        onClicked: Quickshell.execDetached(["ghostty", "--class=ghostty.netmenu", "-e", "nmtui"])
    }
}
