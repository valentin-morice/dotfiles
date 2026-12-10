import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// One monitor of the screenshot UI (Screenshot.qml): the frozen still, a dim
// with a hole for what will be captured, the selection frame + handles, and,
// on the focused monitor, the panel and the keyboard. For a video the still is
// hidden: the live screen shows instead. All coordinates are
// logical px relative to this output, like the controller's.
PanelWindow {
    id: win
    required property ShellScreen modelData
    property Screenshot ctl

    readonly property string out: modelData.name
    readonly property bool primary: ctl.panelOutput === out

    screen: modelData
    visible: ctl.open
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-screenshot"
    WlrLayershell.keyboardFocus: ctl.open && primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // The dim fades in; the still itself is identical to the live screen, so
    // opening reads as "the screen darkens around the selection".
    property real shown: 0
    onVisibleChanged: if (visible) { shown = 0; fadeIn.restart(); }
    NumberAnimation {
        id: fadeIn
        target: win; property: "shown"
        from: 0; to: 1
        duration: 140; easing.type: Easing.OutCubic
    }

    Image {
        anchors.fill: parent
        source: win.ctl.open ? `file://${win.ctl.dir}/${win.out}.ppm` : ""
        visible: !win.ctl.video
        cache: false
        smooth: true
    }

    // What stays lit: the selection, the chosen screen, or the window.
    readonly property var lit: {
        const c = ctl;
        if (c.mode === 0) return c.region.out === out && c.region.w > 0 ? c.region : null;
        if (c.mode === 1) return c.screenSel === out ? { x: 0, y: 0, w: width, h: height } : null;
        return c.windowShown?.out === out ? c.windowShown : null;
    }

    // The hole in the dim follows `lit`. Window mode rounds it like
    // Hyprland's windows and glides it from window to window (120ms, only
    // window to window: never from nothing, never while dragging a selection).
    readonly property bool winMode: ctl.mode === 2
    property bool glide: false
    property var prevLit: null
    property real hx: 0
    property real hy: 0
    property real hw: 0
    property real hh: 0
    readonly property real hr: winMode ? ctl.rounding : 0
    onLitChanged: {
        glide = winMode && prevLit !== null && lit !== null;
        hx = lit?.x ?? 0; hy = lit?.y ?? 0; hw = lit?.w ?? 0; hh = lit?.h ?? 0;
        prevLit = lit;
    }
    Behavior on hx { enabled: win.glide; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Behavior on hy { enabled: win.glide; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Behavior on hw { enabled: win.glide; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Behavior on hh { enabled: win.glide; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    Item {
        anchors.fill: parent
        opacity: win.shown

        // One dim layer with a (rounded) hole cut by an inverted mask.
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.5)
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskInverted: true
                maskSource: holeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }
        Item {
            id: holeMask
            anchors.fill: parent
            visible: false
            layer.enabled: true
            layer.smooth: true
            Rectangle {
                x: win.hx; y: win.hy; width: win.hw; height: win.hh
                radius: win.hr
                color: "white"
                antialiasing: true
            }
        }

        // White frame around the selection / window (not Hyprland's accent
        // border colour, so it reads as ours). None in screen mode.
        Rectangle {
            visible: win.hw > 0 && win.ctl.mode !== 1
            x: win.hx - 1; y: win.hy - 1; width: win.hw + 2; height: win.hh + 2
            radius: win.hr > 0 ? win.hr + 1 : 0
            color: "transparent"
            border.width: 2
            border.color: "white"
            antialiasing: true
        }

        // App chip: what you're about to capture.
        Rectangle {
            visible: win.winMode && win.hw > 0 && !!win.ctl.windowShown
            x: win.hx + 10
            y: win.hy + 10
            width: Math.min(chip.implicitWidth + 20, Math.max(0, win.hw - 20))
            height: chip.implicitHeight + 10
            radius: height / 2
            color: Theme.bg
            border.width: 1
            border.color: Theme.borderSoft
            clip: true
            RowLayout {
                id: chip
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                Image {
                    visible: (win.ctl.windowShown?.icon ?? "") !== ""
                    source: win.ctl.windowShown?.icon ?? ""
                    sourceSize: Qt.size(16, 16)
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                }
                Label {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 340
                    text: win.ctl.windowShown?.title ?? ""
                    elide: Text.ElideRight
                    color: Theme.fg
                    px: Theme.textSmall
                    font.weight: Font.Medium
                }
            }
        }

        // Selection handles + size.
        Repeater {
            model: win.ctl.mode === 0 && win.lit ? win.handles : []
            delegate: Rectangle {
                required property var modelData
                x: win.lit.x + modelData.fx * win.lit.w - width / 2
                y: win.lit.y + modelData.fy * win.lit.h - height / 2
                width: 12; height: 12; radius: 6
                color: "white"
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.35)
            }
        }
        Rectangle {
            visible: win.ctl.mode === 0 && !!win.lit
            readonly property real below: (win.lit?.y ?? 0) + (win.lit?.h ?? 0) + 12
            x: Math.max(8, Math.min(win.width - width - 8,
                   (win.lit?.x ?? 0) + (win.lit?.w ?? 0) / 2 - width / 2))
            y: below + height + 8 < win.height ? below
               : (win.lit?.y ?? 0) + (win.lit?.h ?? 0) - height - 12
            implicitWidth: sizeLabel.implicitWidth + 16
            implicitHeight: sizeLabel.implicitHeight + 6
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.6)
            Label {
                id: sizeLabel
                anchors.centerIn: parent
                readonly property real k: win.modelData.devicePixelRatio || 1
                text: `${Math.round((win.lit?.w ?? 0) * k)} × ${Math.round((win.lit?.h ?? 0) * k)}`
                color: "white"
                px: Theme.textSmall
                font.weight: Font.Medium
            }
        }
    }

    // --- selection editing ----------------------------------------------------
    readonly property var handles: [
        { id: "tl", fx: 0,   fy: 0,   cursor: Qt.SizeFDiagCursor },
        { id: "t",  fx: 0.5, fy: 0,   cursor: Qt.SizeVerCursor },
        { id: "tr", fx: 1,   fy: 0,   cursor: Qt.SizeBDiagCursor },
        { id: "l",  fx: 0,   fy: 0.5, cursor: Qt.SizeHorCursor },
        { id: "r",  fx: 1,   fy: 0.5, cursor: Qt.SizeHorCursor },
        { id: "bl", fx: 0,   fy: 1,   cursor: Qt.SizeBDiagCursor },
        { id: "b",  fx: 0.5, fy: 1,   cursor: Qt.SizeVerCursor },
        { id: "br", fx: 1,   fy: 1,   cursor: Qt.SizeFDiagCursor },
    ]

    function handleAt(r, x, y) {
        for (const h of handles)
            if (Math.abs(x - (r.x + h.fx * r.w)) <= 10 && Math.abs(y - (r.y + h.fy * r.h)) <= 10) return h;
        return null;
    }
    function inside(r, x, y) { return x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h; }
    function clampX(v) { return Math.max(0, Math.min(width, v)); }
    function clampY(v) { return Math.max(0, Math.min(height, v)); }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton

        property string drag: ""            // "" | "new" | "move" | a handle id
        property var start: null
        property real sx: 0
        property real sy: 0

        cursorShape: {
            if (win.ctl.mode !== 0) return Qt.PointingHandCursor;
            if (drag === "move") return Qt.ClosedHandCursor;
            const r = win.ctl.region.out === win.out ? win.ctl.region : null;
            if (!r) return Qt.CrossCursor;
            const h = win.handleAt(r, mouseX, mouseY);
            if (h) return h.cursor;
            return win.inside(r, mouseX, mouseY) ? Qt.OpenHandCursor : Qt.CrossCursor;
        }

        onPressed: m => {
            win.ctl.options = false;
            if (win.ctl.mode !== 0) return;
            const r = win.ctl.region.out === win.out ? win.ctl.region : null;
            start = win.ctl.region;
            sx = m.x; sy = m.y;
            const h = r ? win.handleAt(r, m.x, m.y) : null;
            drag = h ? h.id : (r && win.inside(r, m.x, m.y)) ? "move" : "new";
        }

        onPositionChanged: m => {
            const c = win.ctl;
            if (c.mode === 2 && !pressed) {
                // Pointing selects; empty desktop / the panel keep the last one.
                const w = c.windowAt(win.out, m.x, m.y);
                if (w) c.windowSel = w;
                return;
            }
            if (c.mode !== 0 || drag === "") return;
            const x = win.clampX(m.x), y = win.clampY(m.y);
            if (drag === "new") {
                c.region = { out: win.out, x: Math.min(sx, x), y: Math.min(sy, y),
                             w: Math.abs(x - sx), h: Math.abs(y - sy) };
            } else if (drag === "move") {
                const s = start;
                c.region = { out: win.out, w: s.w, h: s.h,
                             x: Math.max(0, Math.min(win.width - s.w, s.x + m.x - sx)),
                             y: Math.max(0, Math.min(win.height - s.h, s.y + m.y - sy)) };
            } else {
                // Move the grabbed edges; dragging past the opposite edge flips.
                const s = start;
                let l = s.x, t = s.y, r = s.x + s.w, b = s.y + s.h;
                if (drag.includes("l")) l = x;
                if (drag.includes("r")) r = x;
                if (drag.includes("t")) t = y;
                if (drag.includes("b")) b = y;
                c.region = { out: win.out, x: Math.min(l, r), y: Math.min(t, b),
                             w: Math.abs(r - l), h: Math.abs(b - t) };
            }
        }

        onReleased: {
            // A click without a drag on empty space keeps the old selection.
            if (drag === "new" && (win.ctl.region.w < 4 || win.ctl.region.h < 4) && start)
                win.ctl.region = start;
            drag = "";
        }

        onClicked: m => {
            const c = win.ctl;
            if (c.mode === 1) c.screenSel = win.out;
            else if (c.mode === 2) c.windowSel = c.windowAt(win.out, m.x, m.y) ?? c.windowSel;
        }
        onDoubleClicked: m => {
            const c = win.ctl;
            if (c.mode === 0 && !(c.region.out === win.out && win.inside(c.region, m.x, m.y))) return;
            if (c.mode === 1) c.screenSel = win.out;
            if (c.mode === 2) {
                const w = c.windowAt(win.out, m.x, m.y);
                if (!w) return;
                c.windowSel = w;
            }
            c.capture();
        }
    }

    // --- keyboard + panel (focused monitor only) ------------------------------
    FocusScope {
        anchors.fill: parent
        focus: win.primary
        enabled: win.primary
        Keys.onEscapePressed: if (win.ctl.options) win.ctl.options = false; else win.ctl.cancel()
        Keys.onReturnPressed: win.ctl.capture()
        Keys.onEnterPressed: win.ctl.capture()
        Keys.onSpacePressed: win.ctl.capture()
        Keys.onPressed: e => {
            if (e.key === Qt.Key_S) win.ctl.mode = 0;
            else if (e.key === Qt.Key_C) win.ctl.mode = 1;
            else if (e.key === Qt.Key_W) win.ctl.mode = 2;
            else if (e.key === Qt.Key_V) win.ctl.toggleVideo();
        }

        Item {
            visible: win.primary
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 36
            implicitWidth: panel.implicitWidth
            implicitHeight: panel.implicitHeight
            opacity: win.shown

            RecordOptions {
                visible: win.ctl.video && win.ctl.options
                anchors.right: parent.right
                anchors.bottom: parent.top
                anchors.bottomMargin: 10
            }

            // Three icons, the shutter, three icons: one highlight (what will
            // be captured), one big button, and nothing moves between photo
            // and video.
            Rectangle {
                id: panel
                implicitWidth: row.implicitWidth + 24
                implicitHeight: 68
                radius: Theme.radius + 6
                color: Theme.bg
                border.width: 1
                border.color: Theme.borderSoft

                MouseArea { anchors.fill: parent }   // the panel isn't a drag surface

                RowLayout {
                    id: row
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: [{ icon: "select", tip: "Selection" },
                                { icon: "monitor", tip: "Screen" },
                                { icon: "web_asset", tip: "Window" }]
                        delegate: CaptureButton {
                            required property var modelData
                            required property int index
                            icon: modelData.icon
                            tip: modelData.tip
                            selected: win.ctl.mode === index
                            onClicked: win.ctl.mode = index
                        }
                    }

                    // The shutter: a ring with a filled centre, red for a video.
                    Rectangle {
                        Layout.leftMargin: 20
                        Layout.rightMargin: 20
                        implicitWidth: 48
                        implicitHeight: 48
                        radius: 24
                        color: "transparent"
                        border.width: 3
                        border.color: Theme.fg
                        Rectangle {
                            anchors.centerIn: parent
                            width: 36; height: 36; radius: 18
                            color: win.ctl.video ? Theme.urgent : Theme.fg
                            opacity: shutter.containsMouse ? 0.8 : 1
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on opacity { NumberAnimation { duration: 90 } }
                        }
                        MouseArea {
                            id: shutter
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.ctl.capture()
                        }
                    }

                    // Shows the mode it switches to; the shutter's colour is
                    // the one you're in.
                    CaptureButton {
                        enabled: !Recorder.recording
                        icon: win.ctl.video ? "photo_camera" : "videocam"
                        tip: win.ctl.video ? "Take a photo" : "Record a video"
                        onClicked: win.ctl.toggleVideo()
                    }
                    CaptureButton {
                        enabled: win.ctl.video
                        icon: "tune"
                        tip: win.ctl.options ? "" : "Options"
                        selected: win.ctl.options
                        onClicked: win.ctl.options = !win.ctl.options
                    }
                    CaptureButton {
                        icon: "close"
                        tip: "Close"
                        onClicked: win.ctl.cancel()
                    }
                }
            }
        }
    }
}
