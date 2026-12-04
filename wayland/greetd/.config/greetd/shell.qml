// greetd greeter: avatar, name, password field, session + power row, in the
// shell's own look. install.sh copies this next to Theme/Label/Icon/TextField/
// IconButton (from ~/.config/quickshell), palette.json and the theme's
// wallpaper + ~/.face in /etc/greetd/quickshell, and fills in @USER@ / @SHELL@ /
// @WALLPAPER@ / @AVATAR@.
//
// Looks like the hyprlock screen (~/.config/theme/lock): wallpaper blurred and
// dimmed to 55%, translucent field; avatar + name where hyprlock has the clock.
//
// Runs under a bare Hyprland (/etc/greetd/hyprland.lua); when this exits,
// that Hyprland exits too and greetd starts the chosen session.
//
// Preview (no greetd socket): qs -p /etc/greetd/quickshell from a normal
// session draws it over everything; Esc quits, logging in does nothing.

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Greetd

ShellRoot {
    id: shell

    readonly property string user: "@USER@"
    readonly property string userShell: "@SHELL@"
    readonly property string wallpaper: "@WALLPAPER@"   // file name next to shell.qml, "" = none
    readonly property string avatar: "@AVATAR@"         // same; "" = initial on an accent circle

    // Launched through a login shell, as ly did (setup.sh), so /etc/profile
    // and ~/.zprofile still set up PATH and friends.
    readonly property var sessions: [
        { name: "Hyprland", desktop: "Hyprland", cmd: "start-hyprland" },
        { name: "Sway", desktop: "sway", cmd: "sway" },
    ]
    property int sessionIndex: 0
    readonly property var session: sessions[sessionIndex]

    property string password: ""
    property string error: ""
    property bool busy: false
    readonly property bool preview: !Greetd.available

    function login() {
        if (busy || password.length === 0) return;
        error = "";
        if (preview) {
            error = "Preview: greetd isn't running.";
            return;
        }
        busy = true;
        Greetd.createSession(user);
    }

    function fail(message) {
        busy = false;
        password = "";
        error = message;
    }

    Connections {
        target: Greetd

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired)
                Greetd.respond(shell.password);
            else if (error)
                shell.error = message;
        }

        function onReadyToLaunch() {
            // greetd joins this argv with spaces and runs it via /bin/sh -c,
            // so the -c script needs its own quotes: unquoted, zsh got just
            // "exec" as its script and the session ended in under a second.
            // Output goes to a file (as ly's session_log did): greetd leaves
            // it on tty1, which flashes up between greeter and session.
            Greetd.launch(
                [shell.userShell, "-l", "-c",
                 "'exec " + shell.session.cmd
                 + " >\"$HOME/.local/state/greetd-session.log\" 2>&1'"],
                ["XDG_SESSION_TYPE=wayland",
                 "XDG_CURRENT_DESKTOP=" + shell.session.desktop,
                 "XDG_SESSION_DESKTOP=" + shell.session.desktop],
                true);   // quit once greetd has it
        }

        function onAuthFailure(message) {
            shell.fail("Wrong password");
        }

        function onError(error) {
            if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
            shell.fail(error);
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property ShellScreen modelData
            screen: modelData

            // The login form sits on the focused monitor only (follows the
            // pointer); other screens show just the avatar and name.
            readonly property bool active: Hyprland.focusedMonitor
                ? Hyprland.focusedMonitor.name === modelData.name
                : modelData === Quickshell.screens[0]

            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "greeter"
            WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: Theme.bg

            onActiveChanged: if (active) Qt.callLater(() => field.focusField())
            Component.onCompleted: if (active) Qt.callLater(() => field.focusField())

            // Background: hyprlock's blur_passes 2 / brightness 0.55. Image and
            // blur overhang the window so the blur has no dark rim at the edges.
            Image {
                id: wall
                anchors.fill: parent
                anchors.margins: -64
                source: shell.wallpaper ? "file://" + Quickshell.shellPath(shell.wallpaper) : ""
                fillMode: Image.PreserveAspectCrop
                visible: false
            }
            MultiEffect {
                anchors.fill: wall
                source: wall
                visible: wall.status === Image.Ready
                blurEnabled: true
                blur: 0.7
                blurMax: 48
            }
            Rectangle {
                anchors.fill: parent
                visible: wall.status === Image.Ready
                color: "black"
                opacity: 0.45
            }

            Item {
                anchors.fill: parent

                // Unhandled keys from the field bubble up here.
                Keys.onEscapePressed: {
                    if (shell.preview) Qt.quit();
                    shell.password = "";
                    shell.error = "";
                }

                // Avatar + name sit where hyprlock has its clock + date; the
                // field is at hyprlock's spot (300x48, 30px below the middle),
                // so boot and lock still line up.
                Item {
                    id: avatar
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -150
                    width: 128
                    height: 128

                    Image {
                        id: face
                        anchors.fill: parent
                        source: shell.avatar ? "file://" + Quickshell.shellPath(shell.avatar) : ""
                        sourceSize: Qt.size(256, 256)
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        mipmap: true
                        visible: false
                    }
                    Rectangle {
                        id: faceMask
                        anchors.fill: parent
                        radius: width / 2
                        visible: false
                        layer.enabled: true
                        layer.smooth: true
                    }
                    MultiEffect {
                        anchors.fill: parent
                        source: face
                        visible: face.status === Image.Ready
                        maskEnabled: true
                        maskSource: faceMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0   // soft, antialiased circle edge
                    }

                    // No picture: initial on an accent circle.
                    Rectangle {
                        anchors.fill: parent
                        visible: face.status !== Image.Ready
                        radius: width / 2
                        color: Theme.accent
                        Text {
                            anchors.centerIn: parent
                            text: shell.user.charAt(0).toUpperCase()
                            font.family: Theme.fontDisplay
                            font.pixelSize: 56
                            font.weight: Font.DemiBold
                            color: Theme.accentText
                            renderType: Text.NativeRendering
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: avatar.bottom
                    anchors.topMargin: 16
                    text: shell.user
                    font.family: Theme.fontDisplay
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    color: Qt.rgba(1, 1, 1, 0.93)   // white on any wallpaper, either theme
                    renderType: Text.NativeRendering
                }

                TextField {
                    id: field
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 30
                    implicitWidth: 300
                    implicitHeight: 48
                    radius: Theme.radius
                    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.87)
                    visible: win.active
                    password: true
                    placeholder: shell.busy ? "Logging in…" : "Password"
                    error: shell.error !== ""
                    readOnly: shell.busy
                    onEdited: {
                        shell.password = text;
                        shell.error = "";
                    }
                    onAccepted: shell.login()

                    // One password for every screen's field: keep this one in
                    // step (cleared after a failure, carried over when the
                    // pointer moves screens).
                    Connections {
                        target: shell
                        function onPasswordChanged() {
                            if (field.text !== shell.password) field.text = shell.password;
                        }
                    }
                }

                // Under the field, out of the layout: appearing moves nothing.
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: field.bottom
                    anchors.topMargin: 10
                    visible: win.active
                    text: shell.error
                    px: Theme.textSmall
                    color: Theme.urgent
                }

                // Bottom row: session on the left, power on the right.
                RowLayout {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20 }
                    opacity: win.active ? 1 : 0
                    enabled: win.active
                    spacing: 4

                    Rectangle {
                        implicitWidth: sessionRow.implicitWidth + 20
                        implicitHeight: 28
                        radius: Theme.radiusRow
                        color: sessionArea.containsMouse ? Theme.bgHover : "transparent"

                        RowLayout {
                            id: sessionRow
                            anchors.centerIn: parent
                            spacing: 6
                            Icon { name: "desktop_windows"; size: 17; color: Qt.rgba(1, 1, 1, 0.73) }
                            Label { text: shell.session.name; px: Theme.textSmall; color: Qt.rgba(1, 1, 1, 0.73) }
                        }
                        MouseArea {
                            id: sessionArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: shell.sessionIndex = (shell.sessionIndex + 1) % shell.sessions.length
                        }
                    }

                    Item { Layout.fillWidth: true }

                    IconButton { icon: "bedtime"; onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
                    IconButton { icon: "restart_alt"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
                    IconButton { icon: "power_settings_new"; danger: true; onClicked: Quickshell.execDetached(["systemctl", "poweroff"]) }
                }
            }
        }
    }
}
