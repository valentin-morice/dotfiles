import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import Quickshell.Wayland

// "The Wi-Fi network … requires a password" — a small centred dialog, like
// macOS, instead of a field squeezed into the menu.
//
// ask(network) opens it. Join keeps it up showing "Joining…" until
// NetworkManager reports connected (closes) or failed (shows the error, keeps
// the text so a typo can be fixed). Enter = Join, Esc / click outside = Cancel.
//
// Failure is detected from the network's STATE (connecting → disconnected
// without connecting), not only Quickshell's connectionFailed signal: that
// signal covers a few reasons only, and e.g. NetworkManager's "ssid-not-found"
// (network too weak) never fired it, leaving the dialog on "Joining…" forever.
// A 45s timeout backs both up.
PanelWindow {
    id: root

    property WifiNetwork network: null
    property bool open: false
    property bool joining: false
    property string error: ""
    property bool wasKnown: false       // had a saved profile before this dialog
    property bool sawConnecting: false  // this join attempt reached "connecting"

    // WPA/WPA2/WPA3 personal passphrases are 8–63 characters; anything shorter
    // can't succeed, so Join stays disabled rather than failing slowly.
    readonly property int minLength: needsWpaLength ? 8 : 1
    readonly property bool needsWpaLength: network !== null
        && [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae]
            .includes(network.security)
    readonly property bool canJoin: !joining && field.text.length >= minLength

    function ask(n, message) {
        if (network !== n) field.text = "";
        network = n;
        wasKnown = n.known;
        error = message ?? "";
        joining = false;
        open = true;
        Qt.callLater(() => field.forceActiveFocus());
    }

    function join() {
        if (!canJoin) return;
        error = "";
        joining = true;
        sawConnecting = false;
        joinTimeout.restart();
        network.connectWithPsk(field.text);
    }

    function fail(message) {
        if (!joining) return;
        joining = false;
        joinTimeout.stop();
        error = message;
        // NetworkManager saved a profile for this attempt (connection-add-
        // activate). Like macOS, only keep networks that actually joined:
        // drop it, or every typo leaves a broken saved network behind.
        if (!wasKnown && network?.known) network.forget();
        field.selectAll();
        field.forceActiveFocus();
    }

    function cancel() {
        open = false;
        joining = false;
        joinTimeout.stop();
    }

    Timer {
        id: joinTimeout
        interval: 45000
        onTriggered: root.fail("Couldn't join. Check the password and try again.")
    }

    function securityName(n) {
        switch (n?.security) {
        case WifiSecurityType.Sae: return "WPA3";
        case WifiSecurityType.Wpa2Psk: return "WPA2";
        case WifiSecurityType.WpaPsk: return "WPA";
        default: return "";
        }
    }

    Connections {
        target: root.network
        function onConnectionFailed(reason) {
            root.fail(reason === ConnectionFailReason.NoSecrets
                      || reason === ConnectionFailReason.WifiClientFailed
                      || reason === ConnectionFailReason.WifiAuthTimeout
                ? "Incorrect password. Try again."
                : "Couldn't join. Check the password and try again.");
        }
        function onStateChanged() {
            if (!root.joining) return;
            const st = root.network.state;
            if (st === ConnectionState.Connecting) root.sawConnecting = true;
            else if (st === ConnectionState.Disconnected && root.sawConnecting)
                root.fail("Couldn't join. Check the password and try again.");
        }
        function onConnectedChanged() {
            if (root.network.connected) {
                root.joining = false;
                joinTimeout.stop();
                root.cancel();
            }
        }
    }

    // Same motion language as Popup: one progress value, window mapped until
    // the fade-out ends. A dialog scales in slightly instead of sliding.
    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 180 : 120
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
        }
    }
    onProgressChanged: if (progress === 0 && !open) { field.text = ""; error = ""; network = null; }

    visible: open || progress > 0
    screen: Compositor.focusedScreen
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-dialog"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
        opacity: root.progress
        // Geometric outside-click check (see Popup.qml for why not routing).
        TapHandler {
            onTapped: eventPoint => {
                if (!card.contains(card.mapFromItem(backdrop, eventPoint.position))) root.cancel();
            }
        }
    }

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.cancel()

        Item {
            anchors.fill: parent
            opacity: root.progress
            scale: 0.96 + 0.04 * root.progress

            MultiEffect {
                source: card
                anchors.fill: card
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.5
                shadowBlur: 1.0
                shadowVerticalOffset: 8
                blurMax: 40
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 340
                height: layout.implicitHeight + 2 * 20
                radius: Theme.radius + 2
                color: Theme.bg
                border.width: 1
                border.color: Theme.borderSoft

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: layout
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 0

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 44
                        implicitHeight: 44
                        radius: 22
                        color: Theme.accent
                        Icon {
                            anchors.centerIn: parent
                            name: "wifi_password"
                            size: 24
                            color: Theme.accentText
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: 12
                        horizontalAlignment: Text.AlignHCenter
                        text: `Enter the password for “${root.network?.name ?? ""}”`
                        color: Theme.fg
                        font.weight: Font.Bold
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: root.securityName(root.network)
                            ? `This network is protected with ${root.securityName(root.network)}.`
                            : "This network is password protected."
                        color: Theme.muted
                        font.pixelSize: Theme.textSmall
                    }

                    // Password field with a show/hide eye.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 16
                        implicitHeight: 34
                        radius: Theme.radiusRow
                        color: Theme.bgAlt
                        border.width: 1
                        border.color: root.error ? Theme.urgent
                                    : field.activeFocus ? Theme.accent : Theme.borderSoft
                        opacity: root.joining ? 0.6 : 1

                        TextInput {
                            id: field
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 36
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: eye.revealed ? TextInput.Normal : TextInput.Password
                            readOnly: root.joining
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.textBody
                            color: Theme.fg
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentText
                            clip: true
                            onAccepted: root.join()
                            onTextEdited: root.error = ""

                            Label {
                                visible: field.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Password"
                                dim: true
                            }
                        }

                        Item {
                            id: eye
                            property bool revealed: false
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            height: parent.height
                            Icon {
                                anchors.centerIn: parent
                                name: eye.revealed ? "visibility_off" : "visibility"
                                size: 17
                                color: eyeHover.hovered ? Theme.fgSoft : Theme.muted
                            }
                            HoverHandler { id: eyeHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: eye.revealed = !eye.revealed }
                        }
                    }

                    // One line reserved for the error so the card never jumps.
                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        text: root.error || " "
                        color: Theme.urgent
                        font.pixelSize: Theme.textSmall
                    }

                    // Two equal buttons across the full width (macOS style):
                    // fillWidth + the same preferredWidth splits it 50/50.
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        spacing: 8

                        DialogButton {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            text: "Cancel"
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
            }
        }
    }
}
