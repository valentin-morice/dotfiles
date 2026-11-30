import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// "Join Other Network…": a network that doesn't broadcast its name. Name,
// security (None / Password: WPA/WPA2/WPA3 Personal, nmcli picks the key
// management) and password, then `nmcli device wifi connect … hidden yes`.
//
// Like PasswordDialog: stays up showing "Joining…" until nmcli returns; on
// failure shows its error and keeps the fields. A profile nmcli created for a
// failed attempt is deleted, so typos don't pile up as saved networks (one
// that already existed under that name is left alone).
Dialog {
    id: root

    property string iface: ""
    property var existing: []       // saved profile names before this attempt
    property bool joining: false
    property string error: ""
    readonly property bool secured: security.current === 1
    readonly property bool canJoin: !joining && ssid.text.trim() !== ""
                                    && (!secured || pass.text.length >= 8)

    icon: "wifi_find"
    title: "Find and join a Wi-Fi network"
    message: "Enter the name and security of the network."

    function ask(iface, existing) {
        root.iface = iface;
        root.existing = existing;
        error = "";
        joining = false;
        open = true;
        Qt.callLater(() => ssid.focusField());
    }

    function join() {
        if (!canJoin) return;
        error = "";
        joining = true;
        const args = ["nmcli", "--wait", "45", "device", "wifi", "connect", ssid.text.trim()];
        if (secured) args.push("password", pass.text);
        args.push("hidden", "yes");
        if (iface) args.push("ifname", iface);
        connect.command = args;
        connect.running = true;
    }

    function cancel() {
        if (joining) return;    // nmcli is mid-attempt; let it finish or fail
        open = false;
    }

    onDismissed: cancel()
    onHidden: if (!open) { ssid.text = ""; pass.text = ""; security.current = 1; error = ""; }

    Process {
        id: connect
        stderr: StdioCollector { id: connectErr }
        onExited: code => {
            root.joining = false;
            if (code === 0) { root.open = false; return; }
            const name = ssid.text.trim();
            root.error = connectErr.text.trim().split("\n").pop().replace(/^Error: /, "")
                         || "Couldn't join the network.";
            if (!root.existing.includes(name))
                Quickshell.execDetached(["nmcli", "connection", "delete", "id", name]);
            pass.selectAll();
            pass.focusField();
        }
    }

    TextField {
        id: ssid
        Layout.fillWidth: true
        Layout.topMargin: 16
        placeholder: "Network Name"
        readOnly: root.joining
        onEdited: root.error = ""
        onAccepted: if (root.secured) pass.focusField(); else root.join()
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 10
        Label {
            text: "Security"
            color: Theme.muted
            px: Theme.textSmall
            Layout.fillWidth: true
        }
        Segmented {
            id: security
            options: ["None", "Password"]
            current: 1
            onSelected: index => { current = index; root.error = ""; }
        }
    }

    TextField {
        id: pass
        visible: root.secured
        Layout.fillWidth: true
        Layout.topMargin: 10
        placeholder: "Password"
        password: true
        readOnly: root.joining
        onEdited: root.error = ""
        onAccepted: root.join()
    }

    // One line reserved for the error so the card never jumps.
    Label {
        Layout.fillWidth: true
        Layout.topMargin: 6
        text: root.error || " "
        color: Theme.urgent
        px: Theme.textSmall
        wrapMode: Text.Wrap
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 10
        spacing: 8

        DialogButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: "Cancel"
            enabled: !root.joining
            onClicked: root.cancel()
        }
        DialogButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: root.joining ? "Joining…" : "Join"
            primary: true
            enabled: root.canJoin
            busy: root.joining
            onClicked: root.join()
        }
    }
}
