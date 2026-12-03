import QtQuick

// What a Reveal moves: a card with its shadow. Fades with `progress`; the
// owner adds its slide or scale.
//
// While in motion it is flattened into one image first. Unflattened, every
// piece fades on its own: the card (drawn twice, once by its shadow effect)
// stays near-opaque while the shadow is already going, and text shifts against
// the card's edge as it moves. At rest it's drawn directly again, so text
// stays as crisp as ever.
Item {
    property real progress: 1

    anchors.fill: parent
    opacity: progress
    layer.enabled: progress < 1
    layer.smooth: true      // a scaled sheet is resampled; don't let it go jagged
}
