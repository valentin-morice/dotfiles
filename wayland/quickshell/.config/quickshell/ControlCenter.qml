import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Widgets

// Control Centre: the everyday toggles, sliders and the media player in one
// card, laid out like GNOME's quick settings. Opened from the bar's tune icon
// or `qs ipc call menu toggle controlcenter`.
//
//   top row  battery %     app launcher · dark mode · keep awake · meeting recorder · power menu
//   sliders  Display brightness · Sound (icon = mute)
//   tiles    Wi-Fi · Bluetooth · VPN · Do Not Disturb · Night light · Power
//            chip = toggle, tile = its detail menu / picker
//   media    the playing (or last) MPRIS player: art, title, artist, controls
//
// The top row's actions live here rather than in the bar, which only shows
// them while they're on (keeping awake, recording).
//
// State comes from the same sources as the bar (Networking, BlueZ, PipeWire,
// Notifs, Battery, power-profiles-daemon via PowerProfiles, the Vpn and
// NightLight singletons, and waybar-meeting for the meeting recorder).
Popup {
    id: root
    title: ""
    cardWidth: 380

    // The shell wires these so tiles can open the detail menus.
    signal openMenu(string name)

    function sh(cmd) { Quickshell.execDetached(["sh", "-c", cmd]); }

    // --- state --------------------------------------------------------------
    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: (wifiDev?.networks.values ?? []).find(n => n.connected) ?? null
    readonly property BluetoothAdapter bt: Bluetooth.defaultAdapter
    readonly property var btDev: (bt?.devices.values ?? []).find(d => d.connected) ?? null

    ScriptState { id: meet; exec: "$HOME/.local/bin/waybar-meeting"; signalNo: 13 }
    onShown: { meet.run(); brightTimer.restart(); }

    // Active theme name (light / dark), as theme-switch records it; it renames
    // a new file over it, which the watch sees as a change.
    FileView {
        id: themeFile
        path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/theme/current"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property bool darkTheme: (themeFile.text() || "dark").trim() !== "light"

    readonly property PwNode sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    // Brightness: sysfs, polled only while open (no change notifications).
    property real brightness: 0
    Process {
        running: true
        command: ["sh", "-c", "ls /sys/class/backlight | head -n1"]
        stdout: StdioCollector { id: blDir }
    }
    // reload() is async: text() straight after it still returns the PREVIOUS
    // read, which made the slider snap back one poll behind every click. Read
    // in onLoaded instead, and ignore polls briefly after a slider set so one
    // can't land before brightnessctl has written.
    property real brightSetAt: 0
    FileView {
        id: blNow
        path: blDir.text ? `/sys/class/backlight/${blDir.text.trim()}/brightness` : ""
        printErrors: false
        onLoaded: {
            if (Date.now() - root.brightSetAt < 1500) return;
            const max = parseInt(blMax.text());
            if (max > 0) root.brightness = parseInt(blNow.text()) / max;
        }
    }
    FileView { id: blMax; path: blDir.text ? `/sys/class/backlight/${blDir.text.trim()}/max_brightness` : ""; blockLoading: true; printErrors: false }
    Timer {
        id: brightTimer
        interval: 1000
        repeat: true
        running: root.open
        triggeredOnStart: true
        onTriggered: blNow.reload()
    }

    // playerctld (the media-key daemon) is itself an MPRIS "player" that only
    // mirrors the real ones, and errors when nothing plays: skip it.
    readonly property var players: Mpris.players.values.filter(p => !p.dbusName.includes("playerctld"))
    readonly property MprisPlayer player: players.find(p => p.isPlaying) ?? players[0] ?? null

    // --- top row ------------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        Layout.margins: 6
        spacing: 8

        Row {
            visible: Battery.present
            Layout.leftMargin: 6
            spacing: 6
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: Battery.icon
                size: 18
                color: Battery.critical ? Theme.urgent : Theme.fgSoft
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Battery.shown + "%"
                color: Battery.critical ? Theme.urgent : Theme.fgSoft
                font.weight: Font.DemiBold
            }
        }

        Item { Layout.fillWidth: true }

        // The app launcher ($mod+d), in place of this card.
        CCButton {
            icon: "apps"
            onClicked: { root.open = false; root.sh("qs ipc call launcher toggle"); }
        }
        // Light / dark theme. Also switches by itself at dawn and dusk
        // (gammastep's theme-auto hook); a click here holds until the next one.
        CCButton {
            icon: root.darkTheme ? "dark_mode" : "light_mode"
            on: root.darkTheme
            onClicked: root.sh("$HOME/.local/bin/theme-switch toggle")
        }
        // Keep the screen awake.
        CCButton {
            icon: "coffee"
            on: BarState.inhibitIdle
            onClicked: BarState.inhibitIdle = !BarState.inhibitIdle
        }
        // Meeting recorder: the script's own glyph (mic, levels while
        // recording, hourglass while the notes are written). Idle, a click
        // opens the mic picker in place of this card; recording, it stops.
        CCButton {
            icon: meet.text || "mic"
            alert: meet.cls === "recording"
            busy: meet.cls === "processing"
            onClicked: root.openMenu("meeting")
        }
        // Shut down · lock · reboot · log out.
        CCButton {
            icon: "power_settings_new"
            onClicked: { root.open = false; root.sh("$HOME/.local/bin/rofi-power"); }
        }
    }

    // --- sliders ------------------------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        Layout.margins: 6
        Layout.topMargin: 10
        spacing: 6

        Label { text: "Display"; color: Theme.muted; px: Theme.textSmall; font.weight: Font.DemiBold }
        CCSlider {
            icon: root.brightness >= 0.66 ? "brightness_high" : root.brightness >= 0.33 ? "brightness_medium" : "brightness_low"
            value: root.brightness
            // 5% floor, like brightness-notify: never a black panel.
            onMoved: v => {
                const pct = Math.max(5, Math.round(v * 100));
                root.brightness = pct / 100;
                root.brightSetAt = Date.now();
                Quickshell.execDetached(["brightnessctl", "-q", "set", pct + "%"]);
            }
        }

        Label { Layout.topMargin: 6; text: "Sound"; color: Theme.muted; px: Theme.textSmall; font.weight: Font.DemiBold }
        CCSlider {
            readonly property real vol: root.sink?.audio?.volume ?? 0
            readonly property bool muted: root.sink?.audio?.muted ?? false
            icon: muted || vol === 0 ? "volume_off" : vol >= 0.66 ? "volume_up" : vol >= 0.33 ? "volume_down" : "volume_mute"
            value: Math.min(1, vol)
            dimmed: muted
            onMoved: v => { if (root.sink?.audio) { root.sink.audio.muted = false; root.sink.audio.volume = v; } }
            onIconClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
        }
    }

    // --- tiles --------------------------------------------------------------
    GridLayout {
        Layout.fillWidth: true
        Layout.margins: 6
        Layout.topMargin: 12
        columns: 2
        rowSpacing: 8
        columnSpacing: 8

        CCTile {
            icon: Networking.wifiEnabled ? "wifi" : "wifi_off"
            title: "Wi-Fi"
            on: Networking.wifiEnabled
            status: !Networking.wifiEnabled ? "Off" : root.wifiNet ? root.wifiNet.name : "Not connected"
            onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
            onOpened: root.openMenu("wifi")
        }
        CCTile {
            icon: !root.bt?.enabled ? "bluetooth_disabled" : root.btDev ? "bluetooth_connected" : "bluetooth"
            title: "Bluetooth"
            on: root.bt?.enabled ?? false
            status: !root.bt?.enabled ? "Off" : root.btDev ? root.btDev.name : "On"
            onToggled: if (root.bt) root.bt.enabled = !root.bt.enabled
            onOpened: root.openMenu("bluetooth")
        }
        CCTile {
            icon: "vpn_key"
            title: "VPN"
            on: Vpn.connected
            busy: Vpn.busy
            status: Vpn.status || "Off"
            onToggled: Vpn.toggle()
            onOpened: root.openMenu("vpn")
        }
        CCTile {
            icon: Notifs.dnd ? "do_not_disturb_on" : "do_not_disturb_off"
            title: "Do Not Disturb"
            on: Notifs.dnd
            status: Notifs.dnd ? "On" : "Off"
            onToggled: Notifs.setDnd(!Notifs.dnd)
            onOpened: Notifs.setDnd(!Notifs.dnd)
        }
        CCTile {
            icon: "bedtime"
            title: "Night light"
            on: NightLight.on
            status: NightLight.on ? "On" : "Off"
            onToggled: NightLight.toggle()
            onOpened: NightLight.toggle()
        }
        // Power profile, straight from power-profiles-daemon (as BatteryMenu
        // does). Chip: Power Saver on/off (back to Balanced); tile: the
        // battery menu, which has all the profiles.
        CCTile {
            icon: PowerProfiles.profile === PowerProfile.Performance ? "bolt"
                : PowerProfiles.profile === PowerProfile.PowerSaver ? "eco" : "contrast"
            title: "Power"
            on: PowerProfiles.profile !== PowerProfile.Balanced
            status: PowerProfiles.profile === PowerProfile.Performance ? "Performance"
                  : PowerProfiles.profile === PowerProfile.PowerSaver ? "Power Saver" : "Balanced"
            onToggled: PowerProfiles.profile = PowerProfiles.profile === PowerProfile.Balanced
                ? PowerProfile.PowerSaver : PowerProfile.Balanced
            onOpened: root.openMenu("battery")
        }
    }

    // --- media --------------------------------------------------------------
    Rectangle {
        visible: root.player !== null
        Layout.fillWidth: true
        Layout.margins: 6
        Layout.topMargin: 12
        implicitHeight: 64
        radius: Theme.radius
        color: Theme.bgAlt
        border.width: 1
        border.color: Theme.borderSoft

        RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 10

            // ClippingRectangle, not Rectangle + clip: plain clip cuts to the
            // square bounding box and ignores radius, so the art kept sharp
            // corners inside the rounded card.
            ClippingRectangle {
                implicitWidth: 48
                implicitHeight: 48
                radius: Theme.radiusRow
                color: Theme.bgSel
                Image {
                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(96, 96)
                    asynchronous: true
                    visible: status === Image.Ready
                }
                Icon {
                    anchors.centerIn: parent
                    visible: !(root.player?.trackArtUrl)
                    name: "music_note"
                    size: 22
                    color: Theme.muted
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label {
                    Layout.fillWidth: true
                    text: root.player?.trackTitle || root.player?.identity || ""
                    color: Theme.fg
                    font.weight: Font.DemiBold
                }
                Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.player?.trackArtist ?? ""
                    color: Theme.muted
                    px: Theme.textSmall
                }
            }

            Repeater {
                model: [
                    { icon: "skip_previous", act: () => root.player?.previous(), ok: root.player?.canGoPrevious ?? false },
                    { icon: root.player?.isPlaying ? "pause" : "play_arrow", act: () => root.player?.togglePlaying(), ok: root.player?.canTogglePlaying ?? false },
                    { icon: "skip_next", act: () => root.player?.next(), ok: root.player?.canGoNext ?? false },
                ]
                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: 30
                    implicitHeight: 30
                    radius: 15
                    color: btnMouse.containsMouse && modelData.ok ? Theme.bgHover : "transparent"
                    opacity: modelData.ok ? 1 : 0.35
                    Icon {
                        anchors.centerIn: parent
                        name: parent.modelData.icon
                        size: 22
                        color: Theme.fg
                    }
                    MouseArea {
                        id: btnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (parent.modelData.ok) parent.modelData.act()
                    }
                }
            }
        }
    }
}
