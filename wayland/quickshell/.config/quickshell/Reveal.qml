import QtQuick

// How everything that appears and goes away does it: the bar's menus, the
// dialogs, the picker, the OSD, Mission Control. One `progress` value, 0 =
// gone, 1 = there; the owner hangs its fade (and slide or scale) off it, with
// the moving part in a Sheet so it travels as one image.
//
//     Reveal { id: reveal; open: root.open; onFinished: root.hidden() }
//     readonly property real progress: reveal.progress
//     visible: reveal.visible      // stay mapped until the exit has played
//
// Two explicit animations rather than a Behavior whose duration and curve
// depend on `open`: a Behavior reads those the moment the value changes, which
// can be before they have caught up with `open`, so it may play the enter's
// settings on the way out.
QtObject {
    id: root

    property bool open: false
    property int enterMs: Theme.enterMs     // the big scenes take a little longer
    property real progress: 0
    readonly property bool visible: open || progress > 0
    signal finished()                       // the exit has played to the end

    onOpenChanged: {
        if (open) { leave.stop(); arrive.start(); }
        else { arrive.stop(); leave.start(); }
    }
    Component.onCompleted: if (open) progress = 1

    // No `from`: reopening mid-exit (or the reverse) carries on from where
    // the card is.
    readonly property NumberAnimation arrive: NumberAnimation {
        target: root
        property: "progress"
        to: 1
        duration: root.enterMs
        easing.type: Theme.enterCurve
    }
    readonly property NumberAnimation leave: NumberAnimation {
        target: root
        property: "progress"
        to: 0
        duration: Theme.exitMs
        easing.type: Theme.exitCurve
        onFinished: root.finished()
    }
}
