import QtQuick
import QtQuick.Layouts
import Quickshell

// The Settings window (macOS System Settings style): a sidebar of panes and
// the selected pane, scrollable. Replaces the nmtui / bluetuith terminals the
// menus' "… Settings…" footers used to open; those stay one click away from
// each pane for what v1 doesn't cover (IP/DNS editing, PIN pairing).
//
//   qs ipc call settings open wifi|bluetooth
//   qs ipc call settings toggle [wifi|bluetooth]
//
// A normal window (class org.quickshell, title "Settings"), floated and
// centred by the sway / Hyprland window rules. Esc closes it.
FloatingWindow {
    id: root

    property PasswordDialog passwordDialog
    property HiddenNetworkDialog hiddenDialog
    property string pane: "wifi"

    readonly property var panes: [
        { id: "wifi", title: "Wi-Fi", icon: "wifi" },
        { id: "bluetooth", title: "Bluetooth", icon: "bluetooth" },
    ]

    function show(name) {
        if (panes.some(p => p.id === name)) pane = name;
        visible = true;
    }

    function toggle(name) {
        if (visible && (!name || name === pane)) visible = false;
        else show(name);
    }

    title: "Settings"
    visible: false
    implicitWidth: 780
    implicitHeight: 560
    color: Theme.bg

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.visible = false

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 210
                color: Theme.bgAlt

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: Theme.border
                }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    anchors.topMargin: 16
                    spacing: 2

                    Repeater {
                        model: root.panes
                        delegate: Rectangle {
                            id: item
                            required property var modelData
                            readonly property bool selected: root.pane === modelData.id

                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Theme.radiusRow
                            color: selected ? Theme.accent
                                 : area.containsMouse ? Theme.bgSel : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    radius: 6
                                    color: item.selected ? Theme.accentText : Theme.accent
                                    Icon {
                                        anchors.centerIn: parent
                                        name: item.modelData.icon
                                        size: 15
                                        color: item.selected ? Theme.accent : Theme.accentText
                                    }
                                }
                                Label {
                                    text: item.modelData.title
                                    color: item.selected ? Theme.accentText : Theme.fg
                                    font.weight: item.selected ? Font.DemiBold : Font.Normal
                                    Layout.fillWidth: true
                                }
                            }

                            MouseArea {
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pane = item.modelData.id
                            }
                        }
                    }
                }
            }

            Flickable {
                id: scroller
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: (root.pane === "wifi" ? wifiPane : btPane).implicitHeight + 2 * 24

                // A thin scroll indicator, only when the pane overflows.
                Rectangle {
                    parent: scroller
                    visible: scroller.contentHeight > scroller.height
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    y: scroller.visibleArea.yPosition * scroller.height
                    width: 4
                    height: scroller.visibleArea.heightRatio * scroller.height
                    radius: 2
                    color: Theme.borderMed
                    opacity: scroller.moving ? 0.9 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }

                WifiPane {
                    id: wifiPane
                    visible: root.pane === "wifi"
                    active: root.visible && visible
                    passwordDialog: root.passwordDialog
                    hiddenDialog: root.hiddenDialog
                    x: 24
                    y: 24
                    width: scroller.width - 48
                }

                BluetoothPane {
                    id: btPane
                    visible: root.pane === "bluetooth"
                    active: root.visible && visible
                    x: 24
                    y: 24
                    width: scroller.width - 48
                }
            }
        }
    }

    onPaneChanged: scroller.contentY = 0
}
