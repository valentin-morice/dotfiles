import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// A tray item's context menu (right-click, or left-click on a menu-only item),
// in the shell's own card instead of a Qt widget menu: no title row, just the
// app's entries (TrayMenuList.qml), left-aligned under its bar icon.
//
// The entries come from the app over D-Bus only once something asks for the
// menu, so show() asks first and the card opens when they land: it never
// appears empty and then reshapes.
Popup {
    id: root
    title: ""
    dim: false      // a context menu, not a panel: the screen stays as it is

    property SystemTrayItem item: null      // whose menu; set only while in use
    property ShellScreen barScreen: null    // the bar that was clicked
    property real anchorX: 0                // its icon's left edge on that screen
    property bool pending: false            // asked for, waiting for the entries

    function show(trayItem, x, onScreen) {
        if (!trayItem?.hasMenu) return;
        anchorX = x;
        barScreen = onScreen;
        widest = 0;
        pending = true;
        item = trayItem;
        giveUp.restart();
        if (list.count > 0) reveal();       // already loaded
    }

    function close() {
        if (open) open = false;             // `item` is dropped on hidden()
        else if (pending) { pending = false; item = null; }
    }

    function reveal() {
        pending = false;
        giveUp.stop();
        open = true;
    }

    // An app that never answers: drop the request, or its menu would pop up
    // out of nowhere whenever it finally does.
    Timer {
        id: giveUp
        interval: 1000
        onTriggered: if (root.pending) {
            console.warn(`tray: no menu from ${root.item?.id}`);
            root.close();
        }
    }

    // Keep the entries until the fade-out is over, then let go of the menu.
    onHidden: item = null

    screen: barScreen ?? Compositor.focusedScreen

    // Sized to the entries, within limits. Only ever grows while open, so
    // collapsing a wide submenu doesn't pull the card's edge back in.
    property real widest: 0
    readonly property real natural: Math.ceil(list.implicitWidth) + 2 * pad
    onNaturalChanged: if (natural > widest) widest = natural
    cardWidth: Math.max(180, Math.min(360, widest))

    // Left edges aligned, macOS style; pushed back in when that would run off
    // the screen.
    rightInset: Math.max(8, (screen?.width ?? 0) - anchorX - cardWidth)

    TrayMenuList {
        id: list
        handle: root.item?.menu ?? null
        onCountChanged: if (root.pending && count > 0) root.reveal()
        onPicked: root.open = false
    }
}
