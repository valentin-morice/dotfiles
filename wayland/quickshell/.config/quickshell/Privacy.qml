pragma Singleton

// What's listening or watching right now: apps capturing a microphone, and
// screen shares. Feeds the bar's two indicators and PrivacyMenu.qml.
//
// Read off PipeWire's live links, so it follows the actual capture (a paused
// stream doesn't count) and nothing polls:
//   mic     an active link from an audio source to an app's input stream.
//           Recording what the speakers play links from a *sink*: not a mic.
//   screen  an active link from a portal's screencast node (xdph-streaming-*
//           on Hyprland, xdpw-stream-* on wlr) to anything.
// The camera is deliberately absent: it has its own LED, and browsers open
// /dev/video* behind PipeWire's back.

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    // Our own captures, by application.name: the mic self-test (every 10 min)
    // and the meeting recorder, which has its own bar item.
    readonly property var ignored: ["mic-selftest", "meetnotes", "meetnotes-check"]

    readonly property var micLinks: Pipewire.linkGroups.values.filter(g =>
        g.state === PwLinkState.Active && g.source?.type === PwNodeType.AudioSource
        && g.target?.type === PwNodeType.AudioInStream && counts(g.target))
    readonly property var screenLinks: Pipewire.linkGroups.values.filter(g =>
        g.state === PwLinkState.Active && /^xd(ph-streaming|pw-stream)-/.test(g.source?.name ?? "")
        && g.target)

    readonly property var micApps: names(micLinks)          // ["Vesktop", …]
    readonly property var screenApps: names(screenLinks)
    readonly property bool mic: micLinks.length > 0
    readonly property bool screen: screenLinks.length > 0
    readonly property bool any: mic || screen

    // Muted = every microphone being listened to is.
    readonly property var sources: [...new Set(micLinks.map(g => g.source))]
    readonly property bool muted: mic && sources.every(s => s.audio?.muted ?? false)

    // The default mic goes through the mute key's script, which also owns the
    // F4 LED and the overlay.
    function toggleMute() {
        const want = !muted;
        for (const s of sources) {
            if (!s.audio || s.audio.muted === want) continue;
            if (s === Pipewire.defaultAudioSource)
                Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/toggle-mic-mute"]);
            else
                s.audio.muted = want;
        }
    }

    // A level meter isn't a listener (pavucontrol's, the meeting menu's). Not
    // until `ready`: before that the properties we tell them apart by are
    // missing, and the self-test would flash the icon.
    function counts(node) {
        if (!node.ready) return false;
        const p = node.properties;
        return p["stream.monitor"] !== "true" && p["media.name"] !== "Peak detect"
            && !ignored.includes(p["application.name"]);
    }

    // The app's .desktop name by its binary: Electron apps all call
    // themselves "Chromium". "" = it doesn't say.
    function appName(node) {
        const p = node.properties;
        const bin = (p["application.process.binary"] ?? "").replace(/^\./, "");
        DesktopEntries.applications.values;     // re-evaluate once they've loaded
        const entry = bin ? DesktopEntries.heuristicLookup(bin) : null;
        const name = entry?.name || p["application.name"] || node.description || node.name;
        return /^webrtc/i.test(name) ? "" : name;
    }
    function names(links) { return [...new Set(links.map(g => appName(g.target)))]; }

    // Links only report their state, and nodes their properties, while tracked.
    PwObjectTracker { objects: Pipewire.linkGroups.values }
    PwObjectTracker {
        // (Qt's JS has no flatMap.)
        objects: [...Pipewire.linkGroups.values.map(g => g.source),
                  ...Pipewire.linkGroups.values.map(g => g.target)].filter(n => n)
    }
}
