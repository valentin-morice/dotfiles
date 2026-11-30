import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// A dropdown card under the bar's right end, on the focused output.
//
// The window covers the whole output (like rofi's fullscreen window) so that a
// click anywhere outside the card closes it and Esc works: sway has no
// "focus grab" protocol, so a full-output overlay is the portable way. The dim
// matches rofi's 0.35 so the two menu styles read the same while both exist.
//
// Layout (macOS Control Center menu): title + toggle, hairline, the list,
// hairline, "… Settings…" footer.
//
// Usage: Popup { title: "Bluetooth"; header: Toggle {…}; footerText: "…";
//                onFooterClicked: …; <rows> }
PanelWindow {
    id: root

    property bool open: false
    property string title
    property int cardWidth: 320
    readonly property int pad: 6          // card inner padding; height math uses it too
    property Item header: null            // right-aligned item in the title row
    property string footerText: ""        // "Bluetooth Settings…" ("" = none)
    default property alias content: body.data

    signal shown()      // as soon as the menu opens
    signal hidden()     // once the close animation has FINISHED
    signal footerClicked()

    onOpenChanged: if (open) shown()
    // Menus reset their state on hidden() (collapse sections, clear the
    // password field, stop scanning). Doing that the moment `open` drops would
    // reshape the card while it's still fading out, so wait for the fade.
    onProgressChanged: if (progress === 0 && !open) hidden()

    // 0 = closed, 1 = open. Every enter/exit effect hangs off this one value:
    // the backdrop fades, the card fades and slides down a few px. The window
    // stays mapped until the fade-out finishes (visible while progress > 0).
    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            // Ease out on the way in (quick start, soft landing), a touch
            // faster with ease-in on the way out — macOS menu feel.
            duration: root.open ? 180 : 120
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
        }
    }

    visible: open || progress > 0
    screen: Compositor.focusedScreen
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-menu"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Close on a click OUTSIDE the card. Decided by geometry, not by event
    // routing: a TapHandler here still fired for clicks on the card's rows
    // (Qt delivers taps to it even when the card accepts the press), so every
    // row click closed the menu.
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
        opacity: root.progress
        TapHandler {
            onTapped: eventPoint => {
                const p = card.mapFromItem(backdrop, eventPoint.position);
                if (!card.contains(p)) root.open = false;
            }
        }
    }

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.open = false

        // Card + its shadow move as one: fade with progress and slide down
        // 8px into place (and back up on close).
        Item {
            id: sheet
            anchors.fill: parent
            opacity: root.progress
            transform: Translate { y: -8 * (1 - root.progress) }

            // Soft drop shadow drawn inside our own surface (a plain shadow, not
            // a backdrop blur, so mainline sway is fine with it).
            MultiEffect {
                source: card
                anchors.fill: card
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.45
                shadowBlur: 1.0
                shadowVerticalOffset: 6
                blurMax: 32
            }

            Rectangle {
                id: card
                // 32px visible bar + 8px gap; 8px in from the right edge.
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: Compositor.topInset   // under the bar, or 8px over fullscreen
                anchors.rightMargin: 8
                width: root.cardWidth
                height: Math.min(layout.implicitHeight + 2 * root.pad, parent.height - 56)
            // Grow/shrink smoothly when the content changes (section expanded,
            // radio toggled). The layout fills the card and the list area
            // clips, so the footer rides the bottom edge instead of jumping.
            // While the height is in flight the layout has less (or more) room
            // than it wants; only the list may absorb that. Everything else is
            // pinned with minimumHeight, or the title/footer squash and spring
            // back, which reads as a bounce.
            Behavior on height {
                enabled: root.progress === 1
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
                radius: Theme.radius
                color: Theme.bg
                border.width: 1
                border.color: Theme.borderSoft

                // Keep presses on the card's empty areas from reaching anything
                // behind it (the backdrop's close check is geometric anyway).
                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: layout
                    anchors.fill: parent
                    anchors.margins: root.pad
                    spacing: 0

                    // Title row: insets match the rows' content so the title, icons
                    // and toggle all share one left and one right edge.
                    RowLayout {
                        id: titleRow
                        // No title and no header (the Control Centre): no title row.
                        visible: root.title !== "" || root.header !== null
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        Layout.minimumHeight: 40
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        Label {
                            text: root.title
                            color: Theme.fg
                            px: Theme.textBody
                            // Semibold, like the bar's app name: full bold at
                            // 13px closes up the letters.
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                        }
                        Item {
                            id: headerSlot
                            implicitWidth: root.header?.implicitWidth ?? 0
                            implicitHeight: root.header?.implicitHeight ?? 0
                            children: root.header ? [root.header] : []
                        }
                    }

                    // The list and its separator vanish together when there's nothing
                    // to show (radio off, nothing paired): the card is then just the
                    // title row and the footer, like macOS.
                    Separator { visible: titleRow.visible && body.implicitHeight > 0 }

                    Flickable {
                        visible: body.implicitHeight > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: body.implicitHeight
                        contentHeight: body.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: body
                            width: parent.width
                            spacing: 0
                        }
                    }

                    Separator { visible: root.footerText !== "" }

                    Rectangle {
                        visible: root.footerText !== ""
                        Layout.fillWidth: true
                        implicitHeight: 32
                        Layout.minimumHeight: 32
                        radius: Theme.radiusRow
                        color: footHover.hovered ? Theme.bgSel : "transparent"
                        HoverHandler { id: footHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                root.open = false;
                                root.footerClicked();
                            }
                        }
                        Label {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            text: root.footerText
                            color: Theme.fgSoft
                        }
                    }
                }
            }
        }
    }
}
