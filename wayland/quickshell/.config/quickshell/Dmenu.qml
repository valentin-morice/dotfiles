import QtQuick
import Quickshell
import Quickshell.Io

// Quickshell side of ~/.local/bin/qs-dmenu, the drop-in for `rofi -dmenu`.
// qs-dmenu writes the menu rows to a file, makes a FIFO for the answer and
// calls `qs ipc call dmenu run …`; this shows the Picker and writes back
//
//   line 1: 0 (picked) | 1 (cancelled)
//   line 2: the answer — the row's text, its index (-format i), or the typed
//           text (custom entry / -password)
//
// Rows may carry rofi's icon extension, "text\0icon\x1f<path or icon name>"
// (rofi-clip's thumbnails). A leading numeric id + tab ("123\tpreview",
// cliphist) is hidden from display but still returned, and such clipboard
// rows are tidied (clipRow): images read "Image" with their size and format
// on the right instead of cliphist's "[[ binary data … ]]", text clips get a
// text icon so every row lines up.
Scope {
    id: root

    required property Picker picker

    function iconSource(v) {
        if (!v) return "";
        if (v.startsWith("/")) return "file://" + v;
        return Quickshell.iconPath(v, true);
    }

    // -markup-rows: the dotfiles' menus send Pango rows like
    //   <span font_family='Material Symbols Outlined' …>GLYPH</span>  Label   <span alpha='36000'>detail</span>
    // Map them onto the Picker's row: glyph → icon, alpha span → sub, rest → text.
    function unescapeMarkup(s) {
        return s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"')
                .replace(/&#39;|&apos;/g, "'").replace(/&amp;/g, "&");
    }
    function fromMarkup(m) {
        let icon = "", sub = "";
        m = m.replace(/<span[^>]*Material Symbols[^>]*>([^<]*)<\/span>/, (_, g) => { icon = g; return ""; });
        m = m.replace(/<span[^>]*alpha=[^>]*>([^<]*)<\/span>/, (_, d) => { sub = unescapeMarkup(d); return ""; });
        const text = unescapeMarkup(m.replace(/<[^>]*>/g, "")).replace(/\s+/g, " ").trim();
        return { text, sub: sub.trim(), icon };
    }

    // cliphist preview -> Picker row. Thumbnails stay; the generic icon names
    // rofi-clip sends for the rest become Material glyphs.
    function clipRow(preview, raw, image) {
        const bin = preview.match(/^\[\[ binary data ([\d.]+ \w+) (\w+) (\d+)x(\d+) \]\]$/);
        if (bin) return { text: "Image", sub: `${bin[3]} × ${bin[4]} ${bin[2].toUpperCase()}, ${bin[1]}`,
                          raw, image: image.startsWith("file://") ? image : "", icon: "image" };
        const other = preview.match(/^\[\[ binary data (.*) \]\]$/);
        if (other) return { text: "Data", sub: other[1], raw, image: "", icon: "draft" };
        return { text: preview.replace(/\s+/g, " ").trim(), raw, image: "", icon: "notes" };
    }

    function parseRows(text, markup) {
        const lines = text.split("\n");
        if (lines.length && lines[lines.length - 1] === "") lines.pop();
        return lines.map(line => {
            const nul = line.indexOf("\u0000");
            const raw = nul >= 0 ? line.slice(0, nul) : line;
            let image = "";
            if (nul >= 0) {
                const f = line.slice(nul + 1).split("\u001f");
                for (let i = 0; i + 1 < f.length; i += 2) if (f[i] === "icon") image = iconSource(f[i + 1]);
            }
            if (markup) return Object.assign(fromMarkup(raw), { raw: raw, image: image });
            const tab = raw.indexOf("\t");
            if (tab > 0 && /^\d+$/.test(raw.slice(0, tab))) return root.clipRow(raw.slice(tab + 1), raw, image);
            return { text: raw, raw: raw, image: image };
        });
    }

    function reply(out, status, answer) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n%s\\n" "$1" "$2" > "$3"',
                                 "sh", String(status), answer, out]);
    }

    // One request at a time; a new one cancels the previous (its script exits 1).
    property string pendingOut: ""

    function run(prompt, itemsPath, out, flags) {
        if (pendingOut !== "") reply(pendingOut, 1, "");
        pendingOut = out;
        const f = flags.split(",");
        const opt = k => f.includes(k);
        const num = (k, d) => parseInt((f.find(x => x.startsWith(k + "=")) ?? "").slice(k.length + 1)) || d;
        const selected = num("selected", 0);
        // -mesg text sits next to the rows file (written by qs-dmenu).
        mesgFile.path = opt("mesg") ? itemsPath.replace(/rows$/, "mesg") : "";
        reader.path = "";
        reader.path = itemsPath;
        reader.request = { prompt, out, selected,
                           password: opt("password"), index: opt("index"), custom: !opt("nocustom"),
                           markup: opt("markup"), cards: num("cards", 0),
                           message: opt("mesg") ? mesgFile.text() : "" };
        reader.reload();
    }

    FileView { id: mesgFile; blockLoading: true; printErrors: false }

    FileView {
        id: reader
        property var request: null
        blockLoading: true
        printErrors: false
        onLoaded: {
            const req = request;
            if (!req) return;
            request = null;
            const rows = req.password ? [] : root.parseRows(text(), req.markup);
            root.picker.show({
                prompt: req.prompt,
                items: rows,
                selected: req.selected,
                password: req.password,
                custom: req.custom && !req.cards,
                cards: req.cards,
                message: req.message,
                onAccept: (item, query) => {
                    root.pendingOut = "";
                    if (item) root.reply(req.out, 0, req.index ? String(item.index) : item.raw);
                    else root.reply(req.out, 0, query);
                },
                onCancel: () => { root.pendingOut = ""; root.reply(req.out, 1, ""); },
            });
        }
        onLoadFailed: {
            if (request) { root.reply(request.out, 1, ""); root.pendingOut = ""; request = null; }
        }
    }
}
