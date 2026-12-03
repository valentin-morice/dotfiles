import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Mission Control (Hyprland), in two levels like macOS:
//
//   ┌[1]┐ ┌[2]┐ ┌[3]┐ [+]        strip: this monitor's workspaces, small, with
//                               mini previews; drop targets; "+" = next free
//   ┌──────────┐ ┌──────────┐
//   │  window  │ │  window  │   the shown workspace's windows, large and
//   └──────────┘ └──────────┘   spread out, each labelled icon + title
//    Ghostty  ~   Firefox  Docs
//
// Shown workspace = the current one; hovering a strip card shows that one.
//   click a window        focus it        click a card    go to that workspace
//   drag a window         onto a card (or "+") to move it there
//   1-9                   go to that workspace            Esc / outside  close
//
// Opened by `qs ipc call overview toggle` (Hyprland: 3-finger swipe up,
// $mod+o). Previews are live (screencopy) only while it's open.
PanelWindow {
    id: root

    property bool open: false
    function toggle() {
        if (!Compositor.isHyprland) return;
        if (!open) {
            Hyprland.refreshToplevels();
            shownWs = mon?.activeWorkspace ?? null;
        }
        open = !open;
    }

    // Focus changes are sent only once the overview has fully closed: while
    // open it holds the keyboard, and when it unmaps Hyprland hands focus back
    // to the previously focused window, which undid a focus sent at the same
    // moment (clicking the other half of a split "did nothing").
    property string pending: ""
    function hypr(lua) { Quickshell.execDetached(["hyprctl", "dispatch", lua]); }
    function closeThen(lua) { pending = lua; open = false; }
    function focusWindow(addr) { closeThen(`hl.dsp.focus({ window = "address:${addr}" })`); }
    function focusWorkspace(id) { closeThen(`hl.dsp.focus({ workspace = ${id} })`); }
    function moveWindow(addr, id) {
        hypr(`hl.dsp.window.move({ window = "address:${addr}", workspace = ${id}, follow = false })`);
        refresh.restart();
    }
    Timer { id: refresh; interval: 150; onTriggered: Hyprland.refreshToplevels() }

    readonly property var mon: Hyprland.focusedMonitor
    readonly property var workspaces: Hyprland.workspaces.values
        .filter(w => w.id > 0 && w.monitor === mon)
        .sort((a, b) => a.id - b.id)
    property var shownWs: null

    function windowsOn(ws) {
        return Hyprland.toplevels.values.filter(t => t.workspace === ws && (t.lastIpcObject?.size?.[0] ?? 0) > 0);
    }
    readonly property var shownWindows: shownWs ? windowsOn(shownWs) : []

    readonly property int nextFree: {
        const used = Hyprland.workspaces.values.map(w => w.id);
        for (let i = 1; i <= 9; i++) if (!used.includes(i)) return i;
        return 0;
    }

    function iconFor(cls) {
        const e = DesktopEntries.heuristicLookup(cls ?? "");
        return e?.icon ? Quickshell.iconPath(e.icon, true) : "";
    }
    function nameFor(cls) { return DesktopEntries.heuristicLookup(cls ?? "")?.name || cls || ""; }

    // --- geometry -------------------------------------------------------------
    readonly property real stripH: 120
    readonly property real stripCardW: mon ? stripH * mon.width / mon.height : stripH * 1.6
    readonly property real stripScale: mon ? stripCardW / mon.width : 0.1
    readonly property real stripTop: 48

    // Large-window area below the strip.
    readonly property real areaX: 80
    readonly property real areaY: stripTop + stripH + 40 + 26 + 24
    readonly property real areaW: width - 2 * areaX
    readonly property real areaH: height - areaY - 56
    readonly property int cols: Math.max(1, Math.ceil(Math.sqrt(shownWindows.length)))
    readonly property int rows: Math.max(1, Math.ceil(shownWindows.length / cols))
    readonly property real cellW: areaW / cols
    readonly property real cellH: areaH / rows

    // Packed rows: each window sized by the row height (never upscaled), the
    // row laid out side by side with a fixed gap and centred; a row that would
    // overflow shrinks as a whole. (Centring each window in an equal-width
    // cell left narrow windows far apart.)
    readonly property real winGap: 48
    readonly property real labelH: 34
    readonly property var layout: {
        const wins = shownWindows;
        const out = [];
        for (let r = 0; r < rows; r++) {
            const row = wins.slice(r * cols, r * cols + cols);
            if (!row.length) break;
            const availH = cellH - labelH - 30;
            let sizes = row.map(t => {
                const w = Math.max(1, t.lastIpcObject?.size?.[0] ?? 1);
                const h = Math.max(1, t.lastIpcObject?.size?.[1] ?? 1);
                const f = Math.min(availH / h, 1);
                return { w: w * f, h: h * f };
            });
            const gaps = winGap * (sizes.length - 1);
            const total = sizes.reduce((a, z) => a + z.w, 0);
            const shrink = Math.min(1, (areaW - gaps) / total);
            sizes = sizes.map(z => ({ w: z.w * shrink, h: z.h * shrink }));
            let x = areaX + (areaW - (total * shrink + gaps)) / 2;
            const cy = areaY + r * cellH + (cellH - labelH) / 2;
            for (const z of sizes) {
                out.push({ x: x, y: cy - z.h / 2, w: z.w, h: z.h });
                x += z.w + winGap;
            }
        }
        return out;
    }

    // Reveal.qml; a queued dispatch (closeThen) runs once the exit has played.
    Reveal {
        id: reveal
        open: root.open
        enterMs: 220
        onFinished: if (root.pending !== "") { root.hypr(root.pending); root.pending = ""; }
    }
    readonly property real progress: reveal.progress

    visible: reveal.visible
    screen: Compositor.focusedScreen
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-overview"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.72)
        opacity: root.progress
        MouseArea { anchors.fill: parent; onClicked: root.open = false }
    }

    FocusScope {
        anchors.fill: parent
        focus: true
        opacity: root.progress
        scale: 0.94 + 0.06 * root.progress
        // One image while in motion, like Sheet.qml (which can't take focus).
        layer.enabled: root.progress < 1
        layer.smooth: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { root.open = false; e.accepted = true; }
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9) { root.focusWorkspace(e.key - Qt.Key_0); e.accepted = true; }
        }

        // --- strip of workspace cards -------------------------------------------
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.stripTop
            spacing: 18

            Repeater {
                model: root.workspaces
                delegate: Column {
                    id: wsCol
                    required property var modelData
                    readonly property bool current: root.mon?.activeWorkspace === modelData
                    readonly property bool shown: root.shownWs === modelData
                    spacing: 8

                    Rectangle {
                        width: root.stripCardW
                        height: root.stripH
                        radius: 10
                        color: Theme.bgAlt
                        border.width: drop.containsDrag ? 3 : wsCol.shown ? 2 : 1
                        border.color: drop.containsDrag || wsCol.shown ? Theme.accent : Qt.rgba(1, 1, 1, 0.18)
                        clip: true

                        // Mini previews, with at least a 6px gap between windows
                        // (the scaled tiling gaps alone made splits merge).
                        Repeater {
                            model: root.windowsOn(wsCol.modelData)
                            delegate: Rectangle {
                                required property var modelData
                                readonly property var ipc: modelData.lastIpcObject
                                x: ((ipc?.at?.[0] ?? 0) - (root.mon?.x ?? 0)) * root.stripScale + 3
                                y: ((ipc?.at?.[1] ?? 0) - (root.mon?.y ?? 0)) * root.stripScale + 3
                                width: Math.max(4, (ipc?.size?.[0] ?? 0) * root.stripScale - 6)
                                height: Math.max(4, (ipc?.size?.[1] ?? 0) * root.stripScale - 6)
                                id: mini
                                radius: 4
                                color: Theme.bgSel
                                ScreencopyView {
                                    anchors.fill: parent
                                    captureSource: root.open ? mini.modelData.wayland : null
                                    live: root.open
                                    constraintSize: Qt.size(width, height)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        maskEnabled: true
                                        maskSource: miniMask
                                        maskThresholdMin: 0.5
                                        maskSpreadAtMin: 1.0
                                    }
                                }
                                Rectangle {
                                    id: miniMask
                                    anchors.fill: parent
                                    radius: 4
                                    visible: false
                                    layer.enabled: true
                                    layer.smooth: true
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // Switch the big view on real movement only: onEntered
                            // also fires when a card opens under a resting pointer.
                            onPositionChanged: if (root.shownWs !== wsCol.modelData) root.shownWs = wsCol.modelData
                            onClicked: root.focusWorkspace(wsCol.modelData.id)
                        }
                        DropArea {
                            id: drop
                            anchors.fill: parent
                            onDropped: d => { if (d.source?.addr) root.moveWindow(d.source.addr, wsCol.modelData.id); }
                        }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(26, badge.implicitWidth + 18)
                        height: 24
                        radius: 12
                        color: wsCol.current ? Theme.accent : Qt.rgba(0, 0, 0, 0.75)
                        border.width: wsCol.current ? 0 : 1
                        border.color: Qt.rgba(1, 1, 1, 0.18)
                        Label {
                            id: badge
                            anchors.centerIn: parent
                            text: wsCol.modelData.name
                            color: wsCol.current ? Theme.accentText : "#ffffff"
                            font.weight: Font.DemiBold
                            px: 13
                        }
                    }
                }
            }

            // "+": the next free workspace. A slim drop target; click to open it.
            Rectangle {
                visible: root.nextFree > 0
                width: 56
                height: root.stripH
                radius: 10
                color: newDrop.containsDrag ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                border.width: newDrop.containsDrag ? 3 : 2
                border.color: newDrop.containsDrag ? Theme.accent : Qt.rgba(1, 1, 1, 0.3)
                Icon {
                    anchors.centerIn: parent
                    name: "add"
                    size: 28
                    color: "#ffffff"
                    opacity: 0.8
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.focusWorkspace(root.nextFree)
                }
                DropArea {
                    id: newDrop
                    anchors.fill: parent
                    onDropped: d => { if (d.source?.addr) root.moveWindow(d.source.addr, root.nextFree); }
                }
            }
        }

        // --- the shown workspace's windows, large -------------------------------
        Repeater {
            model: root.shownWindows
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                readonly property var ipc: modelData.lastIpcObject
                readonly property string addr: ipc?.address ?? ""
                readonly property var slot: root.layout[index] ?? { x: 0, y: 0, w: 0, h: 0 }

                x: slot.x
                y: slot.y
                width: slot.w
                height: slot.h
                z: dragArea.drag.active ? 10 : 1
                scale: dragArea.drag.active ? 0.6 : hover.containsMouse ? 1.03 : 1
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                Drag.active: dragArea.drag.active
                Drag.source: cell
                Drag.hotSpot.x: width / 2
                Drag.hotSpot.y: height / 2

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: 12
                    color: "transparent"
                    border.width: 2
                    border.color: hover.containsMouse ? Theme.accent : "transparent"
                }
                // Rounded preview. `clip` only clips to the square bounds, so
                // the capture's corners poked past the radius: mask it instead.
                Rectangle {
                    id: frame
                    anchors.fill: parent
                    radius: 10
                    color: Theme.bgSel
                    ScreencopyView {
                        anchors.fill: parent
                        captureSource: root.open ? cell.modelData.wayland : null
                        live: root.open
                        constraintSize: Qt.size(width, height)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: bigMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                        }
                    }
                    Rectangle {
                        id: bigMask
                        anchors.fill: parent
                        radius: 10
                        visible: false
                        layer.enabled: true
                        layer.smooth: true
                    }
                }

                // Label: app icon, app name, window title.
                Row {
                    anchors.top: parent.bottom
                    anchors.topMargin: 10
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    visible: !dragArea.drag.active
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        height: 20
                        sourceSize: Qt.size(40, 40)
                        source: root.iconFor(cell.ipc?.class)
                        visible: status === Image.Ready
                    }
                    // App name in semibold, then the title lighter and dimmer:
                    // the type contrast separates them, no dash needed.
                    Label {
                        id: appName
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.nameFor(cell.ipc?.class)
                        color: "#ffffff"
                        font.weight: Font.DemiBold
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(120, cell.width - appName.implicitWidth - 40))
                        text: cell.modelData.title
                        color: "#ffffff"
                        opacity: 0.65
                    }
                }

                MouseArea {
                    id: dragArea
                    anchors.fill: parent
                    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    drag.target: cell
                    onReleased: {
                        if (drag.active) {
                            cell.Drag.drop();
                            // Snap back; a move re-lays the grid out anyway.
                            cell.x = Qt.binding(() => cell.slot.x);
                            cell.y = Qt.binding(() => cell.slot.y);
                        } else {
                            root.focusWindow(cell.addr);
                        }
                    }
                }
                MouseArea {
                    id: hover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
            }
        }

        Label {
            visible: root.shownWindows.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.areaY + root.areaH / 2
            text: "No windows on this workspace"
            color: "#ffffff"
            opacity: 0.6
        }
    }
}
