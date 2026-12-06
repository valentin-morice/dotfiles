import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// App switcher, macOS Cmd+Tab style (Hyprland only):
//
//   ┌──────────────────────────────────────┐
//   │  [ghostty]  [firefox]  [codium]  …   │   apps, most recently used first
//   │      ••                              │   one dot per window, when 2+
//   │              Firefox                 │   name under the selected one
//   │  ┌────────────────────────────────┐  │
//   │  │ GitHub — Mozilla Firefox     2 │  │   ↓: the selected app's windows,
//   │  │ Docs — Mozilla Firefox       1 │  │   most recent first (+ workspace)
//   │  └────────────────────────────────┘  │
//   └──────────────────────────────────────┘
//
// Hold $mod and tap Tab: the selection starts on the previous app, each Tab
// moves right (Shift+Tab back), letting go of $mod switches to that app's most
// recent window. A quick tap flips to the previous app without the card ever
// showing (showDelay). Grouped by app like macOS: one icon per class. Windows
// on special workspaces (the dropdown terminal, the scratchpad) are left out.
//
// Several windows of one app: $mod+↓ (or j) opens the selected app's window
// list, like ↓ in macOS's switcher. Tab / ↓ / ↑ (j / k) then move through the
// windows, ↑ past the top closes the list again, ← / → (h / l) go back to
// picking apps; letting go of $mod switches to the highlighted window. On the
// current app the list starts on its SECOND window: the one you came for.
//
// The pointer works too: moving over an icon or a window row selects it, a
// click switches.
//
// Driven by hyprland.lua over socket2, not IPC: $mod+Tab sends the custom
// event "switcher next" and enters the "switcher" submap, whose keys send
// "switcher <step>"; letting go of $mod sends "switcher commit". Events arrive
// in the order Hyprland sent them, so a fast tap can't deliver the commit
// before the first step. The submap ending without a commit (= $mod+Escape)
// cancels.
//
// Never takes keyboard focus: the keys are Hyprland binds, so the focused app
// isn't disturbed while you pick.
PanelWindow {
    id: root

    property bool active: false     // a switch is in progress
    property bool shown: false      // the card is up (after showDelay)
    property int index: 0           // app, unbounded; `sel` wraps it
    property bool expanded: false   // the selected app's window list is open
    property int winIndex: 0        // window in that list, unbounded; `winSel` wraps it
    property string submap: ""
    property var openScreen: null   // frozen at the first step: no hopping mid-fade

    readonly property int showDelay: 120

    // --- the app list ----------------------------------------------------------
    // From lastIpcObject (hyprctl clients), the only place Hyprland's focus
    // history is exposed. Kept fresh by refreshing on every focus change, so
    // it's already right on the first step (and refreshed again then).
    //   [{ key, cls, windows: [{ address, title, ws }] }]   both lists MRU-first
    readonly property var apps: {
        if (!active) return [];
        const wins = Hyprland.toplevels.values
            .map(t => t.lastIpcObject)
            .filter(o => o && o.address && o.mapped !== false
                         && !(o.workspace?.name ?? "").startsWith("special:"))
            .sort((a, b) => (a.focusHistoryID ?? 1e9) - (b.focusHistoryID ?? 1e9));
        const out = [], byKey = {};
        for (const o of wins) {
            const key = o.class || o.initialClass || o.address;
            if (!byKey[key]) {
                byKey[key] = { key: key, cls: o.class || o.initialClass || "", windows: [] };
                out.push(byKey[key]);
            }
            byKey[key].windows.push({ address: o.address, title: o.title || o.initialTitle || "",
                                      ws: o.workspace?.name ?? "" });
        }
        return out;
    }
    function wrap(i, n) { return n ? ((i % n) + n) % n : 0; }
    readonly property int sel: wrap(index, apps.length)
    readonly property var selApp: apps[sel] ?? null
    readonly property var windows: selApp?.windows ?? []
    readonly property int winSel: wrap(winIndex, windows.length)
    readonly property bool listOpen: expanded && windows.length > 1
    // What the list shows: the selected app's windows while open, and the
    // last ones while it closes, so the rows don't vanish (or turn into
    // another app's) mid-shrink.
    property var listModel: []
    function syncList() { if (listOpen) listModel = windows; }
    onListOpenChanged: syncList()
    onWindowsChanged: syncList()

    function begin() {
        Hyprland.refreshToplevels();
        openScreen = Compositor.focusedScreen;
        index = 0;
        expanded = false;
        active = true;
        showTimer.restart();
    }

    // Tab / Shift+Tab: windows while the list is open, apps otherwise.
    function step(dir) {
        if (!Compositor.isHyprland) return;
        if (!active) begin();
        if (listOpen) winIndex += dir;
        else index += dir;
    }

    // ← / →: always apps, closing the list.
    function stepApp(dir) {
        if (!active) return;
        expanded = false;
        index += dir;
    }

    function down() {
        if (!active || selApp === null || selApp.windows.length < 2) return;
        if (!expanded) {
            expanded = true;
            winIndex = sel === 0 ? 1 : 0;
            shown = true;               // asked for the list: show it now
        } else {
            winIndex += 1;
        }
    }

    function up() {
        if (!listOpen) return;
        if (winSel === 0) expanded = false;
        else winIndex -= 1;
    }

    function finish() {
        showTimer.stop();
        active = false;
        shown = false;
        expanded = false;
        // Unconditionally: `submap` only knows what happened since the
        // shell started, and a stale "switcher" submap swallows every bind.
        hypr('hl.dsp.submap("reset")');
    }

    function commit() {
        if (!active) return;
        const win = windows[listOpen ? winSel : 0];
        finish();
        if (win) hypr(`hl.dsp.focus({ window = "address:${win.address}" })`);
    }

    function cancel() { if (active) finish(); }

    function hypr(lua) { Quickshell.execDetached(["hyprctl", "dispatch", lua]); }

    function iconFor(cls) {
        DesktopEntries.applications.values;     // re-evaluate once the app scan lands
        const e = DesktopEntries.heuristicLookup(cls);
        return e?.icon ? Quickshell.iconPath(e.icon, true) : "";
    }
    function nameFor(cls) {
        DesktopEntries.applications.values;
        return DesktopEntries.heuristicLookup(cls)?.name || cls;
    }

    Timer {
        id: showTimer
        interval: root.showDelay
        onTriggered: if (root.active) root.shown = true
    }

    Connections {
        target: Compositor.isHyprland ? Hyprland : null
        function onRawEvent(event) {
            switch (event.name) {
            case "activewindowv2":
                Hyprland.refreshToplevels();
                break;
            case "submap":
                root.submap = event.data;
                if (event.data !== "switcher") root.cancel();
                break;
            case "custom":
                switch (event.data) {
                case "switcher next":   root.step(1); break;
                case "switcher prev":   root.step(-1); break;
                case "switcher right":  root.stepApp(1); break;
                case "switcher left":   root.stepApp(-1); break;
                case "switcher down":   root.down(); break;
                case "switcher up":     root.up(); break;
                case "switcher commit": root.commit(); break;
                }
                break;
            }
        }
    }

    // --- the card --------------------------------------------------------------
    readonly property int pad: 14
    readonly property int gap: 6
    readonly property int nameH: 26
    readonly property int rowH: 32
    readonly property int maxRows: 8
    readonly property int listW: 440
    // 88px cells, shrinking when there are too many apps for the screen.
    readonly property real cell: {
        const n = Math.max(1, apps.length);
        const avail = (openScreen?.width ?? 1920) * 0.9 - 2 * pad - (n - 1) * gap;
        return Math.min(88, Math.floor(avail / n));
    }

    // Arrives with a short fade (no scale or slide); goes at once on commit,
    // like macOS: the window you picked is what you should be looking at.
    property real progress: 0
    NumberAnimation on progress {
        id: arrive
        running: false
        to: 1
        duration: Theme.enterMs
        easing.type: Theme.enterCurve
    }
    onShownChanged: {
        if (shown) { progress = 0; arrive.restart(); }
        else { arrive.stop(); progress = 0; }
    }

    visible: shown
    screen: openScreen ?? Compositor.focusedScreen
    color: "transparent"
    // No anchors: layer-shell centres the surface on the output. Room for
    // the list both below AND above the closed card, open or not: the closed
    // card sits dead centre, and opening the list grows it downwards without
    // resizing (and so re-centring) the surface.
    readonly property real closedH: pad + cell + nameH + pad
    readonly property real listRoom: 8 + maxRows * rowH
    implicitWidth: Math.max(row.width + 2 * pad, listW + 2 * pad) + 64
    implicitHeight: closedH + 2 * listRoom + 64
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-switcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Only the card takes the pointer; the rest of the surface lets clicks
    // through to the windows under it.
    mask: Region { item: card }

    Sheet {
        progress: root.progress

        MultiEffect {
            source: card
            anchors.fill: card
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.45
            shadowBlur: 1.0
            shadowVerticalOffset: 6
            blurMax: 32
        }

        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            // Where the closed card sits centred; the icons stay put as the
            // list opens below them.
            y: (parent.height - root.closedH) / 2
            width: Math.max(row.width, root.listOpen ? root.listW : 0) + 2 * root.pad
            height: root.closedH + (root.listOpen ? 8 + list.height : 0)
            // The window list grows the card out of its bottom edge (and its
            // sides, when the list is wider than the icons) rather than
            // snapping it to size. Only while shown: the size the card
            // appears at isn't animated in from nothing.
            Behavior on width {
                enabled: root.shown
                NumberAnimation { duration: Theme.enterMs; easing.type: Theme.enterCurve }
            }
            Behavior on height {
                enabled: root.shown
                NumberAnimation { duration: Theme.enterMs; easing.type: Theme.enterCurve }
            }
            // Cuts the list off at the card's edge while it grows/shrinks.
            clip: true
            radius: Theme.radius + 6
            color: Theme.bg
            border.width: 1
            border.color: Theme.borderSoft

            Row {
                id: row
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.pad
                spacing: root.gap

                Repeater {
                    model: root.apps
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool selected: index === root.sel
                        width: root.cell
                        height: root.cell
                        radius: Theme.radius + 2
                        color: selected ? Theme.bgHover : "transparent"

                        Image {
                            id: icon
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -2
                            width: Math.round(root.cell * 0.68)
                            height: width
                            sourceSize: Qt.size(128, 128)
                            source: root.iconFor(tile.modelData.cls)
                            asynchronous: true
                            smooth: true
                            mipmap: true
                            visible: status === Image.Ready
                        }
                        // No icon found: the app's initial on a plain tile.
                        Rectangle {
                            anchors.fill: icon
                            visible: icon.status !== Image.Ready
                            radius: Theme.radius
                            color: Theme.bgSel
                            Label {
                                anchors.centerIn: parent
                                text: root.nameFor(tile.modelData.cls).charAt(0).toUpperCase()
                                color: Theme.fgSoft
                                px: Math.max(10, Math.round(icon.width * 0.45))
                                font.weight: Font.DemiBold
                            }
                        }

                        // One dot per window (up to 5) when there's more than one.
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 5
                            spacing: 3
                            visible: tile.modelData.windows.length > 1
                            Repeater {
                                model: Math.min(5, tile.modelData.windows.length)
                                delegate: Rectangle {
                                    width: 4
                                    height: 4
                                    radius: 2
                                    color: tile.selected ? Theme.fg : Theme.muted
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            // Select on real movement only: onEntered also fires
                            // when the card appears under a resting pointer.
                            onPositionChanged: if (root.sel !== tile.index) { root.expanded = false; root.index = tile.index; }
                            onClicked: { root.expanded = false; root.index = tile.index; root.commit(); }
                        }
                    }
                }
            }

            // The selected app's name, centred under its tile but kept inside
            // the card at either end.
            Label {
                id: name
                readonly property real centre: row.x + root.sel * (root.cell + root.gap) + root.cell / 2
                width: Math.min(implicitWidth, card.width - 2 * root.pad)
                x: Math.max(root.pad, Math.min(card.width - root.pad - width, centre - width / 2))
                y: root.pad + root.cell + 4
                height: root.nameH - 4
                text: root.selApp ? root.nameFor(root.selApp.cls) : ""
                color: Theme.fg
                font.weight: Font.DemiBold
            }

            // The selected app's windows ($mod+↓).
            ListView {
                id: list
                // Stays up while the card shrinks back over it, fading out.
                visible: card.height > root.closedH + 0.5
                opacity: root.listOpen ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: Theme.enterMs; easing.type: Theme.enterCurve }
                }
                x: root.pad
                y: root.pad + root.cell + root.nameH + 8
                width: card.width - 2 * root.pad
                height: Math.min(count, root.maxRows) * root.rowH
                clip: true
                interactive: false
                model: root.listModel
                currentIndex: root.winSel
                highlightFollowsCurrentItem: false
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

                delegate: Rectangle {
                    id: winRow
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === root.winSel
                    width: list.width
                    height: root.rowH
                    radius: Theme.radiusRow
                    color: selected ? Theme.bgHover : "transparent"

                    Label {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: wsLabel.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: winRow.modelData.title || root.nameFor(root.selApp?.cls ?? "")
                        color: winRow.selected ? Theme.fg : Theme.fgSoft
                    }
                    // Its workspace, as on the bar.
                    Label {
                        id: wsLabel
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: winRow.modelData.ws
                        dim: true
                        px: Theme.textSmall
                        font.family: Theme.fontMono
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onPositionChanged: root.winIndex = winRow.index
                        onClicked: { root.winIndex = winRow.index; root.commit(); }
                    }
                }
            }
        }
    }
}
