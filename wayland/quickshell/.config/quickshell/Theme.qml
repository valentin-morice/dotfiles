pragma Singleton

// Live palette. theme-render writes palette.json (templates/quickshell.palette.json.tmpl)
// next to this file on every theme switch; FileView watches it and every colour
// binding in the shell updates in place — no reload, no restart.
//
// The defaults below are the dark palette, so the shell still renders if
// palette.json hasn't been generated yet (fresh clone before theme-render runs).

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property color bg: p.bg
    readonly property color bgAlt: p.bgAlt
    readonly property color bgSel: p.bgSel
    readonly property color bgHover: p.bgHover
    readonly property color bgSection: p.bgSection   // waybar's workspace-block fill
    readonly property color fg: p.fg
    readonly property color fgSoft: p.fgSoft
    readonly property color muted: p.muted
    readonly property color mutedDim: p.mutedDim
    readonly property color accent: p.accent
    readonly property color accentText: p.accentText
    readonly property color accentMuted: p.accentMuted   // workspace shown on another output
    readonly property color secondary: p.secondary
    readonly property color urgent: p.urgent
    readonly property color good: p.good
    readonly property color border: p.border
    readonly property color borderSoft: p.borderSoft
    readonly property color borderMed: p.borderMed
    // The active theme's wallpaper (absolute path, "" before the first render).
    // The lock screen follows it, so a switch while locked (the dawn/dusk
    // switch lands right at resume) doesn't leave the old theme's image up.
    readonly property string wallpaper: p.wallpaper

    // Popups and bar use a proportional UI face; terminals stay mono.
    // Inter (v4): Adwaita Sans is a fork of an older Inter, so same feel,
    // upgraded. Inter Display is its cut for large text (the picker's field).
    readonly property string fontUi: "Inter"
    readonly property string fontDisplay: "Inter Display"
    readonly property string fontMono: "JetBrainsMono Nerd Font"
    readonly property string fontIcon: "Material Symbols Outlined"

    // Type scale (px). One step between each, nothing in between.
    readonly property int textTitle: 15
    readonly property int textBody: 13
    readonly property int textSmall: 12
    readonly property int textSection: 11

    readonly property int radius: 12       // card
    readonly property int radiusRow: 8     // rows, fields, buttons

    // Motion: how things arrive and leave (Reveal.qml; the toasts use these
    // directly). Out-curves both ways: an exit that eases IN barely changes
    // for its first frames, lands the whole fade in the last two or three, and
    // is cut off still visible when the window goes.
    readonly property int enterMs: 180
    readonly property int exitMs: 180
    readonly property int enterCurve: Easing.OutCubic
    readonly property int exitCurve: Easing.OutQuad

    FileView {
        path: Quickshell.shellPath("palette.json")
        watchChanges: true
        // theme-render replaces the file atomically (mv over it), which shows up
        // as a change on the watched path; re-read it.
        onFileChanged: reload()

        JsonAdapter {
            id: p
            property string bg: "#0d0d0d"
            property string bgAlt: "#141414"
            property string bgSel: "#1c1c1c"
            property string bgHover: "#2e2e2e"
            property string bgSection: "#202020"
            property string fg: "#ffffff"
            property string fgSoft: "#d4d4d4"
            property string muted: "#888888"
            property string mutedDim: "#6e6e6e"
            property string accent: "#5294e2"
            property string accentText: "#0d0d0d"
            property string accentMuted: "#31465f"
            property string secondary: "#e0a552"
            property string urgent: "#ff5555"
            property string good: "#6cc08b"
            property string border: "#1f1f1f"
            property string borderSoft: "#333333"
            property string borderMed: "#444444"
            property string wallpaper: ""
        }
    }
}
