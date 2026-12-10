import QtQuick
import Quickshell

// Driver for plugins/tools/load-check/run.sh. Compiles every .qml file named in
// LC_FILES (one absolute path per line) with Qt.createComponent and prints the
// reason for each that does not compile. Nothing is instantiated, so no window
// is created and no service starts: this finds an unknown type, a missing import
// or a syntax error, which is what a stock update breaks at load.
ShellRoot {
  id: top

  Timer {
    interval: 50
    running: true
    onTriggered: {
      var files = (Quickshell.env("LC_FILES") || "").split("\n").filter(function(f) { return f })
      var bad = 0
      for (var i = 0; i < files.length; i++) {
        var c = Qt.createComponent("file://" + files[i])
        if (c.status === Component.Error) {
          bad++
          console.log("FAIL " + files[i])
          console.log(c.errorString().replace(/^/gm, "     "))
        }
      }
      console.log("CHECKED " + files.length + " FAILED " + bad)
      Qt.quit()
    }
  }
}
