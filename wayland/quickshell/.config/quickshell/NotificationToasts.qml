import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland

// Toast stack under the bar's right end (where the menus open), newest on
// top. Same motion as the menus and the OSD (Theme's enter/exit numbers): a
// toast fades in dropping 8px into place and leaves fading while lifting 8px;
// the rest glide to close the gap.
//
// The window spans the full screen height and never resizes: sizing it to
// the list shrank it the instant a toast was removed, clipping the toast
// still fading out ("cut in two"). Only the toasts take clicks (input mask =
// the list); everything else is click-through.
//
// Click a toast: run its default action if it has one, then hide it. × hides
// it (it stays in the centre). Right-click hides all toasts (dunst habit).
// Hovering pauses its timer.
PanelWindow {
    id: root

    screen: Compositor.focusedScreen
    color: "transparent"
    anchors { top: true; bottom: true; right: true }
    implicitWidth: 360 + 8 + 24             // card + right inset + shadow room
    mask: Region { item: list }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-notifications"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    ListView {
        id: list
        x: 24
        y: Compositor.topInset              // under the bar, or 8px over fullscreen
        width: 360
        height: contentHeight
        interactive: false
        spacing: 8
        model: ScriptModel { values: Notifs.popups }

        // `lift` is the delegate's vertical offset (see its Translate), so
        // enter/leave can slide without fighting the layout's own y.
        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.enterMs; easing.type: Theme.enterCurve }
            NumberAnimation { property: "lift"; from: -8; to: 0; duration: Theme.enterMs; easing.type: Theme.enterCurve }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: Theme.exitMs; easing.type: Theme.exitCurve }
            NumberAnimation { property: "lift"; to: -8; duration: Theme.exitMs; easing.type: Theme.exitCurve }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic }
        }
        // The toasts under one that's leaving wait until it has mostly faded.
        // Gliding up at once, they moved into its space while it was still
        // showing, and the overlap cut it in two.
        removeDisplaced: Transition {
            SequentialAnimation {
                PauseAnimation { duration: Theme.exitMs * 0.6 }
                NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic }
            }
        }

        delegate: Item {
            id: toast
            required property Notification modelData
            property real lift: 0
            transform: Translate { y: toast.lift }
            width: ListView.view.width
            height: card.implicitHeight
            // One image while fading, like Sheet.qml; the wider rect keeps the
            // shadow, which reaches outside the toast's own bounds.
            layer.enabled: opacity < 1
            layer.smooth: true
            layer.sourceRect: Qt.rect(-32, -32, width + 64, height + 64)

            MultiEffect {
                source: card
                anchors.fill: card
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.4
                shadowBlur: 1.0
                shadowVerticalOffset: 4
                blurMax: 24
            }

            NotificationCard {
                id: card
                width: parent.width
                notification: toast.modelData
                toast: true
                onCloseClicked: Notifs.toastDone(toast.modelData)
                onBodyClicked: {
                    const a = Notifs.defaultAction(toast.modelData);
                    if (a) Notifs.invoke(toast.modelData, a);
                    if (toast.modelData) Notifs.toastDone(toast.modelData);
                }
                onRightClicked: Notifs.hideAllToasts()
                HoverHandler { id: hovering }
            }

            Timer {
                interval: toast.modelData ? Notifs.timeoutFor(toast.modelData) : 0
                running: interval > 0 && !hovering.hovered
                onTriggered: if (toast.modelData) Notifs.toastDone(toast.modelData)
            }
        }
    }
}
