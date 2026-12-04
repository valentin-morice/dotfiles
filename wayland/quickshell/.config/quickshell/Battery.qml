pragma Singleton

// The laptop battery as the shell shows it, for the bar's item and the Control
// Centre's readout.
//
// Charge-cap rule (from waybar): plugged in and parked around the 81% cap (the
// EC stops anywhere in 79–81) reads as full and "80%", instead of a jittering
// not-quite-full icon.

import QtQuick
import Quickshell
import Quickshell.Services.UPower

Singleton {
    readonly property UPowerDevice dev: UPower.displayDevice
    readonly property bool present: dev?.isLaptopBattery ?? false
    readonly property real pct: {
        const p = dev?.percentage ?? 0;
        return p <= 1 ? p * 100 : p;
    }
    readonly property bool charging: dev?.state === UPowerDeviceState.Charging
    readonly property bool discharging: dev?.state === UPowerDeviceState.Discharging
    readonly property bool atCap: !charging && !discharging && pct > 78 && pct <= 82
    readonly property bool critical: pct <= 10 && !charging

    readonly property int shown: atCap ? 80 : Math.round(pct)   // the % to print
    readonly property string icon: charging ? "battery_android_bolt"
        : atCap ? "battery_android_full"
        : critical ? "battery_android_alert"
        : ["battery_android_0", "battery_android_1", "battery_android_2", "battery_android_3",
           "battery_android_4", "battery_android_5", "battery_android_6"][Math.min(6, Math.floor(pct / 100 * 7))]
}
