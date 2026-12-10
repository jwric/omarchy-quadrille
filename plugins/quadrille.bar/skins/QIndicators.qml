import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "../Q"

// Replaces omarchy.indicators: passwordless sudo and login, screen recording, a
// remote session, reminders, night light, do-not-disturb and stay-awake as 7 x 7
// pixel sprites, lit in a tone when on and faint when off.
//
// Like the stock widget, only the lit ones show until the pointer is where the
// hidden ones would be (the stretch of the bar they grow into, which takes no room
// while they are hidden) or on one of them; they stay a moment after it leaves, and
// `alwaysShow` keeps them. The passwordless sudo and login warnings and a remote
// session are never revealed: there is nothing to switch on from the bar, so they
// show only while they last (a remote session is not even pressable).
//
// The sources are the stock indicators' own, run the same way: the notification,
// night-light, idle and remote-session services through the bar's proxies,
// `omarchy-sudo-passwordless --active`, `omarchy-setup-security-passwordless-login
// --active`, `omarchy-reminder show --json`, and `omarchy-capture-screenrecording
// --status`, refreshed by the same `omarchy.indicators` IPC `refresh`. The widget's
// `items` and `alwaysShow` settings are honoured (ids as in the stock list:
// PasswordlessSudo, PasswordlessLogin, ScreenRecording, RemoteSession, Reminder,
// NightLight, Dnd, StayAwake). While a recording runs, the pixels of its disc light
// with the loudness of the microphone it takes in (RecorderLevel), as stock's glow
// does, so a take that hears nothing shows a ring with a dot.
//
// The lit ones keep the order they lit in, new ones on the side away from the
// widget's fixed edge (`fixedEdge`, which the bar sets: "start" grows to the right,
// anything else to the left, against the clock), so the icons already showing keep
// their click targets.
BarWidget {
  id: root
  moduleName: "omarchy.indicators"

  readonly property var g: Px.of(root)

  // The bar offers each widget the room it has left; this one does not give way.
  property real room: 1e9
  readonly property bool elastic: false

  readonly property var defaultItems: ["PasswordlessSudo", "PasswordlessLogin", "ScreenRecording", "RemoteSession", "Reminder", "NightLight", "Dnd", "StayAwake"]
  readonly property var items: {
    var source = defaultItems
    if (settings && settings.items && typeof settings.items.length === "number" && settings.items.length > 0) source = settings.items
    else if (settings && settings.indicators && typeof settings.indicators.length === "number" && settings.indicators.length > 0) source = settings.indicators
    var out = []
    for (var i = 0; i < source.length; i++) {
      var id = typeof source[i] === "string" ? source[i] : (source[i] && source[i].id ? String(source[i].id) : "")
      if (defaultItems.indexOf(id) !== -1 && out.indexOf(id) === -1) out.push(id)
    }
    return out
  }

  // ---- the reveal: the pointer on the hidden block's zone or on an icon, held for
  // a moment after it leaves so that crossing between icons, or the widget moving
  // under a still pointer as it grows, does not flicker them.
  readonly property bool alwaysShow: setting("alwaysShow", false) === true
  property bool zoneHovered: false
  property bool cellHovered: false
  property bool hoverRevealHeld: false
  // In the tray's drawer they are already hidden until hovered.
  readonly property bool reveal: alwaysShow || inTraySection || hoverRevealHeld
  // Whether the lit ones sit against the widget's left edge (it grows to the right).
  readonly property bool fixedAtStart: fixedEdge === "start"

  // Asked of the icons themselves rather than kept as a list of them: the row is
  // rebuilt whenever what it shows changes, and a list would hold the dead ones.
  function syncHoverReveal() {
    var onCell = false
    for (var i = 0; !onCell && i < cells.count; i++) {
      var cell = cells.itemAt(i)
      if (cell && cell.hovered) onCell = true
    }
    cellHovered = onCell
    if (zoneHovered || onCell) {
      hideTimer.stop()
      hoverRevealHeld = true
    } else {
      hideTimer.restart()
    }
  }
  Timer {
    id: hideTimer
    interval: 120
    onTriggered: if (!root.zoneHovered && !root.cellHovered) root.hoverRevealHeld = false
  }

  // ---- state
  readonly property var notifications: bar?.shell?.firstPartyServiceFor("omarchy.notifications")
  readonly property var nightlight: bar?.shell?.firstPartyServiceFor("omarchy.nightlight")
  readonly property var idle: bar?.shell?.firstPartyServiceFor("omarchy.idle")
  readonly property var remoteSession: bar?.shell?.firstPartyServiceFor("omarchy.remote-session")
  readonly property var peers: remoteSession && Array.isArray(remoteSession.peers) ? remoteSession.peers : []
  property bool recording: false
  property int reminders: 0
  property string reminderTip: ""

  readonly property var active: ({
    PasswordlessSudo: sudoProbe.granted,
    PasswordlessLogin: loginProbe.granted,
    RemoteSession: remoteSession ? remoteSession.active === true : false,
    Dnd: notifications ? notifications.doNotDisturb === true : false,
    NightLight: nightlight ? nightlight.enabled === true : false,
    StayAwake: idle ? idle.stayAwake === true : false,
    ScreenRecording: recording,
    Reminder: reminders > 0
  })

  // ---- sprites drawn here: the kit has no key, and the recording disc is a meter
  // A key: passwordless disk unlock.
  readonly property var keyRows: [
    ".......",
    ".##....",
    "#..#...",
    "#..####",
    "#..#.#.",
    ".##....",
    "......."
  ]
  // The recording ring and its disc: the dot lights with a recording, then the
  // rings of the disc one by one with the microphone's level (1 to 4).
  readonly property var recordRows: [
    "..###..",
    ".#444#.",
    "#43234#",
    "#42124#",
    "#43234#",
    ".#444#.",
    "..###.."
  ]
  // How much of the disc is lit: 0 while nothing records, then the dot, then up to
  // the whole disc as the microphone gets louder (stock shows its glow past 0.02).
  readonly property int recordLevel: !recording ? 0 : (recorderLevel.level > 0.02 ? 2 + Math.min(2, Math.floor(recorderLevel.level * 3)) : 1)

  // What each one is: its sprite, the tone it is lit in, its tooltip, its click,
  // whether a hover reveals it while it is off, and whether it can be pressed.
  function spec(id) {
    var on = active[id] === true
    switch (id) {
      case "PasswordlessSudo":
        return { rows: Sprites.lockOpen, tone: Role.alarm, tip: "Disable Passwordless Sudo", reveals: false,
                 press: function() { if (on && !sudoDisableProc.running) sudoDisableProc.running = true } }
      case "PasswordlessLogin":
        return { rows: keyRows, tone: Role.alarm, tip: "Disable Passwordless Login", reveals: false,
                 press: function() {
                   if (on && bar) bar.run("omarchy-launch-floating-terminal-with-presentation omarchy-setup-security-passwordless-login --disable")
                 } }
      case "ScreenRecording":
        return { rows: recordRows, level: recordLevel, tone: Role.alarm, tip: on ? "Stop recording" : "Screen Recording",
                 press: function() { bar.run(recording ? "omarchy-capture-screenrecording --stop-recording" : "omarchy-menu toggle trigger.capture.screenrecord") } }
      case "RemoteSession":
        return { rows: Sprites.remoteDesktop, tone: Role.alarm, tip: peers.length > 0 ? "Remote session from " + peers.join(", ") : "Remote session",
                 reveals: false, pressable: false, press: function() { } }
      case "Reminder":
        return { rows: Sprites.bell, tone: Role.caution, tip: reminderTip,
                 press: function() { Quickshell.execDetached(reminders > 0 ? ["omarchy-reminder", "show"] : ["omarchy-reminder", "-i"]) } }
      case "NightLight":
        return { rows: Sprites.moon, tone: Role.caution, tip: on ? "Day Light" : "Night Light",
                 press: function() { if (nightlight) nightlight.setNightlight(!on) } }
      case "Dnd":
        return { rows: Sprites.bellOff, tone: Role.accent, tip: on ? "Allow Notifications" : "Silence Notifications",
                 press: function() { if (notifications) notifications.setDoNotDisturb(!notifications.doNotDisturb) } }
      case "StayAwake":
        return { rows: Sprites.coffee, tone: Role.accent, tip: on ? "Allow Idle Lock & Screensaver" : "Stay Awake",
                 press: function() { if (idle) idle.setIdleEnabled(on) } }
    }
    return { rows: Sprites.warning, tone: Role.faint, tip: id, press: function() { } }
  }

  // The lit ones, in the order they lit in, newcomers on the side away from the
  // fixed edge: the icons already showing never shift under a pointer.
  property var litOrder: []
  function syncLitOrder() {
    var next = litOrder.filter(function(id) { return items.indexOf(id) !== -1 && active[id] === true })
    for (var i = 0; i < items.length; i++) {
      var id = items[i]
      if (active[id] !== true || next.indexOf(id) !== -1) continue
      if (fixedAtStart) next.push(id)
      else next.unshift(id)
    }
    litOrder = next
  }
  onActiveChanged: syncLitOrder()
  onItemsChanged: syncLitOrder()

  // The ones a hover would reveal, in the order they would show.
  readonly property var revealable: items.filter(function(id) { return active[id] !== true && spec(id).reveals !== false })
  readonly property real revealableWidth: revealable.length * cellW

  // The ones to draw: the lit block against the fixed edge, the revealed ones
  // beyond it (the stock widget puts them to the left of the lit ones, unless the
  // widget grows to the right, which turns them around so they read outward from
  // the lit block as they do from the other side).
  readonly property var shown: {
    var out = reveal ? revealable.slice() : []
    if (fixedAtStart) return litOrder.concat(out.reverse())
    return out.concat(litOrder)
  }

  // Whether an indicator's state is asked of a script: its exit code says yes
  // (the same way stock reads it). A refresh that lands while one is running waits
  // its turn instead of being dropped, since the script that changes the state is
  // what sends it and the run in progress may have read the old one. Nothing asks
  // for the indicators that are not listed.
  component Probe: Process {
    id: probe
    property bool granted: false
    property bool pending: false
    function ask() {
      if (running) { pending = true; return }
      pending = false
      running = true
    }
    onExited: function(code, status) {
      granted = code === 0 && status === 0
      if (pending) Qt.callLater(ask)
    }
  }
  Probe { id: sudoProbe; command: ["omarchy-sudo-passwordless", "--active"] }
  Probe { id: loginProbe; command: ["omarchy-setup-security-passwordless-login", "--active"] }
  RecorderLevel {
    id: recorderLevel
    listening: root.recording && root.items.indexOf("ScreenRecording") !== -1
  }

  function refresh() {
    if (!statusProc.running) { statusProc.command = ["omarchy-capture-screenrecording", "--status"]; statusProc.running = true }
    if (!reminderProc.running) reminderProc.running = true
    if (items.indexOf("PasswordlessSudo") !== -1) sudoProbe.ask()
    if (items.indexOf("PasswordlessLogin") !== -1) loginProbe.ask()
    if (remoteSession && items.indexOf("RemoteSession") !== -1) remoteSession.refresh()
  }
  Component.onCompleted: { syncLitOrder(); refresh() }

  ShellIpc {
    target: "omarchy.indicators"
    function refresh(): void { root.broadcast("refresh") }
  }

  Process {
    id: statusProc
    onExited: function(code) { root.recording = code === 0 }
  }
  Process {
    id: reminderProc
    command: ["omarchy-reminder", "show", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try { var d = JSON.parse(text); root.reminders = Number(d.count || 0); root.reminderTip = String(d.tooltip || "") }
        catch (e) { root.reminders = 0; root.reminderTip = "" }
      }
    }
    onExited: function(code) { if (code !== 0) { root.reminders = 0; root.reminderTip = "" } }
  }
  Process {
    id: sudoDisableProc
    command: ["omarchy-sudo-passwordless", "--disable"]
    onExited: function(code, status) {
      if (code !== 0 || status !== 0)
        Quickshell.execDetached(["omarchy-notification-send", "Could not disable passwordless sudo", "Check the sudo configuration and try again."])
      root.refresh()
    }
  }

  // ---- layout: 11 vpx a sprite (7 and 2 of air a side)
  readonly property real cellW: g.px(11)
  implicitWidth: vertical ? barSize : shown.length * cellW
  implicitHeight: vertical ? shown.length * cellW : barSize

  // Where the hidden icons would show: hovering there reveals them, and the rest of
  // the bar leaves them hidden. Hidden, they take no room, so the zone reaches past
  // the widget on the side they grow toward; revealed, they are the widget and the
  // zone is no more than it. Below the icons, so their own areas receive the hover.
  Item {
    objectName: "hiddenBlockZone"
    z: -1
    readonly property real reach: root.reveal ? 0 : root.revealableWidth
    x: root.fixedAtStart ? 0 : -reach
    y: 0
    width: root.width + reach
    height: root.height
    HoverHandler { onHoveredChanged: { root.zoneHovered = hovered; root.syncHoverReveal() } }
  }

  Grid {
    columns: root.vertical ? 1 : 1000
    y: root.vertical ? 0 : root.g.px(2)
    x: root.vertical ? root.g.centre(root.width, root.cellW) : 0
    Repeater {
      id: cells
      model: root.shown
      onItemAdded: Qt.callLater(root.syncHoverReveal)
      onItemRemoved: Qt.callLater(root.syncHoverReveal)
      delegate: BarButton {
        id: cell
        required property string modelData
        readonly property var info: root.spec(modelData)
        readonly property bool on: root.active[modelData] === true
        bar: root.bar
        width: root.cellW
        height: root.g.px(12)
        tooltipText: info.tip
        pressable: info.pressable !== false
        onPressed: function() { info.press() }
        onHoveredChanged: root.syncHoverReveal()

        Rectangle {
          anchors.fill: parent; antialiasing: false
          color: !cell.pressable ? "transparent" : (cell.down ? Role.hover : (cell.hovered ? Role.raised : "transparent"))
        }
        Sprite {
          x: root.g.px(2); y: root.g.centre(parent.height, height)
          rows: cell.info.rows
          level: cell.on ? (cell.info.level !== undefined ? cell.info.level : 9) : 0
          color: cell.on ? cell.info.tone : (cell.hovered ? Role.muted : Role.faint)
          dim: Role.edge
        }
      }
    }
  }
}
