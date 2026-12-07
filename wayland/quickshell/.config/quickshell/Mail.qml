pragma Singleton

// Unread mail, for the bar's mail icon and MailMenu. imap-daemon writes
// $XDG_RUNTIME_DIR/imap.json (newest unread first, at most six, plus the full
// count, an error flag and when it last wrote); the file is watched, so both
// follow the mailbox as it changes.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var mail: null                 // parsed imap.json, null = none yet
    property real now: Date.now()

    // Over twice the daemon's 25-min IDLE ceiling without a write: it's stuck.
    readonly property bool stale: mail !== null && now / 1000 - (mail.updated ?? 0) > 5400
    readonly property bool failed: mail !== null && (mail.error ?? false)
    readonly property bool healthy: mail !== null && !failed && !stale
    readonly property int count: healthy ? (mail.count ?? 0) : 0
    readonly property var messages: healthy ? (mail.messages ?? []) : []

    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/imap.json"
        watchChanges: true
        printErrors: false
        // The daemon renames a new file over it; that shows up as a change.
        onFileChanged: reload()
        onLoaded: {
            try { root.mail = JSON.parse(text()); }
            catch (e) { console.warn("mail: imap.json: not JSON"); root.mail = null; }
            root.now = Date.now();
        }
        onLoadFailed: root.mail = null
    }

    // Only the stale check needs the clock; a minute is plenty for 90 minutes.
    Timer { interval: 60000; repeat: true; running: true; onTriggered: root.now = Date.now() }
}
