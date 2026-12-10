import QtQuick
import "../Q"

// omarchy.mv7plus: the Shure MV7+ as a microphone, crossed and faint while its
// hardware mute is on. The stock widget still owns the button (left opens its DSP
// panel, right or middle toggles the mute) and shows only while the MV7+ is
// connected, which this does too. The panel it opens is the stock one.
Skin {
  id: root
  readonly property bool connected: prop("deviceConnected", false) === true
  readonly property bool muted: prop("micMuted", false) === true

  visible: connected
  implicitWidth: connected ? (7 + 2 * pad) * g.unit : 0

  Sprite {
    x: root.pad * root.g.unit; y: root.g.centre(root.height, height)
    rows: root.muted ? Sprites.microphoneMuted : Sprites.microphone
    color: root.muted ? Role.faint : (root.hot || root.open ? Role.ink : Role.muted)
  }
}
