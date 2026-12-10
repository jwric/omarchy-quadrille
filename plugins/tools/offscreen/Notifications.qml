import QtQuick
import Quickshell
import qs.Commons
import "Q"
import "components"

// A column of notification cards for plugins/tools/offscreen/run.sh (H_EXTRA), as
// quadrille.notifications draws them: a plain one, one with an icon and a body, a
// glyph toast, a critical one, a long one (wrapped and cut on whole cells), and one
// whose icon only the shell's app library knows (Qt's themed lookup misses it).
// Run against plugins/quadrille.notifications:
//
//   H_EXTRA=plugins/tools/offscreen/Notifications.qml plugins/tools/offscreen/run.sh \
//     plugins/quadrille.notifications Notifications.qml 1.666667 '[{"wait":600},{"grab":"cards"}]' OUT
Item {
  QtObject {
    id: library
    property var iconIndex: ({ "omarchy-only-in-the-library": "/usr/share/omarchy/icon.png" })
    property string userIconsPath: "/nonexistent/"
    function iconSource(name) { return "file://" + iconIndex[name] }
  }
  Stage {
    implicitWidth: 480
    implicitHeight: 720
    visible: true
    Rectangle { anchors.fill: parent; color: Role.void }
    Column {
      x: 12
      y: 12
      spacing: 8
      NotificationCard {
        app: "Signal"
        appIcon: "signal-desktop"
        summary: "Ryan Hughes"
        body: "I have to show you the new notifications, are you around later?"
      }
      NotificationCard {
        app: "foot"
        summary: "Tests passed"
        body: "412 passed, 0 failed in <b>2m 14s</b>"
      }
      NotificationCard {
        app: "omarchy-action"
        summary: "Theme changed"
        glyph: "\u{f012c}"
      }
      NotificationCard {
        app: "notify-send"
        summary: "Battery low"
        body: "5% remaining"
        urgency: 2
      }
      NotificationCard {
        app: "Mail"
        appIcon: "no-such-icon-anywhere"
        summary: "A subject long enough that it has to wrap onto a second line of the card"
        body: "And a body that goes on for a good while, so that it takes its three lines and is then cut with an ellipsis where the third one ends, which is what the card does with anything longer than that."
      }
      NotificationCard {
        app: "Omarchy"
        appIcon: "omarchy-only-in-the-library"
        summary: "Updates available"
        body: "14 packages"
        library: library
      }
    }
  }
}
