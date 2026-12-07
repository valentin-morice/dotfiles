import QtQuick

// Single-line text field in the dialogs' style (PasswordDialog's look):
// rounded, accent border while focused, red when `error`. `password` adds the
// show/hide eye. `field` exposes the TextInput for Keys handlers, validators.
Rectangle {
    id: root

    property alias text: input.text
    property alias field: input
    property string placeholder: ""
    property bool password: false
    property bool error: false
    property bool readOnly: false
    property bool monospace: false
    signal accepted()
    signal edited()

    function focusField() { input.forceActiveFocus(); }
    function selectAll() { input.selectAll(); }

    implicitWidth: 200
    implicitHeight: 34
    radius: Theme.radiusRow
    color: Theme.bgAlt
    border.width: 1
    border.color: root.error ? Theme.urgent
                : input.activeFocus ? Theme.accent : Theme.borderSoft
    opacity: root.readOnly ? 0.6 : 1

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: root.password ? eye.width + 2 : 12
        verticalAlignment: TextInput.AlignVCenter
        echoMode: root.password && !eye.revealed ? TextInput.Password : TextInput.Normal
        readOnly: root.readOnly
        font.family: root.monospace ? Theme.fontMono : Theme.fontUi
        font.pointSize: Theme.textBody * 0.75
        color: Theme.fg
        selectionColor: Theme.accent
        selectedTextColor: Theme.accentText
        selectByMouse: true
        clip: true
        onAccepted: root.accepted()
        onTextEdited: root.edited()

        Label {
            visible: input.text.length === 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.placeholder
            dim: true
        }
    }

    Item {
        id: eye
        property bool revealed: false
        visible: root.password
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        // Square, as wide as the field is tall: the icon sits as far from the
        // right edge as from the top and bottom, at any field height (34 in
        // the dialogs, 48 on the lock screen).
        width: parent.height
        height: parent.height
        Icon {
            anchors.centerIn: parent
            name: eye.revealed ? "visibility_off" : "visibility"
            size: 17
            color: eyeHover.hovered ? Theme.fgSoft : Theme.muted
        }
        HoverHandler { id: eyeHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: eye.revealed = !eye.revealed }
    }
}
