import QtQuick
import Quickshell
import Quickshell.Io

// App launcher ($mod+d, was `rofi -show drun`). Lists visible .desktop apps
// in the Picker; matches name, generic name and keywords (rofi's
// drun-match-fields). Most-launched apps come first, like rofi's drun history,
// counted in ~/.local/state/quickshell/by-shell/…/launcher-usage.json.
// A calculation ("2*19", "=sqrt(2)"; Calc.qml) shows its result as the top
// row; Enter copies it.
Scope {
    id: root

    required property Picker picker

    property var usage: ({})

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
        const apps = DesktopEntries.applications.values
            .filter(e => !e.noDisplay)
            .sort((a, b) => ((usage[b.id] ?? 0) - (usage[a.id] ?? 0)) || a.name.localeCompare(b.name));
        picker.show({
            prompt: "Search apps",
            items: apps.map(e => ({
                text: e.name,
                sub: e.genericName && e.genericName !== e.name ? e.genericName : "",
                image: iconFor(e),
                icon: "apps",
                keywords: `${e.genericName ?? ""} ${(e.keywords ?? []).join(" ")}`,
                data: e,
            })),
            extra: q => {
                const r = Calc.result(q);
                return r === "" ? [] : [{ text: r, sub: "Copy result", icon: "calculate", calc: true }];
            },
            onAccept: item => {
                if (item.calc) { Quickshell.execDetached(["wl-copy", "--", item.text]); return; }
                const e = item.data;
                const u = Object.assign({}, root.usage);
                u[e.id] = (u[e.id] ?? 0) + 1;
                root.usage = u;
                usageFile.setText(JSON.stringify(u));
                e.execute();
            },
        });
    }
}
