import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Screen-share picker for xdg-desktop-portal-hyprland, replacing the stock
// hyprland-share-picker. ~/.local/bin/qs-share-picker (the portal's
// custom_picker_binary) writes the portal's lists into a request dir, calls
// `qs ipc call sharepicker run <dir>`, and blocks on <dir>/answer (a FIFO):
// line 1 status (0 = picked), line 2 the selection ("screen:eDP-1",
// "window:<handle>", or "region": the script then runs slurp itself).
//
//   ▣ Share Screen                              [ Screens | Windows ]
//   ─────────────────────────────────────────────────────────────────
//   ╭──────────────────────────╮   ╭──────────────────────────╮
//   │       live preview       │   │  still (picker's screen) │
//   ╰──────────────────────────╯   ╰──────────────────────────╯
//    ▀▀ L24i-4A                 ●    ▄▄ Built-in display
//       1920×1080 · top                 1920×1200 · bottom
//   ─────────────────────────────────────────────────────────────────
//   Select Region…                               [Cancel] [Share]
//
// Screens sit side by side at equal size whatever the arrangement; the mini
// layout icon (this screen filled) + "top/left/…" say where each one is, and
// hovering a tile puts its name on the real monitor (ShareIdentify.qml). The screen
// the picker opens on gets a grim still taken just before it appears, so its
// preview doesn't show the picker inside itself; the rest are live.
// Click selects, double-click / Return shares, Esc / outside cancels.
Dialog {
    id: root
    cardWidth: 760
    animateHeight: true     // tab switch: tabArea below absorbs the glide

    property int tab: 0
    property string selection: ""       // "screen:<name>" | "window:<handle>"
    property string hoverScreen: ""     // output name the pointer is over
    property var screens: []            // [{name, x, y, w, h, label, where, screen}]
    property var windows: []            // [{handle, cls, title, toplevel, icon}]
    property string pendingOut: ""
    property string stillOutput: ""     // the screen the picker covers
    property string stillUrl: ""        // its grim still ("" = use live)

    readonly property int cols: tab === 0 ? Math.max(1, Math.min(screens.length, 3)) : 3

    // Tab switch: the incoming tab slides 16px in from the side it comes
    // from while fading up; the card's height glides (see tabArea).
    property real enter: 1
    property int dir: 1
    property int prevTab: 0
    onTabChanged: {
        dir = tab > prevTab ? 1 : -1;
        prevTab = tab;
        if (open) tabIn.restart(); else enter = 1;
    }
    NumberAnimation {
        id: tabIn
        target: root; property: "enter"
        from: 0; to: 1
        duration: 220; easing.type: Easing.OutCubic
    }

    // --- request / reply --------------------------------------------------
    function reply(status, answer) {
        if (pendingOut === "") return;
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n%s\\n" "$1" "$2" > "$3"',
                                 "sh", String(status), answer, pendingOut]);
        pendingOut = "";
    }

    function run(dir) {
        reply(1, "");                   // a newer request cancels an older one
        pendingOut = dir + "/answer";
        if (Compositor.isHyprland) Hyprland.refreshToplevels();
        outFile.path = dir + "/outputs";
        winFile.path = dir + "/windows";
        screens = parseOutputs(outFile.text());
        windows = parseWindows(winFile.text());
        tab = 0;
        const focused = screens.find(s => s.name === Compositor.focusedOutput) ?? screens[0];
        selection = focused ? "screen:" + focused.name : "";
        hoverScreen = "";

        // Still of the screen we're about to cover, then open (or open anyway
        // if grim is slow or missing: that tile then falls back to live).
        stillOutput = Compositor.focusedOutput;
        stillUrl = "";
        const path = dir + "/still.jpg";
        still.target = "file://" + path;
        still.command = ["grim", "-t", "jpeg", "-q", "85", "-s", "0.4", "-o", stillOutput, path];
        still.running = true;
        stillTimeout.restart();
    }

    function show() {
        stillTimeout.stop();
        if (pendingOut !== "") open = true;
    }

    Process {
        id: still
        property string target
        onExited: code => {
            if (code === 0) root.stillUrl = target;
            root.show();
        }
    }
    Timer { id: stillTimeout; interval: 600; onTriggered: root.show() }

    function share() {
        if (selection === "") return;
        reply(0, selection);
        open = false;
    }
    function region() { reply(0, "region"); open = false; }
    onDismissed: { reply(1, ""); open = false; }
    onHidden: stillUrl = ""

    FileView { id: outFile; blockLoading: true; printErrors: false }
    FileView { id: winFile; blockLoading: true; printErrors: false }

    // <len>:<name>:<x>:<y>:<w>:<h>; — the length prefix guards names with ':'.
    function parseOutputs(text) {
        const out = [];
        let s = text ?? "";
        while (s.length) {
            const c = s.indexOf(":");
            if (c < 0) break;
            const len = parseInt(s.slice(0, c));
            const name = s.slice(c + 1, c + 1 + len);
            s = s.slice(c + 2 + len);
            const end = s.indexOf(";");
            const [x, y, w, h] = (end < 0 ? s : s.slice(0, end)).split(":").map(Number);
            s = end < 0 ? "" : s.slice(end + 1);
            if (!name || !(w > 0) || !(h > 0)) continue;
            const scr = Quickshell.screens.find(q => q.name === name) ?? null;
            out.push({ name, x, y, w, h, screen: scr, label: screenLabel(name, scr), where: "" });
        }
        // Where each sits in the arrangement: the dominant axis of its
        // centre's offset from the layout's centre.
        if (out.length > 1) {
            const bx0 = Math.min(...out.map(o => o.x)), by0 = Math.min(...out.map(o => o.y));
            const bw = Math.max(...out.map(o => o.x + o.w)) - bx0;
            const bh = Math.max(...out.map(o => o.y + o.h)) - by0;
            for (const o of out) {
                const dx = (o.x + o.w / 2 - bx0 - bw / 2) / bw;
                const dy = (o.y + o.h / 2 - by0 - bh / 2) / bh;
                o.where = Math.max(Math.abs(dx), Math.abs(dy)) < 0.1 ? "centre"
                        : Math.abs(dy) > Math.abs(dx) ? (dy < 0 ? "top" : "bottom")
                        : (dx < 0 ? "left" : "right");
            }
        }
        return out;
    }

    function screenLabel(name, scr) {
        if (name.startsWith("eDP")) return "Built-in display";
        const model = scr?.model ?? "";
        return model && !/^0x/i.test(model) ? model : name;
    }

    // <handle>[HC>]<class>[HT>]<title>[HE>]<hyprland address, decimal>[HA>]
    function parseWindows(text) {
        const tops = Compositor.isHyprland ? Hyprland.toplevels.values : [];
        return (text ?? "").split("[HA>]").filter(e => e.includes("[HC>]")).map(e => {
            const [handle, rest1] = e.split("[HC>]");
            const [cls, rest2] = (rest1 ?? "").split("[HT>]");
            const [title, addr] = (rest2 ?? "").split("[HE>]");
            const a = Number(addr);
            const top = a ? tops.find(t => parseInt(t.address, 16) === a) : null;
            const entry = DesktopEntries.heuristicLookup(cls ?? "");
            return {
                handle, cls, title: title || cls,
                toplevel: top?.wayland ?? null,
                icon: entry?.icon ? Quickshell.iconPath(entry.icon, true) : ""
            };
        });
    }

    // --- header -------------------------------------------------------------
    Item {
        focus: true
        implicitHeight: 0
        Keys.onReturnPressed: root.share()
        Keys.onEnterPressed: root.share()
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: implicitHeight    // pinned while the card glides
        spacing: 10
        Icon {
            name: "screen_share"
            size: 20
            color: Theme.accent
        }
        Label {
            text: "Share Screen"
            color: Theme.fg
            px: Theme.textBody + 1
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        Segmented {
            options: ["Screens", "Windows"]
            current: root.tab
            onSelected: i => root.tab = i
        }
    }

    Separator { Layout.topMargin: 14; Layout.bottomMargin: 16 }

    // --- tabs -------------------------------------------------------------------
    // One clipping area for both tabs. On a switch the card glides to the new
    // height (Dialog animateHeight) and this area takes the difference, so the
    // header and footer stay put. 4px inset: room for the selection ring,
    // which sits 4px outside a tile. The incoming tab slides 16px in from the
    // side it comes from while fading up.
    Item {
        id: tabArea
        readonly property int pad: 4
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 0
        Layout.preferredHeight: (root.tab === 0 ? screensGrid.implicitHeight : winBox.implicitHeight) + 2 * pad
        clip: true

        Item {
            x: tabArea.pad
            y: tabArea.pad
            width: tabArea.width - 2 * tabArea.pad
            opacity: root.enter
            transform: Translate { x: (1 - root.enter) * 16 * root.dir }

            // --- screens --------------------------------------------------------------
            GridLayout {
                id: screensGrid
                visible: root.tab === 0
                width: parent.width
                columns: root.cols
                columnSpacing: 20
                rowSpacing: 18

                Repeater {
                    model: root.tab === 0 ? root.screens : []
                    delegate: ColumnLayout {
                        id: tile
                        required property var modelData
                        readonly property string key: "screen:" + modelData.name
                        readonly property bool selected: root.selection === key
                        readonly property bool useStill: root.stillUrl !== "" && modelData.name === root.stillOutput
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 10

                        // 16:10 box; the screen's own aspect fitted inside it.
                        Item {
                            id: box
                            Layout.fillWidth: true
                            implicitHeight: width * 10 / 16
                            readonly property real ar: tile.modelData.w / tile.modelData.h
                            readonly property real fw: Math.min(width, height * ar)

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: Theme.radiusRow
                                color: Theme.bgSel
                                Item {
                                    anchors.centerIn: parent
                                    width: box.fw
                                    height: box.fw / box.ar
                                    // Previews fade in as their first frame lands.
                                    ScreencopyView {
                                        anchors.fill: parent
                                        visible: !tile.useStill
                                        captureSource: root.open && !tile.useStill ? tile.modelData.screen : null
                                        live: root.open
                                        constraintSize: Qt.size(width, height)
                                        opacity: hasContent ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: 240 } }
                                    }
                                    Image {
                                        anchors.fill: parent
                                        visible: tile.useStill
                                        source: tile.useStill ? root.stillUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        opacity: status === Image.Ready ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: 240 } }
                                    }
                                }
                            }
                            // Selection ring (accent) / hover ring (soft); instant, no animation.
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -4
                                radius: Theme.radiusRow + 4
                                color: "transparent"
                                border.width: 1
                                border.color: Theme.borderMed
                                opacity: hover.hovered && !tile.selected ? 1 : 0
                            }
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -4
                                radius: Theme.radiusRow + 4
                                color: "transparent"
                                border.width: 2
                                border.color: Theme.accent
                                opacity: tile.selected ? 1 : 0
                            }
                            HoverHandler {
                                id: hover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: {
                                    if (hovered) root.hoverScreen = tile.modelData.name;
                                    else if (root.hoverScreen === tile.modelData.name) root.hoverScreen = "";
                                }
                            }
                            TapHandler {
                                id: tap
                                onTapped: root.selection = tile.key
                                onDoubleTapped: { root.selection = tile.key; root.share(); }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 2
                            Layout.rightMargin: 2
                            spacing: 10

                            // Mini arrangement: every screen outlined, this one filled.
                            Item {
                                id: mini
                                visible: root.screens.length > 1
                                Layout.alignment: Qt.AlignTop
                                Layout.topMargin: 2
                                implicitWidth: 24
                                implicitHeight: 24
                                readonly property real x0: Math.min(...root.screens.map(s => s.x))
                                readonly property real y0: Math.min(...root.screens.map(s => s.y))
                                readonly property real k: Math.min(
                                    width / (Math.max(...root.screens.map(s => s.x + s.w)) - x0),
                                    height / (Math.max(...root.screens.map(s => s.y + s.h)) - y0))
                                Repeater {
                                    model: root.screens
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool me: modelData.name === tile.modelData.name
                                        x: (modelData.x - mini.x0) * mini.k + 1
                                        y: (modelData.y - mini.y0) * mini.k + 1
                                        width: modelData.w * mini.k - 2
                                        height: modelData.h * mini.k - 2
                                        radius: 2
                                        color: me ? (tile.selected ? Theme.accent : Theme.fgSoft) : Theme.bg
                                        border.width: me ? 0 : 1
                                        border.color: Theme.mutedDim
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Label {
                                    Layout.fillWidth: true
                                    text: tile.modelData.label
                                    color: Theme.fg
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: `${tile.modelData.w}×${tile.modelData.h}`
                                          + (tile.modelData.where ? ` · ${tile.modelData.where}` : "")
                                    color: Theme.mutedDim
                                    px: Theme.textSmall
                                }
                            }
                        }
                    }
                }
            }

            // --- windows ----------------------------------------------------------------
            ColumnLayout {
                id: winBox
                visible: root.tab === 1
                width: parent.width
                spacing: 0

                EmptyState {
                    visible: root.windows.length === 0
                    icon: "web_asset_off"
                    text: "No windows to share"
                }
                Flickable {
                    visible: root.windows.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(grid.implicitHeight, 430)
                    contentHeight: grid.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    GridLayout {
                        id: grid
                        width: parent.width
                        columns: 3
                        columnSpacing: 16
                        rowSpacing: 16

                        Repeater {
                            model: root.tab === 1 ? root.windows : []
                            delegate: ColumnLayout {
                                id: card
                                required property var modelData
                                readonly property string key: "window:" + modelData.handle
                                readonly property bool selected: root.selection === key
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.alignment: Qt.AlignTop
                                spacing: 8

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: width * 10 / 16

                                    ClippingRectangle {
                                        anchors.fill: parent
                                        radius: Theme.radiusRow
                                        color: Theme.bgSel
                                        ScreencopyView {
                                            anchors.fill: parent
                                            anchors.margins: 6
                                            captureSource: root.open ? card.modelData.toplevel : null
                                            live: root.open
                                            constraintSize: Qt.size(width, height)
                                            opacity: hasContent ? 1 : 0
                                            Behavior on opacity { NumberAnimation { duration: 240 } }
                                        }
                                        // No preview (not mapped to a Hyprland window): the app icon.
                                        Image {
                                            visible: !card.modelData.toplevel && card.modelData.icon !== ""
                                            anchors.centerIn: parent
                                            source: card.modelData.icon
                                            sourceSize: Qt.size(48, 48)
                                        }
                                    }
                                    // Selection ring (accent) / hover ring (soft); instant, no animation.
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        radius: Theme.radiusRow + 4
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Theme.borderMed
                                        opacity: cardHover.hovered && !card.selected ? 1 : 0
                                        }
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        radius: Theme.radiusRow + 4
                                        color: "transparent"
                                        border.width: 2
                                        border.color: Theme.accent
                                        opacity: card.selected ? 1 : 0
                                    }
                                    HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        id: cardTap
                                        onTapped: root.selection = card.key
                                        onDoubleTapped: { root.selection = card.key; root.share(); }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 2
                                    spacing: 7
                                    Image {
                                        visible: card.modelData.icon !== ""
                                        source: card.modelData.icon
                                        sourceSize: Qt.size(16, 16)
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: card.modelData.title
                                        elide: Text.ElideRight
                                        px: Theme.textSmall
                                        color: card.selected ? Theme.fg : Theme.fgSoft
                                        font.weight: card.selected ? Font.DemiBold : Font.Normal
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- footer -------------------------------------------------------------------
    Separator { Layout.topMargin: 16; Layout.bottomMargin: 14 }

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: implicitHeight    // pinned: rides the card's bottom edge
        spacing: 8
        DialogButton { text: "Select Region…"; onClicked: root.region() }
        Item { Layout.fillWidth: true }
        DialogButton { text: "Cancel"; onClicked: root.dismissed() }
        DialogButton {
            text: "Share"
            primary: true
            enabled: root.selection !== ""
            onClicked: root.share()
        }
    }
}
