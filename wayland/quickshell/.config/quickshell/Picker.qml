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
//       cards: 0,                      // >0: card grid with that many columns,
//                                      //     no search (power / confirm menus)
//       message: "",                   // a line above the list / cards
//       extra: query => [items],       // rows computed from the query, shown
//                                      //     above the matches (the calculator)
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
    readonly property int cards: opts.cards ?? 0
    readonly property string message: opts.message ?? ""
    property int cardIndex: 0

    // Filtered + ranked view of allItems.
    readonly property var shown: {
        const extra = opts.extra?.(query) ?? [];
        const terms = query.toLowerCase().split(/\s+/).filter(t => t !== "");
        if (terms.length === 0) return extra.concat(allItems);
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
        return extra.concat(scored.sort((a, b) => b.score - a.score).map(s => s.it));
    }

    function show(o) {
        opts = o;
        allItems = (o.items ?? []).map((it, i) => Object.assign({ index: i }, it));
        query = "";
        field.text = "";
        list.currentIndex = Math.max(0, Math.min(o.selected ?? 0, allItems.length - 1));
        cardIndex = list.currentIndex;
        open = true;
        Qt.callLater(() => {
            if (cards) cardKeys.forceActiveFocus();
            else { field.forceActiveFocus(); list.positionViewAtIndex(list.currentIndex, ListView.Contain); }
        });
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
        if (cards) { const c = shown[cardIndex]; if (c) finish(c, true); return; }
        const it = shown[list.currentIndex];
        if (it) finish(it, true);
        else if (opts.custom && query !== "") finish(null, true);
    }

    function move(delta) {
        if (shown.length === 0) return;
        list.currentIndex = (list.currentIndex + delta + shown.length) % shown.length;
    }

    onQueryChanged: list.currentIndex = 0

    // Same motion as the menus (Reveal.qml), scaling in instead of sliding.
    Reveal { id: reveal; open: root.open; enterMs: 160 }
    readonly property real progress: reveal.progress

    visible: reveal.visible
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

    Sheet {
        progress: root.progress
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
            width: root.cards ? root.cards * 132 + (root.cards - 1) * 12 + 2 * 20 : 640
            // One padding value for both the margins and this height, or the
            // card mode's bigger padding overflows the bottom (it did).
            readonly property int pad: root.cards ? 20 : 8
            height: layout.implicitHeight + 2 * pad
            radius: Theme.radius + 2
            color: Theme.bg
            border.width: 1
            border.color: Theme.borderSoft

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: layout
                anchors.fill: parent
                anchors.margins: card.pad
                spacing: 0

                // -mesg line ("Shut down the machine?").
                Label {
                    visible: root.message !== ""
                    Layout.fillWidth: true
                    Layout.topMargin: root.cards ? 0 : 8
                    Layout.bottomMargin: root.cards ? 16 : 8
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.message
                    color: Theme.fg
                    font.weight: Font.DemiBold
                }

                // Card mode: a grid of big icon cards, no search. Arrows/Tab
                // move, Enter picks, Esc cancels.
                FocusScope {
                    id: cardKeys
                    visible: root.cards > 0
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: cardGrid.implicitWidth
                    implicitHeight: cardGrid.implicitHeight

                    Keys.onPressed: e => {
                        const n = root.shown.length, c = root.cards;
                        if (n === 0) return;
                        if (e.key === Qt.Key_Escape) root.finish(null, false);
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.accept();
                        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab || e.key === Qt.Key_L) root.cardIndex = (root.cardIndex + 1) % n;
                        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab || e.key === Qt.Key_H) root.cardIndex = (root.cardIndex - 1 + n) % n;
                        else if (e.key === Qt.Key_Down || e.key === Qt.Key_J) root.cardIndex = Math.min(n - 1, root.cardIndex + c);
                        else if (e.key === Qt.Key_Up || e.key === Qt.Key_K) root.cardIndex = Math.max(0, root.cardIndex - c);
                        else return;
                        e.accepted = true;
                    }

                    Grid {
                        id: cardGrid
                        columns: Math.max(1, root.cards)
                        spacing: 12

                        Repeater {
                            model: root.cards ? root.shown : []
                            delegate: Rectangle {
                                id: cardItem
                                required property var modelData
                                required property int index
                                readonly property bool current: root.cardIndex === index
                                width: 132
                                height: 116
                                radius: Theme.radius
                                color: current ? Theme.accent : cardMouse.containsMouse ? Theme.bgSel : Theme.bgAlt
                                border.width: current ? 0 : 1
                                border.color: Theme.borderSoft
                                Behavior on color { ColorAnimation { duration: 90 } }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 10
                                    Icon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        name: cardItem.modelData.icon ?? ""
                                        size: 36
                                        color: cardItem.current ? Theme.accentText : Theme.fg
                                    }
                                    Label {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: cardItem.modelData.text ?? ""
                                        textFormat: Text.PlainText
                                        color: cardItem.current ? Theme.accentText : Theme.fgSoft
                                        font.weight: Font.Medium
                                        px: 14
                                    }
                                }

                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.cardIndex = cardItem.index
                                    onClicked: { root.cardIndex = cardItem.index; root.accept(); }
                                }
                            }
                        }
                    }
                }

                // Search field.
                RowLayout {
                    visible: root.cards === 0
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
                        font.family: Theme.fontDisplay   // Display cut at 18px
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
                            font.family: Theme.fontDisplay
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

                Separator { visible: root.cards === 0 && list.count > 0 }

                ListView {
                    id: list
                    visible: root.cards === 0 && count > 0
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
                    visible: root.cards === 0 && !root.password && list.count === 0 && root.query !== ""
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
