import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Unread mail, from the bar's mail icon:
//
//   Mail                                    2
//   ─────────────────────────────────────────
//   (E)  Emilie Lopin                   10:42
//        Re: Echange …
//   ─────────────────────────────────────────
//   Open Thunderbird…
//
// State is Mail.qml (imap-daemon's watched imap.json; the count in the title
// is the full unread count), so the list follows the mailbox while open. A row opens that
// message in Thunderbird (a mid: URL, found by Message-ID); the footer brings
// Thunderbird forward, or starts it.
Popup {
    id: root
    title: "Mail"
    footerText: "Open Thunderbird…"
    onFooterClicked: openThunderbird()

    property real now: Date.now()           // for the row times
    onShown: { now = Date.now(); Mail.now = now; }

    readonly property int count: Mail.count
    readonly property var messages: Mail.messages

    header: Label {
        text: root.count > 0 ? root.count : ""
        color: Theme.mutedDim
    }

    function openMessage(m) {
        open = false;
        if (m.messageId) Quickshell.execDetached(["thunderbird", "mid:" + m.messageId]);
        else openThunderbird();
    }

    function openThunderbird() {
        const w = ToplevelManager.toplevels.values.find(t => /thunderbird/i.test(t.appId));
        if (w) w.activate();
        else Quickshell.execDetached(["thunderbird"]);
    }

    // "10:42" today, "Yesterday", "Mon" this week, "28 Nov" before that.
    function when(ts) {
        if (!ts) return "";
        const d = new Date(ts * 1000);
        const n = new Date(now);
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
        const days = Math.round((day(n) - day(d)) / 86400000);
        if (days <= 0) return Qt.formatTime(d, "HH:mm");
        if (days === 1) return "Yesterday";
        if (days < 7) return Qt.formatDate(d, "ddd");
        return Qt.formatDate(d, "d MMM");
    }

    EmptyState {
        visible: !Mail.healthy || root.count === 0
        icon: Mail.mail === null ? "mail"
            : Mail.failed || Mail.stale ? "sync_problem" : "mark_email_read"
        text: Mail.mail === null ? "No mail status yet"
            : Mail.failed ? "Couldn't check mail"
            : Mail.stale ? "Mail isn't updating"
            : "No unread mail"
    }

    Repeater {
        model: ScriptModel { values: root.messages }
        delegate: MailRow {
            required property var modelData
            sender: modelData.from ?? ""
            subject: modelData.subject ?? ""
            time: root.when(modelData.date)
            onClicked: root.openMessage(modelData)
        }
    }
}
