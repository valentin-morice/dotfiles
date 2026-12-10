import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// GNOME-style screenshot UI (Print), and the screen recorder's ($mod+Print
// opens it on Video; V or the panel's switch goes between the two). ~/.local/bin/screenshot ui freezes every
// monitor first (one grim still per output, before anything is drawn), then
// calls `qs ipc call screenshot open <dir>` and blocks on <dir>/answer (FIFO):
// line 1 status (0 = capture), line 2 "photo <kind> <output> <x> <y> <w> <h>
// <sw>", logical px relative to the output plus its logical width (the script
// scales to the still's pixels and crops it with magick). A video answers the
// same with "video" first and "<sound> <pointer>" last, once Recorder says go
// (its countdown); the script then hands over to screenrecord.
//
// Each monitor gets a ScreenshotLayer: its still, dimmed except what will be
// captured; the focused one also holds the panel and the keyboard.
//
//   Selection  drag to draw, drag inside to move, handles to resize; the last
//              region is remembered (per session) like GNOME's
//   Screen     click a monitor
//   Window     point at a window: it stays selected when the pointer moves
//              on (panel, desktop); starts on the focused window. Cropped
//              from the still, so it's what you see.
//
// In Video the stills hide, so it's the live screen behind the dim, and a
// window is recorded as the area it covers now: it isn't followed.
//
//   S / C / W  mode     V  photo / video     Return / Space / double-click  capture     Esc  cancel
Scope {
    id: root

    property bool open: false
    property string dir: ""
    property string pendingOut: ""
    property bool video: false
    property bool options: false            // the Options card is open
    property int mode: 0                    // 0 selection, 1 screen, 2 window
    property string panelOutput: ""         // focused output: panel + keyboard

    property var region: ({ out: "", x: 0, y: 0, w: 0, h: 0 })
    property var lastRegion: null
    property string screenSel: ""
    property var windowSel: null
    readonly property var windowShown: windowSel

    // Hyprland's window corner radius, so window mode's cut-out and frame
    // have the same shape as the windows (read on every open: follows config).
    property int rounding: 8
    Process {
        id: roundingProc
        command: ["hyprctl", "getoption", "decoration:rounding", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.rounding = JSON.parse(text).int ?? root.rounding; } catch (e) {}
            }
        }
    }

    function reply(status, answer) {
        if (pendingOut === "") return;
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n%s\\n" "$1" "$2" > "$3"',
                                 "sh", String(status), answer, pendingOut]);
        pendingOut = "";
    }

    function screenOf(name) { return Quickshell.screens.find(s => s.name === name) ?? null; }

    function run(d, v) {
        // During the countdown either key just calls the recording off.
        if (Recorder.pending) {
            Recorder.stop();
            Quickshell.execDetached(["sh", "-c", 'printf "1\n\n" > "$1"', "sh", d + "/answer"]);
            return;
        }
        reply(1, "");                       // a newer request cancels an older one
        video = v && !Recorder.recording;
        options = false;
        pendingOut = d + "/answer";
        dir = d;
        if (Compositor.isHyprland) {
            Hyprland.refreshToplevels();
            roundingProc.running = true;
        }
        panelOutput = Compositor.focusedOutput || (Quickshell.screens[0]?.name ?? "");
        screenSel = panelOutput;
        windowSel = null;
        const last = lastRegion && screenOf(lastRegion.out) ? lastRegion : null;
        if (last) {
            region = last;
        } else {
            const s = screenOf(panelOutput);
            const w = Math.round((s?.width ?? 800) / 2), h = Math.round((s?.height ?? 600) / 2);
            region = { out: panelOutput, x: Math.round(((s?.width ?? 800) - w) / 2),
                       y: Math.round(((s?.height ?? 600) - h) / 2), w, h };
        }
        open = true;
    }

    function capture() {
        let t = null;
        if (mode === 0 && region.out && region.w >= 2 && region.h >= 2)
            t = { kind: "region", out: region.out, x: region.x, y: region.y, w: region.w, h: region.h };
        else if (mode === 1 && screenOf(screenSel)) {
            const s = screenOf(screenSel);
            t = { kind: "screen", out: screenSel, x: 0, y: 0, w: s.width, h: s.height };
        } else if (mode === 2 && windowShown) {
            const w = windowShown;
            t = { kind: "window", out: w.out, x: w.x, y: w.y, w: w.w, h: w.h };
        }
        if (!t) return;
        const sw = screenOf(t.out)?.width ?? t.w;
        if (mode === 0) lastRegion = region;
        for (const k of ["x", "y", "w", "h"]) t[k] = Math.round(t[k]);
        const answer = [t.kind, t.out, t.x, t.y, t.w, t.h, sw].join(" ");
        open = false;
        if (video) {
            videoAnswer = `video ${answer} ${Recorder.sound} ${Recorder.pointer}`;
            Recorder.begin(t);
        } else {
            reply(0, `photo ${answer}`);
        }
    }

    property string videoAnswer: ""
    Connections {
        target: Recorder
        function onGo() { root.reply(0, root.videoAnswer); }
        function onCancelled() { root.reply(1, ""); }
    }

    function toggleVideo() {
        if (Recorder.recording) return;     // one at a time
        video = !video;
        options = false;
    }

    function cancel() {
        if (mode === 0 && region.w >= 2) lastRegion = region;
        reply(1, "");
        open = false;
    }

    // Visible windows, output-relative and clamped, topmost (floating /
    // special workspace) first so hit-testing finds what's actually on top.
    readonly property var windows: {
        if (!open || !Compositor.isHyprland) return [];
        // Depend on the app list: it loads lazily, and the icon lookup below
        // isn't reactive, so this re-runs once it's in (fresh Quickshell).
        const apps = DesktopEntries.applications.values.length;
        const res = [];
        for (const m of Hyprland.monitors.values) {
            const s = screenOf(m.name);
            if (!s) continue;
            const special = m.lastIpcObject?.specialWorkspace?.id ?? 0;
            const shown = [m.activeWorkspace?.id ?? 0, special].filter(id => id !== 0);
            for (const t of Hyprland.toplevels.values) {
                const o = t.lastIpcObject;
                if (!o?.at || !o?.size || o.hidden === true || o.mapped === false) continue;
                if (!shown.includes(o.workspace?.id)) continue;
                const x0 = Math.max(0, o.at[0] - s.x), y0 = Math.max(0, o.at[1] - s.y);
                const x1 = Math.min(s.width, o.at[0] - s.x + o.size[0]);
                const y1 = Math.min(s.height, o.at[1] - s.y + o.size[1]);
                if (x1 - x0 < 2 || y1 - y0 < 2) continue;
                const entry = DesktopEntries.heuristicLookup(o.class ?? "");
                res.push({ out: m.name, x: x0, y: y0, w: x1 - x0, h: y1 - y0,
                           top: !!o.floating || o.workspace?.id === special,
                           active: t.activated,
                           title: o.title || o.class || "",
                           icon: entry?.icon ? Quickshell.iconPath(entry.icon, true) : "" });
            }
        }
        return res.sort((a, b) => b.top - a.top);
    }

    // Keep the selection across recomputes (toplevel refreshes make new
    // objects): same geometry = same window. Nothing yet: the focused one.
    onWindowsChanged: {
        const s = windowSel;
        const same = s ? windows.find(w => w.out === s.out && w.x === s.x && w.y === s.y
                                           && w.w === s.w && w.h === s.h) : null;
        windowSel = same ?? windows.find(w => w.active) ?? windows[0] ?? null;
    }

    function windowAt(out, x, y) {
        return windows.find(w => w.out === out && x >= w.x && x < w.x + w.w
                                 && y >= w.y && y < w.y + w.h) ?? null;
    }

    Variants {
        model: Quickshell.screens
        ScreenshotLayer { ctl: root }
    }
}
