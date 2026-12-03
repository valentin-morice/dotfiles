import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// A small centred dialog card over a dimmed screen (macOS sheet style), for
// prompts that need an answer: Bluetooth pairing codes, joining a hidden
// network. Same motion and outside-click rules as PasswordDialog / Popup.
//
// Usage: Dialog { icon: "bluetooth"; title: "…"; message: "…";
//                 onDismissed: …; <content: fields, DialogButtons row> }
// Esc / a click outside the card emit dismissed(); the owner decides what
// cancelling means and sets open = false.
PanelWindow {
    id: root

    property bool open: false
    property string icon: ""
    property string title
    property string message: ""
    property int cardWidth: 340
    // Glide the card's height when the content changes size (SharePicker's
    // tabs). Only for content built for it: a fillHeight item that absorbs
    // the difference, everything else pinned, or rows spill out mid-glide.
    property bool animateHeight: false
    default property alias content: body.data

    signal dismissed()
    signal hidden()     // the fade-out finished; reset state here

    property real progress: open ? 1 : 0
    Behavior on progress {
        NumberAnimation {
            duration: root.open ? 180 : 120
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
        }
    }
    onProgressChanged: if (progress === 0 && !open) hidden()

    visible: open || progress > 0
    screen: Compositor.focusedScreen
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-dialog"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
        opacity: root.progress
        // Geometric outside-click check (see Popup.qml for why not routing).
        TapHandler {
            onTapped: eventPoint => {
                if (!card.contains(card.mapFromItem(backdrop, eventPoint.position))) root.dismissed();
            }
        }
    }

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.dismissed()

        Item {
            anchors.fill: parent
            opacity: root.progress
            scale: 0.96 + 0.04 * root.progress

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
                anchors.centerIn: parent
                width: root.cardWidth
                height: layout.implicitHeight + 2 * 20
                Behavior on height {
                    enabled: root.animateHeight && root.progress === 1
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
                radius: Theme.radius + 2
                color: Theme.bg
                border.width: 1
                border.color: Theme.borderSoft

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: layout
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 0

                    Rectangle {
                        visible: root.icon !== ""
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: 12
                        implicitWidth: 44
                        implicitHeight: 44
                        radius: 22
                        color: Theme.accent
                        Icon {
                            anchors.centerIn: parent
                            name: root.icon
                            size: 24
                            color: Theme.accentText
                        }
                    }

                    Label {
                        visible: root.title !== ""      // SharePicker draws its own header
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: root.title
                        color: Theme.fg
                        font.weight: Font.Bold
                    }

                    Label {
                        visible: root.message !== ""
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: root.message
                        color: Theme.muted
                        px: Theme.textSmall
                    }

                    ColumnLayout {
                        id: body
                        Layout.fillWidth: true
                        Layout.fillHeight: true     // takes the glide's slack
                        spacing: 0
                    }
                }
            }
        }
    }
}
