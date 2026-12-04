import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// Battery, from the bar's battery icon:
//
//   Battery                                 59%
//   ─────────────────────────────────────────
//   (◷)  Time left                    4 h 10 m   ← "Time to full" / "Held at
//   (ϟ)  Power draw                      5.5 W      charge cap" when plugged in
//   (♥)  Health               96% · 329 cycles
//   ─────────────────────────────────────────
//   [   Saver   |  Balanced  |  Performance  ]
//
// Time and rate are UPower's (the display device); health is the laptop
// battery's own UPower device; the cycle count comes from sysfs (UPower has it,
// Quickshell doesn't expose it). The profile switch drives power-profiles-daemon
// through Quickshell's PowerProfiles.
Popup {
    id: root
    title: "Battery"

    readonly property UPowerDevice dev: Battery.dev
    readonly property UPowerDevice bat: UPower.devices.values.find(d => d.isLaptopBattery) ?? null
    readonly property real rate: Math.abs(dev?.changeRate ?? 0)
    readonly property bool full: dev?.state === UPowerDeviceState.FullyCharged
    property string cycles: ""

    header: Label {
        text: Battery.shown + "%"
        color: Battery.critical ? Theme.urgent : Theme.mutedDim
    }

    // Seconds → "4 h 10 m" / "42 min"; "" while UPower is still estimating (0).
    function duration(s) {
        if (!s || s <= 0) return "";
        const m = Math.round(s / 60);
        if (m < 60) return `${m} min`;
        return `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")} m`;
    }

    // sysfs isn't watchable: read it each time the menu opens.
    FileView {
        id: cycleFile
        path: `/sys/class/power_supply/${root.bat?.nativePath || "BAT0"}/cycle_count`
        onLoaded: root.cycles = text().trim()
        onLoadFailed: root.cycles = ""
    }
    onShown: cycleFile.reload()

    // Time: what the charger is doing decides the row.
    MenuRow {
        interactive: false
        icon: Battery.charging ? "battery_android_bolt"
            : Battery.atCap || root.full ? "battery_android_full" : "schedule"
        title: Battery.charging ? "Time to full"
             : Battery.atCap ? "Held at charge cap"
             : root.full ? "Fully charged"
             : "Time left"
        trailingText: Battery.charging ? (root.duration(root.dev?.timeToFull) || "Estimating…")
                    : Battery.discharging ? (root.duration(root.dev?.timeToEmpty) || "Estimating…")
                    : ""
    }

    // Rate: nothing worth showing while parked at the cap (≈0 W).
    MenuRow {
        interactive: false
        visible: (Battery.charging || Battery.discharging) && root.rate >= 0.05
        icon: "bolt"
        title: Battery.charging ? "Charging at" : "Power draw"
        trailingText: root.rate.toFixed(1) + " W"
    }

    MenuRow {
        interactive: false
        visible: root.bat?.healthSupported ?? false
        icon: "favorite"
        title: "Health"
        trailingText: Math.round(root.bat?.healthPercentage ?? 0) + "%"
                    + (root.cycles !== "" && root.cycles !== "0" ? ` · ${root.cycles} cycles` : "")
    }

    Separator {}

    // Power profile. Performance only where the daemon offers it.
    Segmented {
        readonly property var profiles: PowerProfiles.hasPerformanceProfile
            ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
            : [PowerProfile.PowerSaver, PowerProfile.Balanced]
        Layout.fillWidth: true          // same edges as the hairline and hover fills
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        options: PowerProfiles.hasPerformanceProfile
            ? ["Saver", "Balanced", "Performance"] : ["Saver", "Balanced"]
        current: Math.max(0, profiles.indexOf(PowerProfiles.profile))
        onSelected: index => PowerProfiles.profile = profiles[index]
    }
}
