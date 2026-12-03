import QtQuick
import QtQuick.Layouts
import Quickshell

// The entries of one menu level: a tray item's menu, or a submenu inside it
// (TrayMenu.qml). Plain rows in the footer-row style: 32px, hover fill, no
// chips. Entries arrive over D-Bus a moment after `handle` is set.
//
//   Open 1Password
//   ──────────────
//   ✓ Start at Login          ← gutter only if this level has checks / icons
//   Recent                 ›  ← submenu: expands in place, like Disclosure
//     Work vault
ColumnLayout {
    id: root

    property QsMenuHandle handle: null
    readonly property int count: opener.children.values.length
    signal picked()             // an entry was triggered: the menu closes

    // Reserve the leading column only when something at this level uses it,
    // like macOS, so a plain menu's text sits on the card's usual left edge.
    readonly property bool gutter: opener.children.values.some(
        e => e.icon !== "" || e.buttonType !== QsMenuButtonType.None)

    Layout.fillWidth: true
    spacing: 0

    QsMenuOpener { id: opener; menu: root.handle }

    Repeater {
        model: opener.children
        delegate: ColumnLayout {
            id: entry
            required property QsMenuEntry modelData
            property bool expanded: false
            readonly property bool checked: modelData.checkState !== Qt.Unchecked

            Layout.fillWidth: true
            spacing: 0

            Separator { visible: entry.modelData.isSeparator }

            Rectangle {
                visible: !entry.modelData.isSeparator
                Layout.fillWidth: true
                implicitWidth: line.implicitWidth + 20
                implicitHeight: 32
                radius: Theme.radiusRow
                color: entry.modelData.enabled && hover.hovered ? Theme.bgSel : "transparent"

                HoverHandler {
                    id: hover
                    cursorShape: entry.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                }
                TapHandler {
                    enabled: entry.modelData.enabled
                    onTapped: {
                        if (entry.modelData.hasChildren) { entry.expanded = !entry.expanded; return; }
                        entry.modelData.triggered();
                        root.picked();
                    }
                }

                RowLayout {
                    id: line
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: entry.modelData.hasChildren ? 6 : 10
                    spacing: 8

                    // Check mark (checkbox and radio alike), else the entry's
                    // own icon.
                    Item {
                        visible: root.gutter
                        implicitWidth: 16
                        implicitHeight: 16
                        Icon {
                            anchors.centerIn: parent
                            visible: entry.checked
                            name: entry.modelData.checkState === Qt.PartiallyChecked ? "remove" : "check"
                            size: 16
                            color: entry.modelData.enabled ? Theme.fg : Theme.mutedDim
                        }
                        Image {
                            anchors.fill: parent
                            visible: !entry.checked && entry.modelData.icon !== ""
                            source: entry.modelData.icon
                            sourceSize: Qt.size(32, 32)
                            opacity: entry.modelData.enabled ? 1 : 0.4
                        }
                    }
                    Label {
                        text: entry.modelData.text
                        color: entry.modelData.enabled ? Theme.fg : Theme.mutedDim
                        Layout.fillWidth: true
                    }
                    Icon {
                        visible: entry.modelData.hasChildren
                        name: "chevron_right"
                        size: 18
                        color: Theme.muted
                        rotation: entry.expanded ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }
                }
            }

            // The submenu, indented under its row. By URL, not by type: a QML
            // type can't instantiate itself.
            Loader {
                active: entry.expanded && entry.modelData.hasChildren
                visible: active
                Layout.fillWidth: true
                Layout.leftMargin: 14
                source: "TrayMenuList.qml"
                onLoaded: {
                    item.handle = Qt.binding(() => entry.modelData);
                    item.picked.connect(root.picked);
                }
            }
        }
    }
}
