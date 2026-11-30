import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland

// The menubar, macOS style, one per screen. Replaces waybar once switched on
// (BarState; `qs ipc call bar enable|disable`).
//
//   [1][2]  Ghostty                 ● ☾  tray  ✉ ☕ ☀ 🔊 ✱ 🔑 📶 ◐ 🔋   Mon 30 Nov  13:44
//
// Left: this output's workspaces (pills) and the focused app's name in bold.
// Right: status items in waybar's order, then the date/time (click: the
// notification centre). Native modules read Quickshell services directly; the
// custom ones run the old waybar scripts unchanged (ScriptButton).
PanelWindow {
    id: bar

    required property ShellScreen modelData
    property string openMenu: ""        // highlights the item whose menu is open
    signal menuRequested(string name)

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
                    tooltip: modelData.tooltipTitle || modelData.title || ""
                    onClicked: modelData.onlyMenu && modelData.hasMenu ? menu.open() : modelData.activate()
                    onRightClicked: if (modelData.hasMenu) menu.open()
                    onMiddleClicked: modelData.secondaryActivate()
                    onScrolled: up => modelData.scroll(up ? 1 : -1, false)

                    QsMenuAnchor {
                        id: menu
                        menu: trayItem.modelData.menu
                        anchor.item: trayItem
                        anchor.edges: Edges.Bottom
                        anchor.gravity: Edges.Bottom
                        anchor.margins.top: 6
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

            ScriptButton {
                exec: "$HOME/.local/bin/waybar-recording"
                signalNo: 8
                onClick: "$HOME/.local/bin/screenrecord"
            }
            ScriptButton {
                exec: "$HOME/.local/bin/waybar-meeting"
                signalNo: 13
                onClick: "setsid -f $HOME/.local/bin/meeting-record"
            }

            BarButton {
                visible: Notifs.dnd
                icon: "notifications_off"
                tooltip: "Do Not Disturb — click to turn off"
                onClicked: Notifs.setDnd(false)
            }

            ScriptButton {
                exec: "$HOME/.local/bin/waybar-nightlight"
                signalNo: 10
                onClick: "$HOME/.local/bin/nightlight-toggle"
            }

            ScriptButton {
                exec: "$HOME/.local/bin/waybar-mail"
                interval: 5000
            }

            // Idle inhibitor (keep the screen awake).
            BarButton {
                icon: BarState.inhibitIdle ? "bedtime_off" : "bedtime"
                tooltip: BarState.inhibitIdle ? "Keeping awake — click to allow sleep" : "Click to keep the screen awake"
                active: BarState.inhibitIdle
                onClicked: BarState.inhibitIdle = !BarState.inhibitIdle
                IdleInhibitor {
                    window: bar
                    enabled: BarState.inhibitIdle && bar.visible
                }
            }

            // Backlight: sysfs has no change notifications, so poll while the
            // bar is up (cheap: two tiny file reads).
            BarButton {
                id: backlight
                property real level: 0
                visible: backlightDir.text !== ""
                icon: level >= 0.66 ? "brightness_high" : level >= 0.33 ? "brightness_medium" : "brightness_low"
                tooltip: `Brightness: ${Math.round(level * 100)}%`
                onScrolled: up => bar.sh(`$HOME/.local/bin/brightness-notify ${up ? "up" : "down"}`)

                Process {
                    id: findBacklight
                    running: true
                    command: ["sh", "-c", "ls /sys/class/backlight | head -n1"]
                    stdout: StdioCollector { id: backlightDir }
                }
                FileView { id: bright; path: backlightDir.text ? `/sys/class/backlight/${backlightDir.text.trim()}/brightness` : ""; printErrors: false; blockLoading: true }
                FileView { id: brightMax; path: backlightDir.text ? `/sys/class/backlight/${backlightDir.text.trim()}/max_brightness` : ""; printErrors: false; blockLoading: true }
                Timer {
                    running: bar.visible && backlightDir.text !== ""
                    interval: 1500
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: {
                        bright.reload();
                        const max = parseInt(brightMax.text());
                        if (max > 0) backlight.level = parseInt(bright.text()) / max;
                    }
                }
            }

            // Volume (PipeWire default sink).
            BarButton {
                readonly property PwNode sink: Pipewire.defaultAudioSink
                readonly property real vol: sink?.audio?.volume ?? 0
                readonly property bool muted: sink?.audio?.muted ?? false
                PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
                icon: muted || vol === 0 ? "volume_off" : vol >= 0.66 ? "volume_up" : vol >= 0.33 ? "volume_down" : "volume_mute"
                tooltip: muted ? "Volume: muted" : `Volume: ${Math.round(vol * 100)}%`
                onClicked: bar.sh("$HOME/.local/bin/toggle-audio-mute")
                onScrolled: up => bar.sh(`$HOME/.local/bin/volume-notify ${up ? "up" : "down"}`)
            }

            // Bluetooth → the Quickshell menu.
            BarButton {
                readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter
                readonly property BluetoothDevice connected:
                    (adapter?.devices.values ?? []).find(d => d.connected) ?? null
                visible: adapter !== null
                icon: !adapter?.enabled ? "bluetooth_disabled" : connected ? "bluetooth_connected" : "bluetooth"
                tooltip: !adapter?.enabled ? "Bluetooth: Off" : connected ? `Bluetooth: ${connected.name}` : "Bluetooth: On"
                active: bar.openMenu === "bluetooth"
                onClicked: bar.menuRequested("bluetooth")
            }

            ScriptButton {
                exec: "$HOME/.local/bin/waybar-vpn"
                interval: 5000
                signalNo: 12
                onClick: "$HOME/.local/bin/rofi-vpn"
                onRightClick: "$HOME/.local/bin/vpn-toggle"
            }

            // Network → the Quickshell Wi-Fi menu.
            BarButton {
                readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
                readonly property var wired: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) ?? null
                readonly property var net: (wifiDev?.networks.values ?? []).find(n => n.connected) ?? null
                readonly property real strength: {
                    const s = net?.signalStrength ?? 0;
                    return s > 1 ? s / 100 : s;
                }
                icon: wired ? "lan"
                    : net ? (strength > 0.75 ? "signal_wifi_4_bar" : strength > 0.5 ? "network_wifi_3_bar"
                           : strength > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar")
                    : Networking.wifiEnabled ? "signal_wifi_bad" : "signal_wifi_off"
                tooltip: wired ? `Network: ${wired.name}`
                       : net ? `Network: ${net.name} (${Math.round(strength * 100)}%)`
                       : "Network: Disconnected"
                active: bar.openMenu === "wifi"
                onClicked: bar.menuRequested("wifi")
            }

            ScriptButton {
                exec: "$HOME/.local/bin/waybar-powerprofile"
                interval: 30000
                signalNo: 11
                onClick: "$HOME/.local/bin/rofi-profile"
            }

            // Battery, with the charge-cap rule from waybar: plugged in and
            // parked around the 81% cap (the EC stops anywhere in 79–81) reads
            // as full and "80%", instead of a jittering not-quite-full icon.
            BarButton {
                readonly property UPowerDevice dev: UPower.displayDevice
                readonly property real pct: {
                    const p = dev?.percentage ?? 0;
                    return p <= 1 ? p * 100 : p;
                }
                readonly property bool charging: dev?.state === UPowerDeviceState.Charging
                readonly property bool discharging: dev?.state === UPowerDeviceState.Discharging
                readonly property bool atCap: !charging && !discharging && pct > 78 && pct <= 82
                readonly property bool critical: pct <= 10 && !charging
                visible: dev?.isLaptopBattery ?? false
                icon: charging ? "battery_android_bolt"
                    : atCap ? "battery_android_full"
                    : critical ? "battery_android_alert"
                    : ["battery_android_0", "battery_android_1", "battery_android_2", "battery_android_3",
                       "battery_android_4", "battery_android_5", "battery_android_6"][Math.min(6, Math.floor(pct / 100 * 7))]
                color: critical ? Theme.urgent : Theme.fg
                tooltip: `Battery: ${atCap ? 80 : Math.round(pct)}%${charging ? " (charging)" : ""}`
            }

            // Control Centre (toggles, sliders, media), just before the clock.
            BarButton {
                icon: "tune"
                tooltip: "Control Centre"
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
