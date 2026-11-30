import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Spotlight-style search picker: the shared engine behind the launcher, the
// window switcher and every former `rofi -dmenu` menu (via qs-dmenu).
//
//   picker.show({
//       prompt: "Applications",        // placeholder in the search field
//       items: [{ text, sub, icon, image, keywords, data }, …],
//       selected: 0,                   // initially highlighted row
//       password: false,               // masked single-line prompt, no list
//       custom: false,                 // Enter with no match returns the query
//       onAccept: (item, query) => {}, // item is null for a custom/password answer
//       onCancel: () => {},
//   })
//
// Keys: type to filter · ↑/↓, Ctrl+J/K, Ctrl+N/P, Tab/Shift+Tab move ·
// PgUp/PgDn jump · Enter picks · Esc closes. Mouse: hover highlights, click
// picks, click outside closes.
PanelWindow {
    id: root

    property bool open: false
    property var opts: ({})
    property var allItems: []
    property string query: ""
    readonly property bool password: opts.password ?? false

    // Filtered + ranked view of allItems.
    readonly property var shown: {
        const terms = query.toLowerCase().split(/\s+/).filter(t => t !== "");
        if (terms.length === 0) return allItems;
        const scored = [];
        for (const it of allItems) {
            const title = (it.text ?? "").toLowerCase();
            const hay = `${title} ${(it.sub ?? "").toLowerCase()} ${(it.keywords ?? "").toLowerCase()}`;
            let score = 0, ok = true;
            for (const t of terms) {
                const at = hay.indexOf(t);
                if (at < 0) { ok = false; break; }
                // Prefix of the title > start of a word > anywhere.
                score += title.startsWith(t) ? 4
                       : (at === 0 || /\W/.test(hay[at - 1])) ? 2 : 1;
            }
            if (ok) scored.push({ it, score });
        }
        // Stable: equal scores keep the caller's order (e.g. most-used first).
        return scored.sort((a, b) => b.score - a.score).map(s => s.it);
    }

    function show(o) {
        opts = o;
        allItems = (o.items ?? []).map((it, i) => Object.assign({ index: i }, it));
        query = "";
        field.text = "";
        list.currentIndex = Math.max(0, Math.min(o.selected ?? 0, allItems.length - 1));
        open = true;
        Qt.callLater(() => { field.forceActiveFocus(); list.positionViewAtIndex(list.currentIndex, ListView.Contain); });
    }

    function finish(item, accepted) {
        const o = opts;
        const q = query;
        open = false;
        if (accepted) o.onAccept?.(item, q);
        else o.onCancel?.();
    }

    function accept() {
        if (password) { finish(null, true); return; }
        const it = shown[list.currentIndex];
        if (it) finish(it, true);
        else if (opts.custom && query !== "") finish(null, true);
    }

    function move(delta) {
        if (shown.length === 0) return;
        list.currentIndex = (list.currentIndex + delta + shown.length) % shown.length;
    }

    onQueryChanged: list.currentIndex = 0

    // Same motion language as the menus: fade + scale in.
    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation { duration: root.open ? 160 : 110; easing.type: root.open ? Easing.OutCubic : Easing.InCubic }
    }

    visible: open || progress > 0
    screen: Compositor.focusedScreen
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-picker"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
        opacity: root.progress
        // Geometric outside-click check (see Popup.qml for why not routing).
        TapHandler {
            onTapped: p => { if (!card.contains(card.mapFromItem(backdrop, p.position))) root.finish(null, false); }
        }
    }

    Item {
        anchors.fill: parent
        opacity: root.progress
        scale: 0.97 + 0.03 * root.progress

        MultiEffect {
            source: card
            anchors.fill: card
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.5
            shadowBlur: 1.0
            shadowVerticalOffset: 8
            blurMax: 40
        }

        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.22)
            width: 640
            height: layout.implicitHeight + 2 * 8
            radius: Theme.radius + 2
            color: Theme.bg
            border.width: 1
            border.color: Theme.borderSoft

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: layout
                anchors.fill: parent
                anchors.margins: 8
                spacing: 0

                // Search field.
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    spacing: 12

                    Icon {
                        name: root.password ? "key" : "search"
                        size: 22
                        color: Theme.muted
                    }
                    TextInput {
                        id: field
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.fontUi
                        font.pointSize: 18 * 0.75
                        color: Theme.fg
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentText
                        echoMode: root.password ? TextInput.Password : TextInput.Normal
                        clip: true
                        onTextEdited: root.query = text

                        Label {
                            visible: field.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.opts.prompt ?? "Search"
                            px: 18
                            dim: true
                        }

                        Keys.onPressed: e => {
                            const ctrl = e.modifiers & Qt.ControlModifier;
                            if (e.key === Qt.Key_Escape) root.finish(null, false);
                            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.accept();
                            else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab
                                     || (ctrl && (e.key === Qt.Key_J || e.key === Qt.Key_N))) root.move(1);
                            else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab
                                     || (ctrl && (e.key === Qt.Key_K || e.key === Qt.Key_P))) root.move(-1);
                            else if (e.key === Qt.Key_PageDown) root.move(Math.min(8, root.shown.length - 1 - list.currentIndex));
                            else if (e.key === Qt.Key_PageUp) root.move(-Math.min(8, list.currentIndex));
                            else return;
                            e.accepted = true;
                        }
                    }
                }

                Separator { visible: list.count > 0 }

                ListView {
                    id: list
                    visible: count > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(count, 8) * 44
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.password ? [] : root.shown
                    highlightMoveDuration: 0
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool current: ListView.isCurrentItem
                        width: ListView.view.width
                        height: 44
                        radius: Theme.radiusRow
                        color: current ? Theme.accent : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Item {
                                implicitWidth: 28
                                implicitHeight: 28
                                visible: (row.modelData.image ?? "") !== "" || (row.modelData.icon ?? "") !== ""
                                Image {
                                    anchors.fill: parent
                                    visible: (row.modelData.image ?? "") !== ""
                                    source: row.modelData.image ?? ""
                                    sourceSize: Qt.size(56, 56)
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    visible: (row.modelData.image ?? "") === ""
                                    name: row.modelData.icon ?? ""
                                    size: 20
                                    color: row.current ? Theme.accentText : Theme.fgSoft
                                }
                            }

                            Label {
                                Layout.fillWidth: true
                                text: row.modelData.text ?? ""
                                textFormat: Text.PlainText
                                color: row.current ? Theme.accentText : Theme.fg
                                px: 14
                            }
                            Label {
                                visible: text !== ""
                                Layout.maximumWidth: 220
                                text: row.modelData.sub ?? ""
                                textFormat: Text.PlainText
                                color: row.current ? Theme.accentText : Theme.muted
                                opacity: row.current ? 0.8 : 1
                                px: Theme.textSmall
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: list.currentIndex = row.index
                            onClicked: { list.currentIndex = row.index; root.accept(); }
                        }
                    }
                }

                Label {
                    visible: !root.password && list.count === 0 && root.query !== ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    Layout.leftMargin: 12
                    text: root.opts.custom ? `Enter to use “${root.query}”` : "No results"
                    dim: true
                }
            }
        }
    }
}
