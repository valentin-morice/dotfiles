import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.SystemTray
import Quickshell.Wayland

// The menubar, macOS style, one per screen. Replaces waybar once switched on
// (BarState; `qs ipc call bar enable|disable`).
//
//   [1][2]  Ghostty                   tray  ● ✉ ☕ ✱ 📶 🔋  ⚙  Mon 30 Nov  13:44
//
// Left: this output's workspaces (waybar-style blocks) and the focused app's
// name. Right: the tray, then what signals something and only while it does
// (an app using the mic or sharing the screen, screen recording, a meeting
// being recorded, DND, mail, keeping awake, VPN),
// Bluetooth and Wi-Fi with their menus, battery, the Control Centre (⚙: keep
// awake, the meeting recorder, the power menu, VPN, night light, power
// profile, volume, brightness and media live there), and
// the date/time (click: the notification centre). Items read Quickshell
// services or the shell's singletons (Mail, Vpn, Recorder, Privacy); meeting recording
// still runs its waybar script on signal (ScriptButton).
PanelWindow {
    id: bar

    required property ShellScreen modelData
    property string openMenu: ""        // highlights the item whose menu is open
    property SystemTrayItem openTrayItem: null   // same, for a tray item's menu
    signal menuRequested(string name)
    signal trayMenuRequested(SystemTrayItem item, real x)   // x: the icon's left edge

    screen: modelData
    visible: BarState.enabled
    color: "transparent"
    anchors { top: true; left: true; right: true }
    implicitHeight: 32
    exclusionMode: ExclusionMode.Normal
    // 38 = 32 + 6: sway's `gaps top -6` (tuned for waybar's 40px window) eats
    // 6px of whatever is reserved, so this leaves windows exactly 10px under
    // the bar, the same gap as on the other sides. sway config untouched, so
    // the waybar fallback still lands where it always did.
    exclusiveZone: 38
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "qs-bar"

    function sh(cmd) { Quickshell.execDetached(["sh", "-c", cmd]); }

    Rectangle {
        id: barRect
        width: parent.width
        height: 32
        color: Theme.bg

        // No shadow: like macOS, the bar is a surface attached to the edge,
        // not a floating card. One hairline in the cards' border colour gives
        // a crisp edge in both themes.
        Rectangle {
            z: 1                        // over the workspace blocks too
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.borderSoft
        }

        // ---- left: workspaces + focused app ---------------------------------
        // Workspaces: an exact copy of waybar's blocks (waybar.style.css.tmpl):
        // flat, full bar height, square, flush against each other and the
        // screen edge, 11px padding, JetBrainsMono Nerd Font Mono 14px/600.
        // Fills: bg_section · hover bg_hover · other screen accent_muted (fg
        // text) · focused accent (bg text) · urgent (bg text). No transition,
        // like waybar (one would smear the accent block while navigating).
        Row {
            id: workspaces
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            Repeater {
                model: Compositor.workspacesOn(bar.modelData.name)
                delegate: Rectangle {
                    id: pill
                    required property var modelData
                    // Square for single digits (32x32), wider for longer names.
                    width: Math.max(height, wsLabel.implicitWidth + 22)
                    height: parent.height
                    color: modelData.urgent ? Theme.urgent
                         : modelData.focused ? Theme.accent
                         : modelData.visible ? Theme.accentMuted
                         : wsMouse.containsMouse ? Theme.bgHover
                         : Theme.bgSection

                    Text {
                        id: wsLabel
                        anchors.centerIn: parent
                        text: pill.modelData.name
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        renderType: Text.NativeRendering
                        color: pill.modelData.focused || pill.modelData.urgent ? Theme.bg
                             : pill.modelData.visible ? Theme.fg : Theme.muted
                    }
                    MouseArea {
                        id: wsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Compositor.activateWorkspace(pill.modelData)
                    }
                }
            }
        }

        RowLayout {
            anchors.left: workspaces.right
            anchors.verticalCenter: parent.verticalCenter

            // Focused app, by its .desktop Name ("Firefox", "Ghostty"); hidden
            // on an empty workspace.
            Label {
                Layout.leftMargin: 10
                Layout.maximumWidth: bar.width / 3
                readonly property Toplevel focusedWindow: ToplevelManager.activeToplevel
                text: {
                    const w = focusedWindow;
                    if (!w || !w.activated) return "";
                    // Read the app list here so this re-evaluates when it
                    // finishes loading: heuristicLookup() alone isn't reactive,
                    // and a window focused before the scan (Ghostty at login)
                    // kept showing its raw id "com.mitchellh.ghostty" forever.
                    DesktopEntries.applications.values;
                    return DesktopEntries.heuristicLookup(w.appId)?.name || w.appId;
                }
                color: Theme.fg
                // 13.5px (pointSize: pixelSize is integer-only; 0.75 pt/px at
                // 96 dpi). 13 read small at this density, 14 too big.
                px: 13.5
                // Semibold, like macOS's app-name item. Full bold at 13px
                // closed up the counters ("o", "s") and read as a smudge.
                font.weight: Font.DemiBold
            }
        }

        // ---- right: status items + clock -----------------------------------
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            // System tray first, like macOS: app items sit left of the system
            // status icons. Left = activate (or the
            // menu if that's all it has), right = menu, middle = secondary,
            // wheel = scroll.
            Repeater {
                model: SystemTray.items.values
                delegate: BarButton {
                    id: trayItem
                    required property SystemTrayItem modelData
                    image: modelData.icon
                    active: bar.openTrayItem === modelData
                    onClicked: modelData.onlyMenu && modelData.hasMenu ? showMenu() : modelData.activate()
                    onRightClicked: showMenu()
                    onMiddleClicked: modelData.secondaryActivate()
                    onScrolled: up => modelData.scroll(up ? 1 : -1, false)

                    // TrayMenu.qml, owned by the shell like the other menus.
                    // The bar spans the output, so window x = screen x.
                    function showMenu() {
                        if (modelData.hasMenu)
                            bar.trayMenuRequested(modelData, trayItem.mapToItem(null, 0, 0).x);
                    }
                }
            }

            // sway binding mode (resize …)
            Rectangle {
                visible: Compositor.mode !== ""
                Layout.rightMargin: 6
                implicitWidth: modeLabel.implicitWidth + 16
                implicitHeight: 22
                radius: 6
                color: Theme.secondary
                Label {
                    id: modeLabel
                    anchors.centerIn: parent
                    text: Compositor.mode
                    color: Theme.accentText
                    font.weight: Font.DemiBold
                    px: 12
                }
            }

            // Privacy (Privacy.qml): an app is sharing the screen, or listening
            // to the mic. Gold = you can be seen or heard, so a muted mic goes
            // back to the bar's own colour, struck through. Click: which app
            // (PrivacyMenu.qml); right-click the mic: mute.
            BarButton {
                visible: Privacy.screen
                icon: "screen_share"
                color: Theme.secondary
                active: bar.openMenu === "screen"
                onClicked: bar.menuRequested("screen")
            }
            BarButton {
                visible: Privacy.mic
                icon: Privacy.muted ? "mic_off" : "mic"
                color: Privacy.muted ? Theme.fg : Theme.secondary
                active: bar.openMenu === "mic"
                onClicked: bar.menuRequested("mic")
                onRightClicked: Privacy.toggleMute()
            }

            // Screen recording (Recorder.qml), only while there is one: how
            // long it's been going, or the countdown to it. Click: stop.
            BarButton {
                visible: Recorder.recording || Recorder.count > 0
                icon: "stop_circle"
                text: Recorder.recording ? Recorder.elapsed : Recorder.count
                color: Theme.urgent
                onClicked: Recorder.stop()
            }
            // Meeting recorder, only while it's recording (click stops) or
            // writing the notes. Starting one is in the Control Centre.
            ScriptButton {
                exec: "$HOME/.local/bin/waybar-meeting"
                signalNo: 13
                visible: cls === "recording" || cls === "processing"
                active: bar.openMenu === "meeting"
                onClicked: bar.menuRequested("meeting")
            }

            BarButton {
                visible: Notifs.dnd
                icon: "notifications_off"
                onClicked: Notifs.setDnd(false)
            }

            // Mail (Mail.qml): shown while there's unread mail, dimmed while
            // the daemon is failing or stuck; click for the unread list
            // (MailMenu.qml). No status file at all = never set up: hidden.
            BarButton {
                visible: Mail.count > 0 || Mail.failed || Mail.stale
                icon: "mail"
                dim: !Mail.healthy
                active: bar.openMenu === "mail"
                onClicked: bar.menuRequested("mail")
            }

            // Idle inhibitor (keep the screen awake): shown while it's on,
            // like DND. Turning it on is in the Control Centre.
            BarButton {
                visible: BarState.inhibitIdle
                icon: "coffee"
                onClicked: BarState.inhibitIdle = false
                IdleInhibitor {
                    window: bar
                    enabled: BarState.inhibitIdle && bar.visible
                }
            }

            // Proton VPN (Vpn.qml), only while it's up to something:
            // connected, connecting (pulsing), or the kill switch blocking
            // traffic with no tunnel (red). Off = hidden; connecting from
            // scratch is the Control Centre tile. Left: the VPN menu
            // (VpnMenu.qml); right: disconnect. Tailscale isn't counted: waybar-vpn ignores
            // tun links.
            BarButton {
                visible: Vpn.available && Vpn.cls !== "disconnected"
                icon: Vpn.icon
                color: Vpn.blocked ? Theme.urgent : Theme.fg
                pulse: Vpn.busy
                active: bar.openMenu === "vpn"
                onClicked: bar.menuRequested("vpn")
                onRightClicked: Vpn.toggle()
            }

            // Bluetooth: its menu (BluetoothMenu.qml).
            BarButton {
                readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
                readonly property BluetoothDevice connected:
                    (adapter?.devices.values ?? []).find(d => d.connected) ?? null
                visible: adapter !== null
                icon: !adapter?.enabled ? "bluetooth_disabled" : connected ? "bluetooth_connected" : "bluetooth"
                active: bar.openMenu === "bluetooth"
                onClicked: bar.menuRequested("bluetooth")
            }

            // Network: the Wi-Fi menu (WifiMenu.qml). A wired link wins the icon.
            BarButton {
                readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
                readonly property var wired: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) ?? null
                readonly property var net: (wifiDev?.networks.values ?? []).find(n => n.connected) ?? null
                icon: wired ? "lan"
                    : net ? Devices.wifiIcon(net)
                    : Networking.wifiEnabled ? "signal_wifi_bad" : "signal_wifi_off"
                active: bar.openMenu === "wifi"
                onClicked: bar.menuRequested("wifi")
            }

            // Battery (Battery.qml has the charge-cap rule): its menu
            // (BatteryMenu.qml).
            BarButton {
                visible: Battery.present
                icon: Battery.icon
                color: Battery.critical ? Theme.urgent : Theme.fg
                active: bar.openMenu === "battery"
                onClicked: bar.menuRequested("battery")
            }

            // Control Centre (toggles, sliders, media), just before the clock.
            BarButton {
                icon: "tune"
                active: bar.openMenu === "controlcenter"
                onClicked: bar.menuRequested("controlcenter")
            }

            // Date + time; click opens the notification centre (like macOS).
            BarButton {
                Layout.leftMargin: 4
                SystemClock { id: clock; precision: SystemClock.Minutes }
                text: Qt.formatDateTime(clock.date, "ddd d MMM") + "   " + Qt.formatDateTime(clock.date, "HH:mm")
                textSize: 13.5
                active: bar.openMenu === "notifications"
                onClicked: bar.menuRequested("notifications")
            }
        }
    }
}
