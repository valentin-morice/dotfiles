import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Proton VPN menu, in the Bluetooth / Wi-Fi menus' style (it replaces the
// rofi-vpn picker as the bar item's and Control Centre tile's detail):
//
//   VPN                                  [toggle]   ← on: fastest P2P server
//   ──────────────────────────────────────────────
//   (●) France · FR#505               port 51234    ← while connected
//   [ Search countries…                         ]
//   (⚑) France                         connected
//   (⚑) Afghanistan                           AF
//   …                                                ← scrolls, 8 rows tall
//
// State is Vpn.qml. Countries are rofi-vpn's own list (`rofi-vpn --json`:
// every country with an online P2P server, the only ones that forward a port),
// read each time the menu opens. Picking one connects to its fastest P2P
// server, switching straight over when already connected; vpn-toggle does the
// work, so the lock, toasts and the pulsing bar icon behave as before.
//
// Keyboard: type to filter (the country code matches too, so "ch" finds
// Switzerland), Enter connects to the top match, Esc closes.
Popup {
    id: root
    title: "VPN"
    cardWidth: 340

    property var countries: []          // [{code, name}], A-Z
    property string query: ""
    property string target: ""          // country just picked: its row pulses

    // "FR#505" -> FR; a Secure Core "CH-FR#1" exits in its second country.
    readonly property string here: Vpn.server ? Vpn.server.split("#")[0].split("-").pop() : ""
    readonly property string hereName: (countries.find(c => c.code === here) ?? {}).name ?? here

    readonly property var shownCountries: {
        const q = query.trim().toLowerCase();
        const list = countries.filter(c => !q || c.name.toLowerCase().includes(q)
                                          || c.code.toLowerCase().startsWith(q));
        // The connected country first, the rest A-Z (as rofi-vpn gave them).
        return list.filter(c => c.code === here).concat(list.filter(c => c.code !== here));
    }

    onShown: {
        lister.running = true;
        Vpn.refresh();
        Qt.callLater(() => search.focusField());
    }
    onHidden: { query = ""; search.text = ""; target = ""; list.positionViewAtBeginning(); }

    // The pick has landed (or failed): stop pulsing its row.
    Connections {
        target: Vpn
        function onBusyChanged() { if (!Vpn.busy) root.target = ""; }
    }

    function pick(code) {
        target = code;
        Vpn.connect(code);
    }

    Process {
        id: lister
        command: [Vpn.bin + "rofi-vpn", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.countries = JSON.parse(text).countries ?? []; }
                catch (e) { console.warn("vpn: rofi-vpn --json: not JSON"); }
            }
        }
    }

    header: Toggle {
        visible: Vpn.available
        checked: Vpn.connected
        busy: Vpn.busy
        onToggled: Vpn.toggle()
    }

    EmptyState {
        visible: !Vpn.available
        icon: "vpn_key_off"
        text: "proton-vpn-cli isn't installed"
    }

    // Where we are: the server and forwarded port while connected, the
    // in-flight step while switching, the kill switch when it's blocking.
    MenuRow {
        visible: Vpn.available && (Vpn.connected || Vpn.busy || Vpn.blocked)
        interactive: false
        icon: Vpn.icon
        active: Vpn.connected
        busy: Vpn.busy
        title: Vpn.connected ? `${root.hereName} · ${Vpn.server}`
             : Vpn.blocked ? "Kill switch is blocking traffic"
             : Vpn.status
        trailingText: Vpn.connected && Vpn.port ? `port ${Vpn.port}` : ""
        trailingColor: Theme.mutedDim
    }

    TextField {
        id: search
        visible: Vpn.available && root.countries.length > 0
        placeholder: "Search countries"
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        onEdited: { root.query = text; list.positionViewAtBeginning(); }
        onAccepted: if (root.shownCountries.length) root.pick(root.shownCountries[0].code)
    }

    ListView {
        id: list
        visible: search.visible
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(1, Math.min(count, 8)) * 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { values: root.shownCountries }
        delegate: MenuRow {
            required property var modelData
            width: ListView.view.width
            icon: "flag"
            title: modelData.name
            active: modelData.code === root.here
            busy: modelData.code === root.target && Vpn.busy
            trailingText: modelData.code === root.here ? "connected" : modelData.code
            onClicked: root.pick(modelData.code)
        }
    }

    Label {
        visible: search.visible && root.shownCountries.length === 0
        text: `No country matches "${root.query}"`
        dim: true
        px: Theme.textSmall
        Layout.leftMargin: 10
        Layout.topMargin: 2
        Layout.bottomMargin: 8
    }

    Label {
        visible: Vpn.available && root.countries.length === 0 && !lister.running
        text: "Connect once (the toggle) to load Proton's server list"
        dim: true
        px: Theme.textSmall
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        Layout.topMargin: 2
        Layout.bottomMargin: 8
    }
}
