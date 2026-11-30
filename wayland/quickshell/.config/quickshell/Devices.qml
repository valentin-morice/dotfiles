pragma Singleton

// Shared helpers for Wi-Fi networks and Bluetooth devices, used by the menus
// (WifiMenu, BluetoothMenu) and the Settings window panes.

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking

Singleton {
    // Signal-bars glyph for a Wi-Fi network (strength comes as 0-1 or 0-100).
    function wifiIcon(n) {
        const s = n.signalStrength > 1 ? n.signalStrength / 100 : n.signalStrength;
        return s > 0.75 ? "signal_wifi_4_bar" : s > 0.5 ? "network_wifi_3_bar"
             : s > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
    }

    function signalPercent(n) {
        return Math.round(n.signalStrength > 1 ? n.signalStrength : n.signalStrength * 100);
    }

    function secured(n) {
        return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe;
    }

    function securityName(n) {
        switch (n?.security) {
        case WifiSecurityType.Wpa3SuiteB192: return "WPA3 Enterprise";
        case WifiSecurityType.Sae: return "WPA3 Personal";
        case WifiSecurityType.Wpa2Psk: return "WPA2 Personal";
        case WifiSecurityType.WpaPsk: return "WPA Personal";
        case WifiSecurityType.Wpa2Eap: return "WPA2 Enterprise";
        case WifiSecurityType.WpaEap: return "WPA Enterprise";
        case WifiSecurityType.StaticWep:
        case WifiSecurityType.DynamicWep: return "WEP";
        case WifiSecurityType.Leap: return "LEAP";
        case WifiSecurityType.Owe: return "Enhanced Open";
        case WifiSecurityType.Open: return "None";
        default: return "";
        }
    }

    function wifiBusy(n) {
        return n.state === ConnectionState.Connecting || n.state === ConnectionState.Disconnecting;
    }

    // Material glyph for a BlueZ device icon name ("audio-headset", ...).
    function btIcon(d) {
        const i = d.icon ?? "";
        if (i.startsWith("audio-head")) return "headphones";
        if (i.startsWith("audio")) return "speaker";
        if (i === "input-mouse") return "mouse";
        if (i === "input-keyboard") return "keyboard";
        if (i === "input-gaming") return "sports_esports";
        if (i === "input-tablet") return "stylus";
        if (i.startsWith("phone")) return "smartphone";
        if (i === "computer") return "computer";
        return "bluetooth";
    }

    // BlueZ names a device with no advertised name after its address.
    function hasRealName(d) {
        return d.deviceName !== "" && !/^([0-9A-F]{2}[:-]){5}[0-9A-F]{2}$/i.test(d.name);
    }

    function battery(d) {
        return d.connected && d.batteryAvailable ? `${Math.round(d.battery * 100)}%` : "";
    }

    function btBusy(d) {
        return d.pairing || d.state === BluetoothDeviceState.Connecting
            || d.state === BluetoothDeviceState.Disconnecting;
    }
}
