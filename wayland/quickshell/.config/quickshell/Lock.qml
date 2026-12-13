import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pam

// The lock screen (ext-session-lock), in the shell's own components. Same
// layout the hyprlock screen had, which the greeter was designed to line up
// with: wallpaper blurred and dimmed, a large clock and the date, the password
// field 30px below the middle.
//
//   qs ipc call lock lock <grace-seconds> <wallpaper>   lock (wallpaper "" = plain)
//   qs ipc call lock isLocked      true once the compositor confirms the lock
//   qs ipc call lock abort         drop a lock request the compositor never confirmed
//   qs ipc call lock redraw        refresh the clock (idle.sh, on resume)
//
// Called through ~/.local/bin/lock, which never fails open: it only returns
// once isLocked is true, else it falls back to hyprlock, then swaylock.
//
// Safety:
// - The compositor keeps the session locked if this process dies; Hyprland's
//   misc:allow_session_lock_restore lets a restarted Quickshell take the lock
//   back. A marker file ($XDG_RUNTIME_DIR/qs-locked) records that we hold the
//   lock, so a restart (crash, service restart, config reload) re-locks at
//   once. Removed on unlock, and by `lock` when it falls back to hyprlock.
// - Grace (idle lock only): a key press in the first seconds unlocks without
//   a password. Any second lock() while locked (before-sleep after an idle
//   lock) ends the grace, so it can never survive a suspend.
// - Unlocking is only ever PAM success or the grace key; abort() refuses once
//   the lock is confirmed.
Scope {
    id: root

    readonly property bool locked: sessionLock.locked
    property string wallpaper: ""
    property string password: ""
    property string error: ""
    property bool busy: false           // PAM is checking
    property real graceUntil: 0         // ms since epoch; 0 = no grace
    property bool capsLock: false
    property date now: new Date()

    readonly property string marker: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-locked"

    function lock(grace, wall) {
        if (wall) wallpaper = wall;
        graceUntil = !sessionLock.locked && grace > 0 ? Date.now() + grace * 1000 : 0;
        if (!sessionLock.locked) { password = ""; error = ""; busy = false; }
        now = new Date();
        sessionLock.locked = true;
        capsProc.running = true;
        Quickshell.execDetached(["sh", "-c", 'umask 077; printf "%s\\n" "$1" > "$2"',
                                 "sh", wallpaper, marker]);
    }

    function unlock() {
        if (pam.active) pam.abort();
        sessionLock.locked = false;
        password = ""; error = ""; busy = false; graceUntil = 0;
        Quickshell.execDetached(["rm", "-f", marker]);
    }

    function submit() {
        if (busy || password === "") return;
        error = "";
        busy = true;
        pam.start();
    }

    WlSessionLock {
        id: sessionLock

        WlSessionLockSurface {
            id: surface
            color: Theme.bg

            // The field sits on the focused monitor (follows the pointer);
            // other screens show the clock only.
            readonly property bool active: Hyprland.focusedMonitor
                ? Hyprland.focusedMonitor.name === surface.screen?.name
                : surface.screen === Quickshell.screens[0]
            readonly property bool inGrace: root.graceUntil > 0

            function takeFocus() {
                if (!active) return;
                if (inGrace) graceKeys.forceActiveFocus();
                else field.focusField();
            }
            onActiveChanged: Qt.callLater(takeFocus)
            onInGraceChanged: Qt.callLater(takeFocus)
            Component.onCompleted: Qt.callLater(takeFocus)

            // hyprlock's blur_passes 2 / brightness 0.55; image and blur
            // overhang the window so the blur has no dark rim at the edges.
            Image {
                id: wall
                anchors.fill: parent
                anchors.margins: -64
                // Live theme wallpaper first: the one passed at lock time goes
                // stale when the theme flips under the lock (dawn/dusk on resume).
                readonly property string path: Theme.wallpaper || root.wallpaper
                source: path ? "file://" + path : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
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

            // Grace: any key unlocks (keys only, like hyprlock's
            // --grace-no-mouse). Holds focus until the grace runs out.
            Item {
                id: graceKeys
                anchors.fill: parent
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (Date.now() < root.graceUntil) root.unlock();
                }
            }

            Item {
                id: content
                anchors.fill: parent
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: Theme.enterMs; easing.type: Easing.OutCubic } }

                // Caps Lock isn't in Qt's key modifiers: ask Hyprland when it's
                // pressed (the key reaches here: the field doesn't take it).
                Keys.onReleased: event => { if (event.key === Qt.Key_CapsLock) capsProc.running = true; }
                Keys.onEscapePressed: { root.password = ""; root.error = ""; }

                Text {
                    id: clock
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -170
                    text: Qt.formatTime(root.now, "HH:mm")
                    font.family: Theme.fontDisplay
                    font.pixelSize: 128
                    font.weight: Font.DemiBold
                    color: Qt.rgba(1, 1, 1, 0.93)   // white on any wallpaper, either theme
                    renderType: Text.NativeRendering
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -75
                    text: Qt.formatDate(root.now, "dddd d MMMM")
                    font.family: Theme.fontUi
                    font.pixelSize: 27
                    color: Qt.rgba(1, 1, 1, 0.73)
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
                    border.color: field.error ? Theme.urgent
                                : root.capsLock ? Theme.secondary
                                : root.busy || field.field.activeFocus ? Theme.accent
                                : Theme.borderMed
                    visible: surface.active
                    password: true
                    placeholder: root.busy ? "Checking…" : surface.inGrace ? "Press any key" : "Password"
                    error: root.error !== ""
                    readOnly: root.busy || surface.inGrace
                    onEdited: { root.password = text; root.error = ""; }
                    onAccepted: root.submit()

                    // One password for every screen's field (cleared after a
                    // failure, carried over when the pointer moves screens).
                    Connections {
                        target: root
                        function onPasswordChanged() {
                            if (field.text !== root.password) field.text = root.password;
                        }
                    }
                }

                // Under the field, out of the layout: appearing moves nothing.
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: field.bottom
                    anchors.topMargin: 10
                    visible: surface.active
                    text: root.error !== "" ? root.error : root.capsLock ? "Caps Lock is on" : ""
                    px: Theme.textSmall
                    color: root.error !== "" ? Theme.urgent : Theme.secondary
                }
            }
        }
    }

    PamContext {
        id: pam
        // The stack hyprlock uses (its /etc/pam.d/hyprlock is `include login`):
        // pam_unix, with faillock's lockout after repeated failures.
        config: "login"
        onPamMessage: {
            if (responseRequired) respond(root.password);
            else if (messageIsError) root.error = message;
        }
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                root.unlock();
            } else {
                root.password = "";
                if (root.error === "") root.error = result === PamResult.MaxTries
                    ? "Too many attempts" : "Wrong password";
            }
        }
        onError: err => {
            root.busy = false;
            root.password = "";
            root.error = "Couldn't check the password";
            console.warn("lock: PAM error:", err);
        }
    }

    // Caps Lock state from Hyprland's main keyboard.
    Process {
        id: capsProc
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const kb = kbs.find(k => k.main) ?? kbs[0];
                    root.capsLock = kb?.capsLock ?? false;
                } catch (e) {}
            }
        }
    }

    // Clock: once a second while locked; redraw() also forces it (resume).
    Timer {
        running: root.locked
        interval: 1000
        repeat: true
        onTriggered: root.now = new Date()
    }
    // The grace window ends on its own.
    Timer {
        running: root.graceUntil > 0
        interval: Math.max(0, root.graceUntil - Date.now())
        onTriggered: root.graceUntil = 0
    }

    // We held the lock when this instance started (Quickshell crashed or was
    // restarted while locked): take it back straight away.
    FileView {
        path: root.marker
        printErrors: false
        onLoaded: if (!sessionLock.locked) root.lock(0, text().trim())
    }

    IpcHandler {
        target: "lock"
        function lock(grace: int, wallpaper: string): void { root.lock(grace, wallpaper) }
        function isLocked(): bool { return sessionLock.secure }
        function abort(): bool {
            if (sessionLock.secure) return false;
            root.unlock();
            return true;
        }
        function redraw(): void { root.now = new Date() }
    }
}
