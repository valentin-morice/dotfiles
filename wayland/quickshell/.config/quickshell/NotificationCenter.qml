import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// Notification centre: the menus' card with Do Not Disturb, every notification
// still tracked (newest first, relative times), and "Clear All". Replaces
// dunst's one-at-a-time history-pop ($mod+Shift+grave).
Popup {
    id: root
    title: "Notifications"
    cardWidth: 380
    footerText: Notifs.history.length ? "Clear All" : ""
    onFooterClicked: Notifs.clearAll()

    // Opening the centre clears the toasts: everything is in front of you.
    onShown: Notifs.hideAllToasts()

    // Relative times tick while open.
    property real now: Date.now()
    Timer {
        running: root.open
        interval: 30000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    function ago(id) {
        const t = Notifs.times[id];
        if (!t) return "";
        const s = (now - t) / 1000;
        if (s < 60) return "now";
        if (s < 3600) return `${Math.floor(s / 60)}m`;
        if (s < 86400) return `${Math.floor(s / 3600)}h`;
        return `${Math.floor(s / 86400)}d`;
    }

    MenuRow {
        icon: "do_not_disturb_on"
        title: "Do Not Disturb"
        active: Notifs.dnd
        trailingText: Notifs.dnd ? "On" : ""
        onClicked: Notifs.setDnd(!Notifs.dnd)
    }

    Separator { visible: Notifs.history.length > 0 }

    EmptyState {
        visible: Notifs.history.length === 0
        icon: "notifications"
        text: "No notifications"
    }

    Repeater {
        model: ScriptModel { values: Notifs.history }
        delegate: NotificationCard {
            required property Notification modelData
            Layout.fillWidth: true
            notification: modelData
            toast: false
            timeText: root.ago(modelData?.id)
            onCloseClicked: modelData.dismiss()
            onBodyClicked: {
                const a = Notifs.defaultAction(modelData);
                if (a) { Notifs.invoke(modelData, a); root.open = false; }
            }
        }
    }
}
