pragma Singleton

// Notification state: the D-Bus server (replaces dunst), which notifications
// are showing as toasts, Do Not Disturb, and arrival times for the centre.
//
// Fallback: this server owns org.freedesktop.Notifications while Quickshell
// runs (quickshell.service stops dunst first). If Quickshell is down, the next
// notify-send D-Bus-activates dunst.service (the patched build), so
// notifications never go nowhere.
//
// History: every notification stays tracked (and listed in the centre) until
// dismissed there or by "Clear All"; its toast just times out. Status toasts —
// transient, or tagged to replace each other (x-canonical-private-synchronous,
// x-dunst-stack-tag: clipboard, night light, VPN, Bluetooth) — are expired when
// their toast ends instead, so they don't pile up in the centre.

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    // Toasts currently on screen, newest first.
    property var popups: []

    // Do Not Disturb: toasts suppressed except critical ones (battery
    // warnings, the idle-lock warning), like dunst's pause level 50 + the
    // critical override. Survives config reloads, not restarts (same as dunst).
    readonly property alias dnd: persist.dnd

    // Every tracked notification, newest first (the centre's list).
    readonly property var history: server.trackedNotifications.values
        .slice().sort((a, b) => (times[b.id] ?? 0) - (times[a.id] ?? 0))

    property var times: ({})            // notification id -> arrival ms
    readonly property int historyLimit: 30

    PersistentProperties {
        id: persist
        reloadableId: "notifs"
        property bool dnd: false
        // `times` as JSON, so a config reload keeps the centre's order.
        property string times: "{}"
    }

    function setTime(id, ms) {
        const t = Object.assign({}, times);
        if (ms === undefined) delete t[id]; else t[id] = ms;
        times = t;
        persist.times = JSON.stringify(t);
    }

    function setDnd(on) {
        persist.dnd = on;
        if (on) popups = popups.filter(n => n.urgency === NotificationUrgency.Critical);
        // waybar's custom/dnd module shows the state; nudge it to re-read.
        Quickshell.execDetached(["pkill", "-RTMIN+9", "waybar"]);
    }

    function tagOf(n) {
        return n.hints["x-canonical-private-synchronous"] ?? n.hints["x-dunst-stack-tag"] ?? "";
    }

    function isStatus(n) {
        return n.transient || tagOf(n) !== "";
    }

    // Default timeout when the sender asks for "server default" (-1),
    // matching the old dunstrc: low 5s, normal 8s, critical stays.
    function timeoutFor(n) {
        if (n.expireTimeout > 0) return n.expireTimeout;
        if (n.expireTimeout === 0) return 0;
        return n.urgency === NotificationUrgency.Critical ? 0
             : n.urgency === NotificationUrgency.Low ? 5000 : 8000;
    }

    function removePopup(n) {
        popups = popups.filter(p => p !== n);
    }

    // Toast finished (timed out, closed with its ×, or clicked).
    function toastDone(n) {
        removePopup(n);
        if (isStatus(n)) n.expire();
    }

    function hideAllToasts() {
        for (const n of popups.slice()) toastDone(n);
    }

    function clearAll() {
        for (const n of server.trackedNotifications.values.slice()) n.dismiss();
        popups = [];
    }

    // Run an action button / the click-on-toast default action.
    function invoke(n, action) {
        action.invoke();
        if (!n.resident) n.dismiss();
    }

    function defaultAction(n) {
        return Array.from(n.actions ?? []).find(a => a.identifier === "default") ?? null;
    }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: n => {
            n.tracked = true;
            n.closed.connect(() => {
                root.removePopup(n);
                root.setTime(n.id);
            });

            // keepOnReload re-emits every notification still held after a
            // config reload, flagged lastGeneration. They're already in the
            // centre: restore their arrival time, never toast them again (a
            // critical one, which never times out, popped up on every reload).
            if (n.lastGeneration) {
                let saved;
                try { saved = JSON.parse(persist.times)[n.id]; } catch (e) {}
                root.setTime(n.id, saved ?? 0);
                return;
            }

            root.setTime(n.id, Date.now());

            // Same tag replaces the previous one (status toasts updating).
            const tag = root.tagOf(n);
            if (tag !== "") {
                for (const m of trackedNotifications.values.slice())
                    if (m !== n && root.tagOf(m) === tag) m.dismiss();
            }

            if (!root.dnd || n.urgency === NotificationUrgency.Critical)
                root.popups = [n, ...root.popups.filter(p => p !== n)];

            // Cap the centre like dunst's history_length: drop the oldest.
            const all = root.history;
            for (let i = root.historyLimit; i < all.length; i++) all[i].dismiss();
        }
    }
}
