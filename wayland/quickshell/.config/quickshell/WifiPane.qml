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
//                                                      MAC; IPv4 + DNS editing
//                                                      (Automatic | Manual);
//                                                      Disconnect / Forget
//   Known Networks
//   [home-5G                     Auto-Join (toggle) 🗑]  every saved profile,
//   [office            Not in range  Auto-Join (…) 🗑]  in range or not
//   Other Networks
//   [cafe-free                                    🔒]  click = join
//   [Join Other Network…]                               hidden SSIDs
//   Advanced settings in nmtui…
//
// Live state (in range, connected, signal) comes from Quickshell.Networking.
// What it doesn't expose comes from nmcli: saved profiles that are out of
// range, per-network auto-join, the IP details and the IPv4/DNS settings of
// the active profile (edited with `nmcli connection modify`, applied live with
// `nmcli device reapply`). Profiles are matched to networks by name, which is
// the SSID unless the profile was renamed by hand.
ColumnLayout {
    id: root

    property bool active: false          // pane on screen: scan + refresh
    property PasswordDialog passwordDialog
    property HiddenNetworkDialog hiddenDialog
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

    property var info: ({ uuid: "", ip: [], router: "", dns: [] })
    property bool detailsOpen: false

    // IPv4 settings of the active profile as saved, and the edit in progress.
    property var conf: null           // {method, address, prefix, gateway, dns, ignoreAutoDns}
    property bool manual: false
    property string editAddress: ""
    property string editMask: ""
    property string editRouter: ""
    property string editDns: ""
    property string applyError: ""
    property bool applying: false

    readonly property bool dirty: conf !== null && (
        manual !== (conf.method === "manual")
        || (manual && (editAddress !== conf.address || editMask !== prefixToMask(conf.prefix)
                       || editRouter !== conf.gateway))
        || editDns !== (conf.ignoreAutoDns ? conf.dns.join(", ") : ""))

    readonly property var dnsList: editDns.split(/[\s,]+/).filter(x => x !== "")
    readonly property string validationError: {
        if (!dirty) return "";
        if (manual) {
            if (!isIp(editAddress)) return "Enter a valid IP address.";
            if (maskToPrefix(editMask) < 0) return "Enter a valid subnet mask (e.g. 255.255.255.0).";
            if (editRouter !== "" && !isIp(editRouter)) return "Enter a valid router address.";
        }
        if (dnsList.some(d => !isIp(d))) return "DNS servers must be IPv4 addresses.";
        return "";
    }

    function isIp(s) {
        const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(s.trim());
        return m !== null && m.slice(1).every(o => Number(o) <= 255);
    }

    function prefixToMask(p) {
        if (p === undefined || p === null || p === "" || p < 0 || p > 32) return "";
        const bits = p === 0 ? 0 : (0xffffffff << (32 - p)) >>> 0;
        return [24, 16, 8, 0].map(sh => (bits >>> sh) & 255).join(".");
    }

    // -1 unless a contiguous mask ("255.255.255.0"); also accepts "24" / "/24".
    function maskToPrefix(m) {
        const t = m.trim().replace(/^\//, "");
        if (/^\d{1,2}$/.test(t)) return Number(t) <= 32 ? Number(t) : -1;
        if (!isIp(t)) return -1;
        const n = t.split(".").reduce((acc, o) => ((acc << 8) | Number(o)) >>> 0, 0);
        const p = 32 - Math.log2((~n >>> 0) + 1);
        return Number.isInteger(p) ? p : -1;
    }

    function resetEdit() {
        applyError = "";
        if (!conf) return;
        manual = conf.method === "manual";
        editAddress = conf.address;
        editMask = prefixToMask(conf.prefix);
        editRouter = conf.gateway;
        editDns = conf.ignoreAutoDns ? conf.dns.join(", ") : "";
    }

    function applyIp() {
        if (!dirty || validationError || !info.uuid || applying) return;
        const args = ["connection", "modify", "uuid", info.uuid];
        if (manual) {
            args.push("ipv4.method", "manual",
                      "ipv4.addresses", `${editAddress.trim()}/${maskToPrefix(editMask)}`,
                      "ipv4.gateway", editRouter.trim());
        } else {
            args.push("ipv4.method", "auto", "ipv4.addresses", "", "ipv4.gateway", "");
        }
        // Manual DNS replaces what DHCP hands out; empty = back to DHCP's.
        args.push("ipv4.dns", dnsList.join(","),
                  "ipv4.ignore-auto-dns", dnsList.length ? "yes" : "no");
        applying = true;
        applyError = "";
        modify.command = ["nmcli"].concat(args);
        modify.running = true;
    }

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

    onDetailsOpenChanged: if (!detailsOpen) resetEdit()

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
        command: ["nmcli", "-t", "-f", "GENERAL.CON-UUID,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS",
                  "device", "show", root.wifi?.name ?? ""]
        stdout: StdioCollector {
            onStreamFinished: {
                const i = { uuid: "", ip: [], router: "", dns: [] };
                for (const line of text.split("\n")) {
                    const f = root.fields(line);
                    const k = f[0], v = f.slice(1).join(":");
                    if (!v) continue;
                    if (k === "GENERAL.CON-UUID") i.uuid = v;
                    else if (k.startsWith("IP4.ADDRESS")) i.ip.push(v.replace(/\/\d+$/, ""));
                    else if (k === "IP4.GATEWAY") i.router = v;
                    else if (k.startsWith("IP4.DNS")) i.dns.push(v);
                }
                root.info = i;
                if (i.uuid && !readConf.running) readConf.running = true;
            }
        }
    }

    // The active profile's saved IPv4 settings (what the editor edits).
    Process {
        id: readConf
        command: ["nmcli", "-t", "-f", "ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns",
                  "connection", "show", "uuid", root.info.uuid]
        stdout: StdioCollector {
            onStreamFinished: {
                const c = { method: "auto", address: "", prefix: "", gateway: "", dns: [], ignoreAutoDns: false };
                for (const line of text.split("\n")) {
                    const f = root.fields(line);
                    const k = f[0], v = f.slice(1).join(":");
                    if (k === "ipv4.method") c.method = v;
                    else if (k === "ipv4.addresses" && v) {
                        const [addr, pre] = v.split(",")[0].trim().split("/");
                        c.address = addr;
                        c.prefix = Number(pre);
                    }
                    else if (k === "ipv4.gateway") c.gateway = v;
                    else if (k === "ipv4.dns") c.dns = v.split(",").filter(x => x !== "");
                    else if (k === "ipv4.ignore-auto-dns") c.ignoreAutoDns = v === "yes";
                }
                const wasClean = !root.dirty;
                root.conf = c;
                // Don't clobber an edit in progress when the details refresh.
                if (wasClean) root.resetEdit();
            }
        }
    }

    // Save, then apply to the live connection without dropping it.
    Process {
        id: modify
        stderr: StdioCollector { id: modifyErr }
        onExited: code => {
            if (code !== 0) {
                root.applying = false;
                root.applyError = modifyErr.text.trim().replace(/^Error: /, "") || "Couldn't save the settings.";
                return;
            }
            reapply.command = ["nmcli", "device", "reapply", root.wifi?.name ?? ""];
            reapply.running = true;
        }
    }
    Process {
        id: reapply
        stderr: StdioCollector { id: reapplyErr }
        onExited: code => {
            root.applying = false;
            if (code !== 0)
                root.applyError = reapplyErr.text.trim().replace(/^Error: /, "")
                    || "Saved, but couldn't apply. Reconnect to use the new settings.";
            root.conf = null;
            root.refresh();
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
            visible: root.on && root.current !== null && root.detailsOpen && root.conf !== null
            divider: true
            title: "Configure IPv4"
            Segmented {
                options: ["Automatic", "Manual"]
                current: root.manual ? 1 : 0
                onSelected: index => {
                    root.manual = index === 1;
                    // Start manual from what DHCP gave us: usually what you want to pin.
                    if (root.manual && root.editAddress === "") {
                        root.editAddress = root.info.ip[0] ?? "";
                        root.editRouter = root.info.router;
                        if (root.editMask === "") root.editMask = "255.255.255.0";
                    }
                }
            }
        }

        Repeater {
            model: root.on && root.current && root.detailsOpen && root.conf && root.manual ? [
                { label: "IP Address", key: "editAddress", hint: "192.168.1.50" },
                { label: "Subnet Mask", key: "editMask", hint: "255.255.255.0" },
                { label: "Router", key: "editRouter", hint: "192.168.1.1" },
            ] : []
            delegate: SettingsRow {
                required property var modelData
                divider: true
                title: modelData.label
                TextField {
                    implicitWidth: 220
                    implicitHeight: 30
                    monospace: true
                    placeholder: modelData.hint
                    text: root[modelData.key]
                    onEdited: root[modelData.key] = text
                    onAccepted: root.applyIp()
                }
            }
        }

        SettingsRow {
            visible: root.on && root.current !== null && root.detailsOpen && root.conf !== null
            divider: true
            title: "DNS Servers"
            TextField {
                implicitWidth: 220
                implicitHeight: 30
                monospace: true
                placeholder: "Automatic"
                text: root.editDns
                onEdited: root.editDns = text
                onAccepted: root.applyIp()
            }
        }

        SettingsRow {
            visible: root.on && root.current !== null && root.detailsOpen && (root.dirty || root.applyError !== "")
            divider: true
            Label {
                text: root.validationError || root.applyError
                color: Theme.urgent
                px: Theme.textSmall
                elide: Text.ElideRight
                Layout.maximumWidth: 280
            }
            DialogButton {
                text: "Revert"
                enabled: root.dirty && !root.applying
                onClicked: root.resetEdit()
            }
            DialogButton {
                text: root.applying ? "Applying…" : "Apply"
                primary: true
                busy: root.applying
                enabled: root.dirty && !root.validationError && !root.applying
                onClicked: root.applyIp()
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

    DialogButton {
        visible: root.on
        text: "Join Other Network…"
        Layout.topMargin: 10
        onClicked: root.hiddenDialog?.ask(root.wifi?.name ?? "", root.saved.map(s => s.name))
    }

    LinkButton {
        text: "Advanced settings in nmtui…"
        Layout.leftMargin: 10
        Layout.topMargin: 18
        onClicked: Quickshell.execDetached(["ghostty", "--class=ghostty.netmenu", "-e", "nmtui"])
    }
}
