import QtQuick
import "../Q"

// omarchy.elsewhen: the world clock, a globe. The stock widget still owns the
// panel, its tooltip and its clicks (left opens the clocks, right refreshes
// them); this only paints its button, in ink like the clock and the weather
// either side of it.
Skin {
  id: root
  implicitWidth: (7 + 2 * pad) * g.unit

  Sprite {
    x: root.pad * g.unit
    y: g.centre(root.height, height)
    rows: Sprites.globe
    color: Role.ink
    dim: Role.faint
  }
}
