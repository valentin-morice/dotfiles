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
// imap-daemon writes $XDG_RUNTIME_DIR/imap.json (newest unread first, at most
// six; the count in the title is the full unread count). The file is watched,
// so the list follows the mailbox while the menu is open. A row opens that
// message in Thunderbird (a mid: URL, found by Message-ID); the footer brings
// Thunderbird forward, or starts it.
Popup {
    id: root
    title: "Mail"
    footerText: "Open Thunderbird…"
    onFooterClicked: openThunderbird()

    property var mail: null                 // parsed imap.json, null = none yet
    property real now: Date.now()
    onShown: now = Date.now()

    // Same threshold as waybar-mail: over twice the daemon's 25-min IDLE ceiling.
    readonly property bool stale: mail !== null && now / 1000 - (mail.updated ?? 0) > 5400
    readonly property bool healthy: mail !== null && !mail.error && !stale
    readonly property int count: healthy ? (mail.count ?? 0) : 0
    readonly property var messages: healthy ? (mail.messages ?? []) : []

    header: Label {
        text: root.count > 0 ? root.count : ""
        color: Theme.mutedDim
    }

    function parse(text) {
        try { mail = JSON.parse(text); }
        catch (e) { console.warn("mail: imap.json: not JSON"); mail = null; }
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

    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/imap.json"
        watchChanges: true
        // The daemon renames a new file over it; that shows up as a change.
        onFileChanged: reload()
        onLoaded: root.parse(text())
        onLoadFailed: root.mail = null
    }

    EmptyState {
        visible: !root.healthy || root.count === 0
        icon: root.mail === null ? "mail"
            : root.mail.error || root.stale ? "sync_problem" : "mark_email_read"
        text: root.mail === null ? "No mail status yet"
            : root.mail.error ? "Couldn't check mail"
            : root.stale ? "Mail isn't updating"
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
