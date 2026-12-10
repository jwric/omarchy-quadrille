import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../Q"

// Replaces omarchy.workspaces: numbered tabs. The workspace in use on this
// screen is lit (accent behind on_accent); a workspace with windows reads in
// ink, an empty one muted. Left focuses a workspace, the wheel moves along the row.
// Each bar lights its own screen's workspace, so two monitors show two lit tabs.
//
// Since Omarchy 4.5 every monitor has workspaces 1-10 of its own, which Hyprland
// numbers in a block of ten per monitor (default/hypr/monitor-workspaces.lua): a
// bar shows its monitor's block as 1-10. Stock's layout glyph on the shown tab is
// a Nerd Font vector, so the tab keeps its number here.
BarWidget {
  id: root
  moduleName: "omarchy.workspaces"

  readonly property var g: Px.of(root)

  // The bar offers each widget the room it has left; this one does not give way.
  property real room: 1e9
  readonly property bool elastic: false

  readonly property var screen: QsWindow.window ? QsWindow.window.screen : null
  readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null
  readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) if (values[i].id === id) return values[i]
    return null
  }

  readonly property int slots: 10
  readonly property string monitorName: monitor ? monitor.name : ""

  // Connector -> block, from the file Hyprland keeps them in.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function blockOf(id) { return Math.floor((id - 1) / root.slots) }
  function slotOf(id) { return (id - 1) % root.slots + 1 }

  // Until Hyprland has written the file, the workspace a monitor shows is in
  // its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    return root.activeId > 0 ? root.blockOf(root.activeId) : 0
  }

  // The first five of the monitor's own, and any of the rest that exist. After
  // them come workspaces only visiting: those of a monitor that is unplugged,
  // which had no room to join this one's.
  function workspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }
    ids.sort(function(a, b) { return a - b })
    guests.sort(function(a, b) { return a - b })
    return ids.concat(guests)
  }

  function dispatch(expression) {
    Hyprland.dispatch(expression)
  }

  function focusWorkspace(id) {
    if (root.blockOf(id) === root.block)
      root.dispatch("o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")")
    else
      root.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
  }

  // A wheel notch moves one entry along the row, a touchpad adds up its smaller
  // deltas until they make a notch's worth; it holds at either end.
  property real wheelAccumulator: 0

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return
    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeId)
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  // Quickshell credits every workspace switch to the focused monitor and misses
  // the workspace a monitor falls back to, so ask Hyprland for the truth. Every
  // bar shares the answer, so one asks after a plain switch.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  implicitWidth: row.width + g.px(2)
  implicitHeight: barSize

  Row {
    id: row
    x: g.px(1)
    y: g.centre(root.height, height)
    spacing: g.px(2)

    Repeater {
      model: root.workspaceIds()

      BarButton {
        id: tabButton
        required property int modelData
        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0

        bar: root.bar
        width: tab.width
        height: tab.height
        tooltipText: "Workspace " + root.slotOf(modelData)
        onPressed: function() { root.focusWorkspace(modelData) }
        onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }

        Tab {
          id: tab
          text: root.slotOf(modelData) === root.slots ? "0" : String(root.slotOf(modelData))
          active: modelData === root.activeId
          occupied: tabButton.occupied
          hot: tabButton.hovered
          down: tabButton.down
        }
      }
    }
  }
}
