import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Q"

Panel {
  id: root
  moduleName: "omarchy.power"
  ipcTarget: "omarchy.power"
  // manageIpc: false so this panel can own the single IpcHandler the target
  // permits — needed for the togglePercentage method below.
  manageIpc: false
  property var batteryInfo: ({})
  property var profiles: []
  property string activeProfile: ""
  property int profileIndex: 0
  property string activeChargeLimit: ""
  property string focusRow: "profile"
  property string chargeLimitError: ""
  property bool cursorActive: false
  readonly property var batteryService: bar && bar.shell && typeof bar.shell.firstPartyServiceFor === "function"
    ? bar.shell.firstPartyServiceFor("omarchy.battery") : null
  readonly property bool showPercentage: setting("showPercentage", false) === true
  // With the percentage shown the button paints a text block wider than an
  // icon, so the open-panel mark takes the painted width instead of the
  // icon-sized fraction of the slot the fallback assumes.
  readonly property real openPanelIndicatorWidth: showPercentage && !button.vertical ? button.paintedContentWidth : 0
  readonly property bool batteryPresent: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent)
  }
  readonly property bool chargeLimitSupported: root.batteryInfo.limit_supported === "1"
  readonly property bool chargeLimitEnabled: root.activeChargeLimit === "on" || root.activeChargeLimit === "once"
  readonly property real chargeLimitFraction: Model.chargeLimitFraction(root.batteryInfo)
  readonly property string chargeLimitLabel: Model.chargeLimitLabel(root.batteryInfo, Commons.I18n.t, Commons.I18n.formatNumber)
  readonly property bool showTopUpButton: root.chargeLimitSupported && root.chargeLimitEnabled
  readonly property bool toppingUpOnce: root.chargeLimitSupported && root.activeChargeLimit === "once"
  readonly property string sleepShort: Model.formatSleepShort(root.batteryInfo, Commons.I18n.formatNumber)
  readonly property string sleepTooltip: Model.formatSleepTooltip(root.batteryInfo, Commons.I18n.formatNumber)
  readonly property bool sleepLowS0ix: Model.isLowS0ix(root.batteryInfo)

  function upowerStates() {
    return {
      Charging: UPowerDeviceState.Charging,
      Discharging: UPowerDeviceState.Discharging,
      FullyCharged: UPowerDeviceState.FullyCharged,
      PendingCharge: UPowerDeviceState.PendingCharge
    }
  }

  function moveCursor(dx, dy) {
    var next = Model.moveFocus(
      focusRow,
      profileIndex,
      dx,
      dy,
      chargeLimitSupported,
      showTopUpButton,
      profiles.length
    )
    focusRow = next.focusRow
    profileIndex = next.profileIndex
  }

  function activateCursor() {
    if (focusRow === "limit" && chargeLimitSupported) {
      toggleChargeLimit()
      return
    }
    if (focusRow === "topup" && showTopUpButton) {
      toggleTopUpOnce()
      return
    }
    if (profileIndex < 0 || profileIndex >= profiles.length) return
    setProfile(profiles[profileIndex])
  }

  function batteryIcon() {
    var device = UPower.displayDevice
    return Model.batteryIcon(device, root.discharging, upowerStates(), root.chargeRateFresh, root.activeChargeLimit)
  }

  function modeLabel() {
    var device = UPower.displayDevice
    return Model.modeLabel(device, root.discharging, upowerStates(), Commons.I18n.t, root.chargeRateFresh, root.activeChargeLimit)
  }

  function profileIcon(name) {
    return Model.profileIcon(name)
  }

  readonly property bool fullyCharged: {
    var device = UPower.displayDevice
    return device && device.isPresent && device.state === UPowerDeviceState.FullyCharged && !root.chargeThresholdActive
  }
  readonly property bool discharging: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent && UPower.onBattery)
  }
  // False from the moment external power arrives until the battery has had
  // time to report a charge rate measured with it. Some batteries refresh
  // the rate only every half minute, and until then it reads 0 W.
  property bool chargeRateFresh: true
  onDischargingChanged: {
    chargeRateFresh = discharging
    if (discharging) chargeRateSettle.stop()
    else chargeRateSettle.restart()
  }
  Timer {
    id: chargeRateSettle
    interval: 90000
    onTriggered: root.chargeRateFresh = true
  }
  readonly property bool chargeThresholdActive: {
    var device = UPower.displayDevice
    return Model.chargeThresholdActive(device, root.discharging, upowerStates(), root.chargeRateFresh, root.activeChargeLimit)
  }
  readonly property bool batteryFull: fullyCharged || (!root.discharging && batteryFraction >= 1)
  readonly property bool batteryFlowIdle: batteryFull || chargeThresholdActive

  // 0..1 charge level, used by the visual progress bar.
  readonly property real batteryFraction: {
    var d = UPower.displayDevice
    return Model.batteryFraction(d)
  }

  readonly property bool charging: {
    var d = UPower.displayDevice
    return d && d.isPresent && !UPower.onBattery && !root.batteryFlowIdle
  }

  readonly property color batteryFillColor: {
    return root.bar ? root.bar.foreground : Commons.Color.foreground
  }

  // Cute agent-flavored phrases shown in the hero status line, rotated on a
  // timer so the panel feels alive when current is flowing (either direction).
  readonly property var chargingPhrases: [
    Commons.I18n.t("power.chargingPhrase1"),
    Commons.I18n.t("power.chargingPhrase2"),
    Commons.I18n.t("power.chargingPhrase3"),
    Commons.I18n.t("power.chargingPhrase4"),
    Commons.I18n.t("power.chargingPhrase5"),
    Commons.I18n.t("power.chargingPhrase6"),
    Commons.I18n.t("power.chargingPhrase7"),
    Commons.I18n.t("power.chargingPhrase8"),
    Commons.I18n.t("power.chargingPhrase9")
  ]
  readonly property var onBatteryPhrases: [
    Commons.I18n.t("power.dischargingPhrase1"),
    Commons.I18n.t("power.dischargingPhrase2"),
    Commons.I18n.t("power.dischargingPhrase3"),
    Commons.I18n.t("power.dischargingPhrase4"),
    Commons.I18n.t("power.dischargingPhrase5"),
    Commons.I18n.t("power.dischargingPhrase6"),
    Commons.I18n.t("power.dischargingPhrase7"),
    Commons.I18n.t("power.dischargingPhrase8"),
    Commons.I18n.t("power.dischargingPhrase9")
  ]
  property int phraseIndex: 0

  // Whichever list is "active" given the current power state.
  readonly property var activePhrases: {
    if (fullyCharged) return []
    if (charging) return chargingPhrases
    if (discharging) return onBatteryPhrases
    return []
  }
  readonly property bool rotatingPhrases: activePhrases.length > 0

  // The battery script's readings in the current language's digits; the
  // time field already comes translated, so it is shown as it arrives.
  function reading(raw) {
    return Model.localizeReading(raw, Commons.I18n.formatNumber)
  }

  readonly property string heroStatusText: {
    if (chargeThresholdActive && batteryInfo.threshold)
      return Commons.I18n.t("power.holdingAt").arg(root.reading(batteryInfo.threshold))
    if (fullyCharged) return Commons.I18n.t("power.fullyCharged")
    if (rotatingPhrases) return activePhrases[phraseIndex % activePhrases.length]
    return modeLabel()
  }

  // The battery history chart, rebuilt from the battery service's tallies
  // only while the panel is open.
  property var usage: Model.usageChart(null, 0)

  function usageDuration(seconds) {
    var minutes = Math.round(seconds / 60)
    var h = Commons.I18n.formatNumber(Math.floor(minutes / 60))
    var m = Commons.I18n.formatNumber(minutes % 60)
    if (minutes < 60) return Commons.I18n.t("power.durationMinutes").arg(m)
    if (minutes % 60 === 0) return Commons.I18n.t("power.durationHours").arg(h)
    return Commons.I18n.t("power.durationHoursMinutes").arg(h).arg(m)
  }

  function usageTime(seconds) {
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(seconds * 1000), "HH:mm")
  }

  function profileName(profile) {
    switch (profile) {
      case PowerProfile.PowerSaver: return "power-saver"
      case PowerProfile.Performance: return "performance"
      default: return "balanced"
    }
  }

  property string deferredProfile: ""

  function syncActiveProfile(name, force) {
    if (!name) return
    if (!force && actionProc.running) {
      deferredProfile = name
      return
    }
    activeProfile = name
    if (opened && !cursorActive) {
      var idx = profiles.indexOf(activeProfile)
      if (idx >= 0) profileIndex = idx
    }
  }

  property bool batteryRefreshPending: false

  function refreshBatteryInfo() {
    if (!batteryPresent) return
    if (batteryProc.running) {
      batteryRefreshPending = true
      return
    }
    batteryRefreshPending = false
    batteryProc.running = true
  }

  function refresh() {
    if (!batteryPresent) return

    refreshBatteryInfo()
    usage = Model.usageChart(batteryService ? batteryService.usage : null, Math.floor(Date.now() / 1000))
    if (profiles.length === 0 && !profilesProc.running) profilesProc.running = true
  }

  function updateBatteryInfo(raw) {
    var next = Model.parseKeyValue(raw)
    // Keep last known good data if a refresh briefly returns nothing — happens
    // around AC plug/unplug events. Avoids the section collapsing mid-transition.
    if (Object.keys(next).length === 0) return
    batteryInfo = next
    if (!limitProc.running && next.limit_state) {
      activeChargeLimit = next.limit_state
    }
    if (next.limit_supported !== "1" && focusRow !== "profile") {
      focusRow = "profile"
    } else if (focusRow === "topup" && !chargeLimitEnabled) {
      focusRow = "limit"
    }
  }

  function updateProfiles(raw) {
    var parsed = Model.parseProfiles(raw, profileIndex)
    // Same guard as battery: preserve the last known profile list across
    // transient empty payloads so the buttons don't blink out.
    if (parsed.profiles.length === 0) return
    profiles = parsed.profiles
    activeProfile = parsed.activeProfile
    profileIndex = parsed.profileIndex
    if (opened && !cursorActive) {
      var idx = profiles.indexOf(activeProfile)
      if (idx >= 0) profileIndex = idx
    }
  }

  function setProfile(profile) {
    if (!profile || actionProc.running) return
    // Reflect the chosen profile immediately; on failure or daemon change, the
    // exit/reactive handlers reconcile back to the true active profile.
    deferredProfile = ""
    activeProfile = profile
    var idx = profiles.indexOf(profile)
    if (idx >= 0) profileIndex = idx
    actionProc.command = ["omarchy-powerprofiles-set", root.discharging ? "battery" : "ac", profile]
    actionProc.running = true
  }

  function setChargeLimit(mode) {
    if (!mode || limitProc.running || !chargeLimitSupported) return
    chargeLimitError = ""
    activeChargeLimit = mode
    if (mode === "off" && focusRow === "topup") focusRow = "limit"
    limitProc.command = ["omarchy-battery-limit", mode]
    limitProc.running = true
  }

  function toggleChargeLimit() {
    setChargeLimit(chargeLimitEnabled ? "off" : "on")
  }

  function toggleTopUpOnce() {
    setChargeLimit(toppingUpOnce ? "on" : "once")
  }

  function togglePercentage() {
    root.settings = Object.assign({}, root.settings, { showPercentage: !root.showPercentage })
    if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, root.settings)
  }

  IpcHandler {
    target: "omarchy.power"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function togglePercentage() { root.togglePercentage() }
  }

  onOpenedChanged: {
    if (opened) {
      if (!batteryPresent) {
        // Deferred: closing here writes the very property whose change
        // is being notified, which QML reports as a binding loop for
        // Panel.opened on every open attempt without a battery.
        Qt.callLater(function() { root.close() })
        return
      }

      if (batteryService && batteryService.activePowerProfile)
        syncActiveProfile(batteryService.activePowerProfile)
      chargeLimitError = ""
      refresh()
      var idx = profiles.indexOf(activeProfile)
      profileIndex = idx >= 0 ? idx : 0
      focusRow = "profile"
      cursorActive = false
    }
  }

  onBatteryPresentChanged: if (!batteryPresent) close()

  // Read once at start, not only when the panel opens: whether the battery has a
  // charge limit (and a last sleep to report) decides which rows the card has,
  // and a card that learns it after it is shown changes size under the eye.
  Component.onCompleted: refreshBatteryInfo()

  visible: batteryPresent
  implicitWidth: batteryPresent ? button.implicitWidth : 0
  implicitHeight: batteryPresent ? button.implicitHeight : 0

  Connections {
    target: PowerProfiles
    function onProfileChanged() { root.syncActiveProfile(root.profileName(PowerProfiles.profile)) }
  }

  Connections {
    target: root.batteryService
    function onActivePowerProfileChanged() {
      if (root.batteryService) root.syncActiveProfile(root.batteryService.activePowerProfile)
    }
    function onChargeLimitSignalsChanged() {
      if (root.opened) root.refresh()
      else root.refreshBatteryInfo()
    }
  }

  Process {
    id: batteryProc
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateBatteryInfo(text) }
    onExited: {
      if (root.batteryRefreshPending) Qt.callLater(root.refreshBatteryInfo)
    }
  }

  Process {
    id: profilesProc
    command: ["omarchy-powerprofiles-list", "--active-state"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateProfiles(text) }
  }

  Process {
    id: actionProc
    onExited: function(exitCode) {
      var deferred = root.deferredProfile
      root.deferredProfile = ""
      if (exitCode !== 0) {
        if (root.batteryService && root.batteryService.activePowerProfile)
          root.syncActiveProfile(root.batteryService.activePowerProfile, true)
        if (!profilesProc.running) profilesProc.running = true
      } else {
        if (deferred !== "") root.syncActiveProfile(deferred, true)
        if (root.batteryService) root.batteryService.refreshPowerProfile()
        else if (!profilesProc.running) profilesProc.running = true
      }
    }
  }

  Process {
    id: limitProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.chargeLimitError = Commons.I18n.t("power.chargeLimitFailed")
      } else {
        root.chargeLimitError = ""
      }
      root.refreshBatteryInfo()
    }
  }

  Timer { interval: 5000; running: root.opened; repeat: true; onTriggered: root.refresh() }

  // Rotate the status phrase while the panel is open and we're in a
  // rotating state (charging or on battery). The phrase changes where it is:
  // nothing fades.
  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && root.rotatingPhrases
    repeat: true
    triggeredOnStart: false
    onTriggered: {
      var n = root.activePhrases.length
      if (n > 0) root.phraseIndex = (root.phraseIndex + 1) % n
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.batteryIcon()
    labelText: root.showPercentage && !vertical ? Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%" : ""
    tooltipText: ""
    onPressed: function(b) {
      if (!root.batteryPresent) return
      if (b === Qt.RightButton) root.togglePercentage()
      else root.toggle()
    }
  }

  Icons { id: icons }

  // The sprite of a power profile.
  function profileSprite(name) {
    if (name === "power-saver") return PanelSprites.leaf
    if (name === "performance") return PanelSprites.bolt
    return PanelSprites.dial
  }
  function profileLabel(name) {
    var n = String(name)
    return n.charAt(0).toUpperCase() + n.slice(1)
  }
  readonly property bool batteryLow: discharging && batteryFraction < 0.15

  // The history chart: a column an hour, the level 24 vpx tall over a strip of 2
  // for the time on external power.
  readonly property int usageLevelVpx: 24
  readonly property int usageStripVpx: 2

  // What the tip says of one hour: its span, and the level's change over it.
  function usageTip(hour) {
    if (!hour) return ""
    var from = root.usageTime(hour.start)
    var to = root.usageTime(hour.start + 3600)
    // A single-digit change keeps a decimal, unless that decimal is zero.
    var change = Math.abs(hour.change) < 9.95 ? Math.round(hour.change * 10) / 10 : Math.round(hour.change)
    if (hour.level < 0 || change === 0) return from + " - " + to
    return from + " - " + to + (change > 0 ? " gained " : " used ")
      + Commons.I18n.formatNumber(Math.abs(change), change % 1 === 0 ? 0 : 1) + "%"
  }

  QPopup {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.batteryPresent
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(panel.cardWidth(44))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dx, dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        width: parent.width
        spacing: panel.g.px(6)

        // ---------- Hero: battery · title/status · percentage ----------
        QHero {
          width: parent.width
          icon: icons.battery17
          iconLevel: Math.max(1, Math.ceil(root.batteryFraction * 4))
          iconInk: root.batteryLow ? Role.alarm : (root.charging ? Role.live : Role.ink)
          title: "Battery"
          subtitle: root.heroStatusText

          BigText {
            text: root.reading(root.batteryInfo.percentage)
              || (root.batteryPresent ? Math.round(root.batteryFraction * 100) + "%" : "—")
            ink: root.batteryLow ? Role.alarm : Role.ink
          }
        }

        // ---------- Charge, as a stepped bar ----------
        // With a charge limit being held, a tick stands where the last cell
        // the battery will be let to fill ends.
        Item {
          width: parent.width
          height: chargeMeter.height

          QMeter {
            id: chargeMeter
            width: parent.width
            value: root.batteryFraction
            cellHeight: 5
            fill: root.batteryLow ? Role.alarm : (root.charging ? Role.live : Role.ink)
          }

          Rectangle {
            visible: root.chargeLimitFraction > 0 && root.activeChargeLimit === "on"
            x: chargeMeter.trackX + panel.g.px(Math.floor(root.chargeLimitFraction * chargeMeter.cells + 1e-6) * chargeMeter.pitch - 1)
            y: -panel.g.px(2)
            width: panel.g.hair
            height: chargeMeter.height + panel.g.px(4)
            antialiasing: false
            color: Role.accent
          }
        }

        // ---------- Stats ----------
        // The rows are always there (a dash until the data arrives), so the card
        // has the height it will keep from its first frame: nothing is sized from
        // what a process answers after the popup is open. What is not always
        // there (the last sleep) is known from the read made at start.
        Row {
          width: parent.width
          spacing: panel.g.px(8)

          readonly property real half: panel.g.floor((width - spacing) / 2)

          Column {
            width: parent.half
            QReading { width: parent.width; label: "Battery size"; value: root.reading(root.batteryInfo.size) || "—" }
            QReading { width: parent.width; label: "Battery health"; value: root.reading(root.batteryInfo.health) || "—" }
          }

          Column {
            width: parent.half
            QReading {
              width: parent.width
              label: root.chargeThresholdActive ? "Charge limit" : (root.discharging ? "Time left" : "Time to full")
              value: root.chargeThresholdActive ? (root.reading(root.batteryInfo.threshold) || "-") : (root.batteryFlowIdle ? "-" : (root.batteryInfo.time || "—"))
            }
            QReading {
              width: parent.width
              label: root.chargeThresholdActive ? "Battery state" : (root.discharging ? "Discharging" : "Charging")
              value: root.chargeThresholdActive ? "Holding" : (root.batteryFull ? "-" : (root.reading(root.batteryInfo.rate) || "—"))
            }
            // The last sleep: its drain, and in the tip what it was made of.
            Item {
              visible: root.sleepShort !== ""
              width: parent.width
              height: visible ? panel.g.line : 0

              QReading {
                anchors.fill: parent
                label: "Last sleep"
                value: root.sleepShort
                valueInk: root.sleepLowS0ix ? Role.caution : Role.ink
              }
              MouseArea {
                id: sleepMouse
                anchors.fill: parent
                hoverEnabled: true
              }
              QTip {
                shown: sleepMouse.containsMouse
                text: root.sleepTooltip
                x: parent.width - width
              }
            }
          }
        }

        // A sleep that did not reach the deepest state costs battery.
        Row {
          visible: root.sleepLowS0ix
          width: parent.width
          height: visible ? panel.g.line : 0
          spacing: panel.g.px(3)

          Sprite {
            rows: Sprites.warning
            color: Role.caution
            y: panel.g.onCaps(7)
          }
          PixelText {
            text: "Last sleep stayed shallow (S0ix " + root.reading(root.batteryInfo.sleep_s0ix) + ")"
            ink: Role.caution
            columns: panel.g.columns(parent.width - panel.g.px(7 + 3))
          }
        }

        // ---------- The last 24 hours: level, time on external power ----------
        // One column an hour, the oldest first: the level as a bar (faint where it
        // is only the line between two readings) over a strip for the part of the
        // hour on external power.
        Group {
          name: "LAST 24 HOURS"
          width: parent.width
          height: implicitHeight

          Column {
            width: parent.width
            spacing: panel.g.px(3)

            Item {
              id: usageChart
              width: parent.width
              height: panel.g.px(root.usageLevelVpx + 2 + root.usageStripVpx)

              // whole vpx an hour, the last one of each left as air
              readonly property int slot: Math.max(2, Math.floor(panel.g.vpx(width) / 24 + 1e-6))
              readonly property int hovered: chartMouse.containsMouse
                ? Math.max(0, Math.min(23, Math.floor(panel.g.vpx(chartMouse.mouseX) / slot))) : -1

              Repeater {
                model: root.usage.columns

                Item {
                  id: hour
                  required property var modelData
                  required property int index

                  x: panel.g.px(index * usageChart.slot)
                  width: panel.g.px(usageChart.slot - 1)
                  height: usageChart.height

                  Rectangle {
                    visible: usageChart.hovered === hour.index
                    anchors.fill: parent
                    antialiasing: false
                    color: Role.raised
                  }
                  Rectangle {
                    visible: hour.modelData.level >= 0
                    width: parent.width
                    height: panel.g.px(Math.max(1, Math.round(root.usageLevelVpx * hour.modelData.level / 100)))
                    y: panel.g.px(root.usageLevelVpx) - height
                    antialiasing: false
                    color: hour.modelData.measured ? Role.ink : Role.faint
                  }
                  Rectangle {
                    y: parent.height - height
                    width: parent.width
                    height: panel.g.px(root.usageStripVpx)
                    antialiasing: false
                    color: Role.raised

                    Rectangle {
                      width: panel.g.px(Math.round((usageChart.slot - 1) * hour.modelData.plugged / 3600))
                      height: parent.height
                      antialiasing: false
                      color: Role.accent
                    }
                  }
                }
              }

              MouseArea {
                id: chartMouse
                anchors.fill: parent
                hoverEnabled: true
              }

              // The hovered hour: its time and what the level did over it.
              QTip {
                shown: usageChart.hovered >= 0
                text: usageChart.hovered >= 0 ? root.usageTip(root.usage.columns[usageChart.hovered]) : ""
                x: Math.max(0, Math.min(parent.width - width, panel.g.px((usageChart.hovered + 0.5) * usageChart.slot) - width / 2))
                y: -height - panel.g.px(2)
              }
            }

            Row {
              width: parent.width
              spacing: panel.g.px(8)

              readonly property real half: panel.g.floor((width - spacing) / 2)

              QReading { width: parent.half; label: "Screen on"; value: root.usageDuration(root.usage.screen) }
              QReading { width: parent.half; label: "Used"; value: Commons.I18n.formatNumber(Math.round(root.usage.used)) + "%" }
            }
          }
        }

        // ---------- Battery saver: the charge limit, and a top-up for once ----------
        Group {
          name: "BATTERY SAVER"
          visible: root.chargeLimitSupported
          width: parent.width
          height: visible ? implicitHeight : 0

          Column {
            width: parent.width
            spacing: panel.g.px(2)

            Item {
              width: parent.width
              height: limitSwitch.height

              PixelText {
                y: panel.g.centre(parent.height, height)
                x: panel.g.px(3)
                text: root.chargeLimitLabel
                columns: panel.g.columns(parent.width - limitSwitch.width - panel.g.px(6))
              }
              QSwitch {
                id: limitSwitch
                x: parent.width - width
                checked: root.chargeLimitEnabled
                busy: limitProc.running
                hasCursor: root.cursorActive && root.focusRow === "limit"
                onHovered: function(h) {
                  if (h) {
                    root.cursorActive = true
                    root.focusRow = "limit"
                  }
                }
                onToggled: root.toggleChargeLimit()
              }
            }

            // Only while the limit is on; the keyboard reaches it, and the whole
            // row takes the click.
            Item {
              visible: root.showTopUpButton
              width: parent.width
              height: visible ? topUpSwitch.height : 0

              PixelText {
                y: panel.g.centre(parent.height, height)
                x: panel.g.px(3)
                text: "Top up to 100% once"
                ink: Role.muted
                columns: panel.g.columns(parent.width - topUpSwitch.width - panel.g.px(6))
              }
              QSwitch {
                id: topUpSwitch
                x: parent.width - width
                checked: root.toppingUpOnce
                busy: limitProc.running
                interactive: false
                hasCursor: root.cursorActive && root.focusRow === "topup"
              }
              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse) {
                  root.cursorActive = true
                  root.focusRow = "topup"
                }
                onClicked: root.toggleTopUpOnce()
              }
            }

            PixelText {
              visible: root.chargeLimitError !== ""
              x: panel.g.px(3)
              text: root.chargeLimitError
              ink: Role.alarm
              columns: panel.g.columns(parent.width - panel.g.px(6))
            }
          }
        }

        // ---------- Power profile picker ----------
        Group {
          name: "POWER PROFILE"
          width: parent.width
          height: implicitHeight

          Row {
            id: profileRow
            width: parent.width
            height: panel.g.line   // held before the profiles are listed
            spacing: panel.g.px(3)

            readonly property real cellWidth: root.profiles.length > 0
              ? panel.g.floor((width - spacing * (root.profiles.length - 1)) / root.profiles.length)
              : 0

            Repeater {
              model: root.profiles
              QButton {
                required property var modelData
                required property int index
                fixedWidth: profileRow.cellWidth
                icon: root.profileSprite(String(modelData))
                text: root.profileLabel(modelData)
                active: root.activeProfile === modelData
                hasCursor: root.cursorActive && root.focusRow === "profile" && root.profileIndex === index
                onClicked: root.setProfile(modelData)
                onHovered: function(h) {
                  if (h) {
                    root.cursorActive = true
                    root.focusRow = "profile"
                    root.profileIndex = index
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
