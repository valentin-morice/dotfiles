import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// One notification: icon/image, bold summary, body (basic markup + links),
// optional progress bar and action buttons. Used by the toasts (with a card
// background) and the centre (flat rows). Hover shows a close ×.
Rectangle {
    id: root

    required property Notification notification
    property bool toast: true            // toast: card chrome; centre: flat row
    property string timeText: ""         // "now", "5m" … (centre only)
    signal closeClicked()
    signal bodyClicked()
    signal rightClicked()

    // What the card shows is a copy of the notification's fields, kept once
    // it is gone. A notification that is expired, dismissed or closed by its
    // app is destroyed on the spot, while its toast is still fading out: bound
    // straight to it, the card lost its text and buttons and shrank mid-exit.
    readonly property var live: {
        const n = notification;
        if (!n) return null;
        return {
            title: n.summary || n.appName || "",
            // StyledText treats a plain newline as a space (HTML rules), but
            // notification bodies use \n for line breaks; dunst kept them.
            // Turn them into <br> so multi-line bodies stay multi-line.
            body: (n.body ?? "").replace(/\r?\n/g, "<br>"),
            critical: n.urgency === NotificationUrgency.Critical,
            icon: iconFor(n),
            progress: n.hints?.value,
        };
    }
    property var shown: ({ title: "", body: "", critical: false, icon: "", progress: undefined })
    onLiveChanged: if (live) shown = live

    // The action buttons, kept the same way (on their own, so a progress
    // update doesn't rebuild them): [{ text, action }].
    readonly property var liveButtons: notification
        ? Array.from(notification.actions ?? [])
              .filter(a => a.identifier !== "default" && a.text !== "")
              .map(a => ({ text: a.text, action: a }))
        : null
    property var buttons: []
    onLiveButtonsChanged: if (liveButtons) buttons = liveButtons

    readonly property bool critical: shown.critical
    readonly property var progress: shown.progress
    readonly property string iconSource: shown.icon

    // image > app icon (path or theme name) > Material fallback glyph.
    function iconFor(n) {
        if (n.image) return n.image;
        const ic = n.appIcon ?? "";
        if (ic === "") return "";
        if (ic.startsWith("/")) return "file://" + ic;
        if (ic.startsWith("file://") || ic.startsWith("image://")) return ic;
        return Quickshell.iconPath(ic, true);
    }

    implicitHeight: layout.implicitHeight + 2 * (toast ? 12 : 8)
    radius: toast ? Theme.radius : Theme.radiusRow
    color: toast ? Theme.bg : (hover.hovered ? Theme.bgSel : "transparent")
    border.width: toast ? 1 : 0
    border.color: critical ? Theme.urgent : Theme.borderSoft

    HoverHandler { id: hover }
    // Clicks: MouseAreas, not TapHandlers. A TapHandler only takes a passive
    // grab, so a click on the × or an action button would ALSO fire this
    // card-wide one. The topmost MouseArea accepts the press and delivery
    // stops there.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? root.rightClicked() : root.bodyClicked()
    }

    RowLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: root.toast ? 12 : 8
        anchors.leftMargin: root.toast ? 12 : 10
        spacing: 12

        // Icon column, top-aligned with the summary.
        Item {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 36
            implicitHeight: 36

            Image {
                id: img
                anchors.fill: parent
                source: root.iconSource
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(72, 72)
                asynchronous: true
                visible: status === Image.Ready
                layer.enabled: true
                layer.smooth: true
            }
            Rectangle {
                visible: img.status !== Image.Ready
                anchors.fill: parent
                radius: width / 2
                color: root.critical ? Theme.urgent : Theme.bgSel
                Icon {
                    anchors.centerIn: parent
                    name: root.critical ? "warning" : "notifications"
                    size: 18
                    color: root.critical ? Theme.accentText : Theme.fgSoft
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    Layout.fillWidth: true
                    text: root.shown.title
                    color: Theme.fg
                    font.weight: Font.Bold
                }
                // Fixed slot for the time (centre) and the hover-only close ×.
                // Always in the layout at its full size; the two cross-fade,
                // so hovering never changes the row's height or width.
                Item {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: Math.max(20, time.implicitWidth)
                    implicitHeight: 20

                    Label {
                        id: time
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.timeText
                        color: Theme.mutedDim
                        px: Theme.textSmall
                        opacity: hover.hovered ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        height: 20
                        radius: 10
                        color: closeHover.hovered ? Theme.bgHover : Theme.bgSel
                        opacity: hover.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                        Icon {
                            anchors.centerIn: parent
                            name: "close"
                            size: 14
                            color: Theme.fgSoft
                        }
                        HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                        MouseArea {
                            anchors.fill: parent
                            enabled: hover.hovered
                            onClicked: root.closeClicked()
                        }
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.shown.body
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: root.toast ? 4 : 3
                color: Theme.fgSoft
                linkColor: Theme.accent
                onLinkActivated: link => Qt.openUrlExternally(link)
            }

            // Progress hint (int:value), e.g. a download or the fallback OSD.
            Rectangle {
                visible: root.progress !== undefined
                Layout.fillWidth: true
                Layout.topMargin: 6
                implicitHeight: 6
                radius: 3
                color: Theme.bgHover
                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * Math.max(0, Math.min(100, root.progress ?? 0)) / 100
                    color: Theme.accent
                }
            }

            RowLayout {
                visible: root.buttons.length > 0
                Layout.fillWidth: true
                Layout.topMargin: 8
                spacing: 8
                Repeater {
                    model: root.buttons
                    DialogButton {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 28
                        text: modelData.text
                        // Nothing left to act on once the notification is gone.
                        onClicked: if (root.notification) Notifs.invoke(root.notification, modelData.action)
                    }
                }
            }
        }
    }
}
