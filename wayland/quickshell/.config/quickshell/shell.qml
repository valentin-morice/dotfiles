// Quickshell entry point: the Bluetooth and Wi-Fi menus + the Settings
// window behind their footers, the volume /
// brightness / mic overlay, notifications (toasts + centre; Notifs.qml is the
// D-Bus server that replaced dunst), and the menubar (Bar.qml), which takes
// over from waybar when switched on.
//
//   qs ipc call bar enable|disable|toggle|isEnabled   (swap waybar <-> this bar)
//   qs ipc call bar signal <n>                 (~/.local/bin/bar-refresh)
//   qs ipc call menu toggle bluetooth|wifi|vpn|notifications|mail|battery|mic|screen
//   qs ipc call meeting toggle                 ($mod+Shift+m: stop, or the picker)
//   qs ipc call settings open|toggle wifi|bluetooth   (SettingsWindow.qml)
//   qs ipc call launcher toggle                ($mod+d)
//   qs ipc call dmenu run …                    (~/.local/bin/qs-dmenu, the rofi -dmenu drop-in)
//   qs ipc call sharepicker run <dir>          (~/.local/bin/qs-share-picker, xdph's screen-share picker)
//   qs ipc call screenshot open <dir>          (~/.local/bin/screenshot ui, Print: GNOME-style capture)
//   qs ipc call screenshot openVideo <dir>     (the same on Video: ~/.local/bin/screenrecord, $mod+Print)
//   qs ipc call notifications toggleDnd|isDnd|hideToasts|clearAll
//   qs ipc call osd volume <0-100> <muted>     (~/.local/bin/volume-notify)
//   qs ipc call osd brightness <0-100>         (~/.local/bin/brightness-notify)
//   qs ipc call osd mic <muted>                (~/.local/bin/toggle-mic-mute)
//   qs ipc call lock lock|isLocked|abort|redraw (~/.local/bin/lock; Lock.qml)
//
// Only one menu is open at a time; opening one closes the other. The Wi-Fi
// password dialog is its own window (PasswordDialog.qml), opened by the menu.
// Tray items' context menus (TrayMenu.qml) count as one more menu, opened by
// the bar only.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: shell

    BluetoothMenu { id: bluetooth; settings: settings }
    WifiMenu { id: wifi; passwordDialog: wifiPassword; settings: settings }
    PasswordDialog { id: wifiPassword }
    SettingsWindow { id: settings; passwordDialog: wifiPassword; hiddenDialog: hiddenNetwork }
    HiddenNetworkDialog { id: hiddenNetwork }
    PairingDialog {}    // runs qs-bt-agent, the BlueZ pairing agent
    Osd { id: osd }
    NotificationToasts {}
    NotificationCenter { id: center }
    ControlCenter { id: controlCenter; onOpenMenu: name => shell.toggleMenu(name) }
    MeetingMenu { id: meeting; onOpenRequested: shell.openOnly("meeting") }
    MailMenu { id: mail }
    BatteryMenu { id: battery }
    VpnMenu { id: vpn }
    PrivacyMenu { id: micMenu; kind: "mic" }
    PrivacyMenu { id: screenMenu; kind: "screen" }
    TrayMenu { id: trayMenu }
    Switcher {}         // $mod+Tab app switcher (Hyprland binds → socket2 events)
    Picker { id: picker }
    Launcher { id: launcher; picker: picker }
    Dmenu { id: dmenu; picker: picker }
    SharePicker { id: sharePicker }
    Screenshot { id: screenshot }
    Lock {}             // the lock screen (session lock + PAM)
    Variants {
        model: Quickshell.screens
        ShareIdentify { picker: sharePicker }
    }
    Variants {
        model: Quickshell.screens
        RecordFrame {}  // around the area being recorded + the countdown
    }

    readonly property var menus: ({ bluetooth: bluetooth, wifi: wifi, notifications: center,
                                    controlcenter: controlCenter, meeting: meeting,
                                    mail: mail, battery: battery, vpn: vpn,
                                    mic: micMenu, screen: screenMenu })

    // Which menu is open ("" = none); the bar highlights its item.
    readonly property string openMenu: bluetooth.open ? "bluetooth"
                                     : wifi.open ? "wifi"
                                     : center.open ? "notifications"
                                     : controlCenter.open ? "controlcenter"
                                     : meeting.open ? "meeting"
                                     : mail.open ? "mail"
                                     : battery.open ? "battery"
                                     : vpn.open ? "vpn"
                                     : micMenu.open ? "mic"
                                     : screenMenu.open ? "screen" : ""

    function closeMenus() {
        for (const k in menus) menus[k].open = false;
        trayMenu.close();
    }

    function toggleMenu(name) {
        const m = menus[name];
        if (!m) { console.warn(`menu: unknown "${name}"`); return; }
        // The meeting item stops a running recording instead of opening; it
        // asks meeting-record first and calls openOnly() back if idle.
        if (name === "meeting" && !m.open) { meeting.activate(); return; }
        const willOpen = !m.open;
        closeMenus();
        m.open = willOpen;
    }

    function openOnly(name) {
        closeMenus();
        menus[name].open = true;
    }

    Variants {
        model: Quickshell.screens
        Bar {
            id: bar
            openMenu: shell.openMenu
            // From the click, not from when the card appears: the entries
            // take a moment to arrive, and the icon's highlight would drop
            // back to plain hover in between (a visible blink).
            openTrayItem: trayMenu.open || trayMenu.pending ? trayMenu.item : null
            onMenuRequested: name => shell.toggleMenu(name)
            onTrayMenuRequested: (item, x) => {
                shell.closeMenus();
                trayMenu.show(item, x, bar.modelData);
            }
        }
    }

    IpcHandler {
        target: "bar"

        function enable(): void { BarState.setEnabled(true) }
        function disable(): void { BarState.setEnabled(false) }
        function toggle(): void { BarState.setEnabled(!BarState.enabled) }
        function isEnabled(): bool { return BarState.enabled }
        function signal(n: int): void { BarState.refresh(n) }
    }

    IpcHandler {
        target: "menu"

        function toggle(name: string): void { shell.toggleMenu(name) }

        function close(): void { shell.closeMenus() }
    }

    IpcHandler {
        target: "meeting"
        function toggle(): void { shell.toggleMenu("meeting") }
    }

    IpcHandler {
        target: "settings"

        // Not "show": the qs CLI parses that as its own `ipc show` subcommand.
        function open(pane: string): void { settings.show(pane) }
        function toggle(pane: string): void { settings.toggle(pane) }
        function close(): void { settings.visible = false }
    }

    IpcHandler {
        target: "osd"

        function volume(level: int, muted: bool): void { osd.show("volume", level, muted) }
        function brightness(level: int): void { osd.show("brightness", level, false) }
        function mic(muted: bool): void { osd.show("mic", 0, muted) }
    }

    IpcHandler {
        target: "notifications"

        function toggleDnd(): void { Notifs.setDnd(!Notifs.dnd) }
        function setDnd(on: bool): void { Notifs.setDnd(on) }
        function isDnd(): bool { return Notifs.dnd }
        // $mod+Shift+BackSpace (was dunstctl close-all): hide the toasts; they
        // stay in the centre.
        function hideToasts(): void { Notifs.hideAllToasts() }
        function clearAll(): void { Notifs.clearAll() }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { if (picker.open) picker.finish(null, false); else launcher.open(); }
    }

    IpcHandler {
        target: "screenshot"
        function open(dir: string): void { screenshot.run(dir, false) }
        function openVideo(dir: string): void { screenshot.run(dir, true) }
    }

    IpcHandler {
        target: "sharepicker"
        function run(dir: string): void { sharePicker.run(dir) }
    }

    IpcHandler {
        target: "dmenu"
        function run(prompt: string, rows: string, answer: string, flags: string): void {
            dmenu.run(prompt, rows, answer, flags);
        }
    }
}
