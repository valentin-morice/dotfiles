import QtQuick
import Quickshell
import Quickshell.Io

// App launcher ($mod+d, was `rofi -show drun`). Lists visible .desktop apps
// in the Picker; matches name, generic name and keywords (rofi's
// drun-match-fields). Most-launched apps come first, like rofi's drun history,
// counted in ~/.local/state/quickshell/by-shell/…/launcher-usage.json.
// A calculation ("2*19", "=sqrt(2)"; Calc.qml) shows its result as the top
// row; Enter copies it.
//
// Also in the list: "Emoji" and "Clipboard History", which open those pickers
// (emoji-picker, rofi-clip: $mod+period, $mod+c). ":" searches emoji right
// here (":fire"): Enter types the pick into the focused window and copies it.
Scope {
    id: root

    required property Picker picker

    property var usage: ({})
    property var emoji: []          // [{ glyph, name }], from `emoji-picker --list`

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"

    // Re-read on every open: cheap, and picks up unicode-emoji when installed.
    Process {
        id: emojiLister
        command: [root.bin + "emoji-picker", "--list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.emoji = text.split("\n").filter(l => l !== "").map(l => {
                    const sp = l.indexOf(" ");
                    return { glyph: l.slice(0, sp), name: l.slice(sp + 1) };
                });
            }
        }
    }

    // Launcher entries that aren't apps: they run their picker.
    readonly property var commands: [
        { id: "cmd:emoji", name: "Emoji", sub: "Emoji picker", icon: "mood",
          keywords: "emoji smiley emoticon symbols", exec: "emoji-picker" },
        { id: "cmd:clipboard", name: "Clipboard History", sub: "Clipboard", icon: "content_paste",
          keywords: "clipboard paste copy history cliphist", exec: "rofi-clip" },
    ]

    function emojiRows(q) {
        const terms = q.slice(1).toLowerCase().split(/\s+/).filter(t => t !== "");
        const hits = [];
        for (const e of emoji) {
            if (terms.every(t => e.name.includes(t))) hits.push(e);
            if (hits.length === 60) break;
        }
        return hits.map(e => ({ text: `${e.glyph}  ${e.name}`, glyph: e.glyph, emoji: true }));
    }

    function bump(id) {
        const u = Object.assign({}, root.usage);
        u[id] = (u[id] ?? 0) + 1;
        root.usage = u;
        usageFile.setText(JSON.stringify(u));
    }

    FileView {
        id: usageFile
        path: Quickshell.statePath("launcher-usage.json")
        printErrors: false
        onLoaded: { try { root.usage = JSON.parse(text()); } catch (e) { root.usage = {}; } }
    }

    function iconFor(entry) {
        const ic = entry.icon ?? "";
        if (ic === "") return "";
        if (ic.startsWith("/")) return "file://" + ic;
        return Quickshell.iconPath(ic, true);
    }

    function open() {
        emojiLister.running = true;
        const apps = DesktopEntries.applications.values
            .filter(e => !e.noDisplay)
            .map(e => ({
                id: e.id,
                text: e.name,
                sub: e.genericName && e.genericName !== e.name ? e.genericName : "",
                image: iconFor(e),
                icon: "apps",
                keywords: `${e.genericName ?? ""} ${(e.keywords ?? []).join(" ")}`,
                data: e,
            }));
        const cmds = commands.map(c => ({
            id: c.id, text: c.name, sub: c.sub, icon: c.icon, keywords: c.keywords, command: c,
        }));
        const items = apps.concat(cmds)
            .sort((a, b) => ((usage[b.id] ?? 0) - (usage[a.id] ?? 0)) || a.text.localeCompare(b.text));
        picker.show({
            prompt: "Search apps, or : for emoji",
            items: items,
            extra: q => {
                if (q.startsWith(":")) return root.emojiRows(q);
                const r = Calc.result(q);
                return r === "" ? [] : [{ text: r, sub: "Copy result", icon: "calculate", calc: true }];
            },
            onAccept: item => {
                if (item.calc) { Quickshell.execDetached(["wl-copy", "--", item.text]); return; }
                if (item.emoji) {
                    // Copy, then type it once the picker has handed keyboard
                    // focus back to the window (as emoji-picker does).
                    Quickshell.execDetached(["sh", "-c",
                        'printf %s "$1" | wl-copy; sleep 0.15; command -v wtype >/dev/null && wtype "$1"',
                        "sh", item.glyph]);
                    return;
                }
                root.bump(item.id);
                if (item.command) Quickshell.execDetached([root.bin + item.command.exec]);
                else item.data.execute();
            },
        });
    }
}
