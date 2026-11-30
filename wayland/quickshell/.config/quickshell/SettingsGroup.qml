import QtQuick
import QtQuick.Layouts

// A rounded group of rows in the Settings window (System Settings style). The
// rows stack inside one card; the hairlines between them come from
// SettingsRow.divider.
Rectangle {
    default property alias content: column.data

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + 8
    radius: Theme.radius
    color: Theme.bgAlt
    border.width: 1
    border.color: Theme.border

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 4
        spacing: 0
    }
}
