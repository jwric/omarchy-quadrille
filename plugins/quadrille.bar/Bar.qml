import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "BarModel.js" as BarModel
import "Q"
import "skins"

// quadrille.bar: omarchy.bar restyled onto a pixel grid.
//
// This is the stock bar (/usr/share/omarchy/shell/plugins/bar/Bar.qml, MIT,
// cloned) with the host contract left whole - widget slots, popout
// coordination, click targets, tooltips, drag to reorder and to move the bar,
// the bar-off toggle - and the look replaced:
//
//   * a flat `ground` zone with one `edge` hairline on the inner side, no
//     tween on any colour (the stock bar eases its colours over 420 ms);
//   * Departure Mono Tight, which the stock widgets pick up through
//     `fontFamily`, so their labels land on the 6 x 12 cell;
//   * omarchy.menu and omarchy.workspaces replaced by pixel-drawn QMenu and
//     QWorkspaces (numbered tabs, the one in use an inverse block);
//   * the status widgets (clock, network, bluetooth, audio, display, power)
//     keep running hidden, because they own the popups, and are drawn over by
//     7 x 7 pixel skins that read what they report (see skins/);
//   * an open popup is marked with corner brackets instead of a dot;
//   * the tooltip is a raised hairline box in the body face.
//
// Transparency is a stock feature that has no place in a flat zone: the toggle
// is accepted and ignored. Everything not listed above is the stock bar's.
Item {
  id: root

  // The omarchy-shell host injects omarchyPath from OMARCHY_PATH.
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  // Injected by the host shell so bar slots can resolve enabled widgets.
  property var barWidgetRegistry: fallbackBarWidgetRegistry
  // Read-only registry view for third-party full bars; the built-in bar does
  // not otherwise need it, but declaring it keeps clone construction atomic.
  property var pluginRegistry: null
  // Injected by the host shell every time shell.json is reloaded. Holds the
  // `bar:` subtree: position, centerAnchor, layout. The host owns file IO;
  // the bar just renders whatever it's handed. The bar font follows the
  // OS-level fontconfig monospace binding — it is not stored in shell.json.
  property var barConfig: ({})
  // Injected by the host shell. Used for shell-wide actions such as opening
  // settings and persisting inline widget state.
  property var shell: null
  // Manifest for the active bar option. Present for custom bars and useful for
  // diagnostics; the built-in bar does not otherwise need it.
  property var manifest: null
  QtObject {
    id: fallbackBarWidgetRegistry
    property var widgets: ({})
    property int revision: 0
    function metadataFor(id) { return null }
  }
  // Mirrors the on-disk `bar-off` flag so the user can hide the bar without
  // killing the entire shell. Hidden panels stay mapped but park off-screen
  // without an exclusion zone; updated by the FileView watcher further down.
  property bool barHidden: false
  // The session is locked: the host publishes it on the shell it hands a bar.
  // Widgets that animate on their own (a scrolling title) stand still behind it.
  readonly property bool sessionLocked: !!(root.shell && root.shell.sessionLocked)
  property string home: Quickshell.env("HOME")
  property string stateHome: home + "/.local/state"
  property string omarchyConfigDir: home + "/.config/omarchy"
  property var fallbackBarConfig: ({
    position: "top",
    transparent: false,
    centerAnchor: "omarchy.clock",
    layout: { left: [], centerBegin: [], center: [], centerEnd: [], right: [] }
  })
  property var layoutConfig: fallbackBarConfig.layout
  property string centerAnchor: ""
  property bool requestedTransparent: false
  property bool useTransparentForeground: false
  property bool transparent: false
  property int barConfigSerial: 0
  property string position: "top"
  // The body face, not the system monospace: the bar is laid out in 6 x 12
  // cells and the stock widgets take their label font from here, so they land
  // on the same cells. (Needs "Departure Mono Tight": tools/install.sh.)
  property string fontFamily: Px.face
  // Bound to the central Color singleton so the bar tracks shell.toml's
  // [bar] section. Property names kept for the rest of this file's bindings.
  property color themeForeground: Role.ink
  property color themeContrastForeground: Commons.Color.background
  property color transparentForeground: Commons.Color.bar.text
  property color foreground: themeForeground
  property color barForeground: useTransparentForeground ? transparentForeground : themeForeground
  // Nothing tweens. Stock widgets ask for this flag before easing a colour.
  property bool foregroundAnimationEnabled: false
  property color background: Role.ground
  property color urgent: Role.alarm
  property var tooltipTarget: null
  property var pendingTooltipTarget: null
  property string tooltipText: ""
  property string pendingTooltipText: ""
  property bool tooltipShown: false
  property int tooltipRequest: 0
  property var activePopout: null
  // True from the moment a popup opens over another that is still up until the new
  // one is drawn (or 400 ms): the old one stays on screen that long instead of
  // going first, so moving from popup to popup never shows the bar bare in between.
  property bool popoutHandoff: false
  property var barDragSource: null
  property var barDragTarget: null
  property var barDragTargetGeometry: null
  property bool barDragAfter: false
  property var barDragWindow: null
  property var barDragScreen: null
  property url barDragImageUrl: ""
  property real barDragSceneX: 0
  property real barDragSceneY: 0
  property real barDragScreenX: 0
  property real barDragScreenY: 0
  property real barDragOffsetX: 0
  property real barDragOffsetY: 0
  property bool barMoveActive: false
  property string barMoveCandidate: ""
  property var barMoveWindow: null
  property var barMoveScreen: null
  property var clickTargets: []
  property var moduleSlots: []
  property var pluginBarApis: ({})
  property var pluginObjectOwners: []

  Component {
    id: pluginBarApiComponent
    PluginBarApi { }
  }

  function publicLayoutConfig() {
    return JSON.parse(JSON.stringify(root.layoutConfig || {}))
  }

  function bindPluginBarApi(api) {
    if (!api) return
    api.foreground = Qt.binding(function() { return root.foreground })
    api.barForeground = Qt.binding(function() { return root.barForeground })
    api.background = Qt.binding(function() { return root.background })
    api.urgent = Qt.binding(function() { return root.urgent })
    api.fontFamily = Qt.binding(function() { return root.fontFamily })
    api.position = Qt.binding(function() { return root.position })
    api.vertical = Qt.binding(function() { return root.vertical })
    api.barHidden = Qt.binding(function() { return root.barHidden })
    api.sessionLocked = Qt.binding(function() { return root.sessionLocked })
    api.barSize = Qt.binding(function() { return root.barSize })
    api.transparent = Qt.binding(function() { return root.transparent })
    api.foregroundAnimationEnabled = Qt.binding(function() { return root.foregroundAnimationEnabled })
    root.syncPluginBarApiObjects(api)
  }

  function syncPluginBarApiObjects(api) {
    if (!api) return
    api.activePopout = root.pluginOwnsBarObject(api.pluginId, root.activePopout)
      ? root.activePopout : (root.activePopout ? api.foreignPopoutMarker : null)
    api.clickTargets = root.pluginClickTargets(api.pluginId)
    api.layoutConfig = root.publicLayoutConfig()
  }

  function pluginObjectRecord(target) {
    for (var i = 0; i < pluginObjectOwners.length; i++) {
      var record = pluginObjectOwners[i]
      if (record && record.target === target) return record
    }
    return null
  }

  function markPluginObject(pluginId, target, role) {
    var key = String(pluginId || "")
    if (!key || !target) return false
    var record = root.pluginObjectRecord(target)
    if (record && record.pluginId !== key) return false
    var next = []
    for (var i = 0; i < pluginObjectOwners.length; i++) {
      var existing = pluginObjectOwners[i]
      if (!existing || existing.target !== target) next.push(existing)
    }
    var updated = record || { target: target, pluginId: key, clickTarget: false, popout: false }
    updated[role] = true
    next.push(updated)
    pluginObjectOwners = next
    return true
  }

  function unmarkPluginObject(pluginId, target, role) {
    var key = String(pluginId || "")
    var next = []
    for (var i = 0; i < pluginObjectOwners.length; i++) {
      var record = pluginObjectOwners[i]
      if (!record || record.target !== target || record.pluginId !== key) {
        next.push(record)
        continue
      }
      record[role] = false
      if (record.clickTarget || record.popout) next.push(record)
    }
    pluginObjectOwners = next
  }

  function pluginOwnsBarObject(pluginId, target) {
    var record = target ? root.pluginObjectRecord(target) : null
    return !!record && record.pluginId === String(pluginId || "")
  }

  function pluginClickTargets(pluginId) {
    var out = []
    for (var i = 0; i < root.clickTargets.length; i++) {
      var target = root.clickTargets[i]
      if (root.pluginOwnsBarObject(pluginId, target)) out.push(target)
    }
    return out
  }

  function syncAllPluginBarApiObjects() {
    for (var id in pluginBarApis) root.syncPluginBarApiObjects(pluginBarApis[id])
  }

  function registerPluginClickTarget(pluginId, target) {
    if (!root.markPluginObject(pluginId, target, "clickTarget")) return
    root.registerClickTarget(target)
  }

  function unregisterPluginClickTarget(pluginId, target) {
    if (!root.pluginOwnsBarObject(pluginId, target)) return
    root.unregisterClickTarget(target)
    root.unmarkPluginObject(pluginId, target, "clickTarget")
  }

  function requestPluginPopout(pluginId, owner) {
    if (!root.markPluginObject(pluginId, owner, "popout")) return
    root.requestPopout(owner)
  }

  function releasePluginPopout(pluginId, owner) {
    if (!root.pluginOwnsBarObject(pluginId, owner)) return
    root.releasePopout(owner)
    root.unmarkPluginObject(pluginId, owner, "popout")
  }

  function pluginBarApiFor(pluginId, moduleName, registered) {
    var key = String(pluginId || "")
    if (!key) return null

    var pluginShell = null
    if (registered && root.shell && typeof root.shell.pluginShellForId === "function") {
      // Only the trusted built-in bar receives ShellRoot and can request a
      // service-capable facade for the widget it is instantiating.
      pluginShell = root.shell.pluginShellForId(moduleName)
    } else if (root.shell && typeof root.shell.pluginShellForBarEntry === "function") {
      // Replacement bars receive a service-less entry facade. Giving an
      // untrusted bar a generic facade factory would let it retrieve another
      // third-party plugin's live service object.
      pluginShell = root.shell.pluginShellForBarEntry(key, moduleName)
    }

    if (pluginBarApis[key]) {
      pluginBarApis[key].shell = pluginShell
      return pluginBarApis[key]
    }

    var api = pluginBarApiComponent.createObject(null, {
      pluginId: key,
      moduleName: String(moduleName || ""),
      shell: pluginShell,
      _showTooltip: function(target, text) { root.showTooltip(target, text) },
      _hideTooltip: function(target) { root.hideTooltip(target) },
      _registerClickTarget: function(target) { root.registerPluginClickTarget(key, target) },
      _unregisterClickTarget: function(target) { root.unregisterPluginClickTarget(key, target) },
      _requestPopout: function(owner) { root.requestPluginPopout(key, owner) },
      _releasePopout: function(owner) { root.releasePluginPopout(key, owner) },
      _switchPanelFrom: function(owner, direction) { return root.switchPanelFrom(owner, direction) },
      _targetBelongsToWindow: function(target, window) { return root.targetBelongsToWindow(target, window) },
      _moduleWidgets: function(requestedId) {
        return String(requestedId || "") === String(moduleName || "")
          ? root.moduleWidgets(moduleName) : []
      },
      _run: function(command) { root.run(command) }
    })
    if (!api) return null
    root.bindPluginBarApi(api)

    var next = ({})
    for (var id in pluginBarApis) next[id] = pluginBarApis[id]
    next[key] = api
    pluginBarApis = next
    return api
  }

  function pluginBarApiUsed(pluginId) {
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.pluginApiId === pluginId) return true
    }
    return false
  }

  function releasePluginObjects(pluginId) {
    var owned = pluginObjectOwners.slice()
    for (var i = 0; i < owned.length; i++) {
      var record = owned[i]
      if (!record || record.pluginId !== pluginId) continue
      if (record.clickTarget) root.unregisterClickTarget(record.target)
      if (record.popout && root.activePopout === record.target) root.releasePopout(record.target)
    }
    pluginObjectOwners = pluginObjectOwners.filter(function(record) {
      return record && record.pluginId !== pluginId
    })
  }

  function prunePluginBarApis() {
    var next = ({})
    for (var id in pluginBarApis) {
      var api = pluginBarApis[id]
      if (root.pluginBarApiUsed(id)) {
        next[id] = api
        continue
      }
      root.releasePluginObjects(id)
      if (api && typeof api.destroy === "function") api.destroy()
    }
    pluginBarApis = next
  }

  onActivePopoutChanged: syncAllPluginBarApiObjects()
  onClickTargetsChanged: syncAllPluginBarApiObjects()
  onLayoutConfigChanged: syncAllPluginBarApiObjects()
  onModuleSlotsChanged: Qt.callLater(prunePluginBarApis)

  Component.onDestruction: {
    for (var id in pluginBarApis) {
      root.releasePluginObjects(id)
      if (pluginBarApis[id] && typeof pluginBarApis[id].destroy === "function")
        pluginBarApis[id].destroy()
    }
    pluginBarApis = ({})
  }

  function registerClickTarget(target) {
    if (!target || clickTargets.indexOf(target) !== -1) return
    var next = clickTargets.slice()
    next.push(target)
    clickTargets = next
  }

  function unregisterClickTarget(target) {
    var next = clickTargets.filter(function(item) { return item !== target })
    clickTargets = next
  }

  function registerModuleSlot(slot) {
    if (!slot || moduleSlots.indexOf(slot) !== -1) return
    var next = moduleSlots.slice()
    next.push(slot)
    moduleSlots = next
  }

  function unregisterModuleSlot(slot) {
    var next = moduleSlots.filter(function(item) { return item !== slot })
    moduleSlots = next
  }

  function debugBarGeometry() {
    var out = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem) continue
      var point = { x: slot.x, y: slot.y }
      try {
        point = slot.mapToItem(null, 0, 0)
      } catch (e) {
      }
      out.push({
        id: slot.moduleName,
        section: slot.region,
        x: Math.round(point.x),
        y: Math.round(point.y),
        width: Math.round(slot.width),
        height: Math.round(slot.height),
        visible: slot.visible === true && slot.width > 0 && slot.height > 0,
        itemVisible: slot.activeItem.visible === true,
        itemWidth: Math.round(slot.activeItem.implicitWidth || 0),
        itemHeight: Math.round(slot.activeItem.implicitHeight || 0)
      })
    }
    return out
  }

  function targetWindow(target) {
    return target && target.QsWindow ? target.QsWindow.window : null
  }

  function targetBelongsToWindow(target, window) {
    return !!target && !!window && targetWindow(target) === window
  }

  function slotWindow(slot) {
    if (!slot) return null
    return targetWindow(slot.activeItem) || targetWindow(slot)
  }

  function sameWindow(left, right) {
    if (!left || !right) return false
    if (left === right) return true
    return !!left.screen && !!right.screen && !!left.screen.name && !!right.screen.name && left.screen.name === right.screen.name
  }

  function targetTooltipHovered(target) {
    return !!target && target.visible !== false && target.opacity !== 0 && target.tooltipHovered === true
  }

  function clearTooltip() {
    tooltipTimer.stop()
    pendingTooltipTarget = null
    pendingTooltipText = ""
    tooltipTarget = null
    tooltipText = ""
    tooltipShown = false
  }

  function clearBarDrag() {
    barDragSource = null
    barDragWindow = null
    barDragScreen = null
    barDragImageUrl = ""
    barDragTarget = null
    barDragTargetGeometry = null
    barDragAfter = false
    barDragSceneX = 0
    barDragSceneY = 0
    barDragScreenX = 0
    barDragScreenY = 0
    barDragOffsetX = 0
    barDragOffsetY = 0
  }

  function windowScreenPoint(scenePoint, window) {
    var x = scenePoint ? scenePoint.x : 0
    var y = scenePoint ? scenePoint.y : 0
    if (!window || !window.screen) return { x: x, y: y }

    if (root.position === "bottom")
      y += Math.max(0, window.screen.height - window.height)
    else if (root.position === "right")
      x += Math.max(0, window.screen.width - window.width)

    return { x: x, y: y }
  }

  function barDragScreenPoint(scenePoint) {
    return windowScreenPoint(scenePoint, barDragWindow)
  }

  function dropMarkerRect(slot, after) {
    if (!slot) return null

    try {
      var slotPoint = slot.mapToItem(null, 0, 0)
      var screenPoint = barDragScreenPoint(slotPoint)
      var thickness = Style.spacing.xs
      if (vertical) {
        return {
          x: screenPoint.x,
          y: screenPoint.y + (after ? slot.height : 0) - thickness / 2,
          width: slot.width,
          height: thickness
        }
      }

      return {
        x: screenPoint.x + (after ? slot.width : 0) - thickness / 2,
        y: screenPoint.y,
        width: thickness,
        height: slot.height
      }
    } catch (e) {
      return null
    }
  }

  // Split the screen along its diagonals (in normalized space, so widescreens
  // don't bias toward left/right): whichever triangle holds the cursor names
  // the candidate edge.
  function nearestScreenEdge(point, screen) {
    var nx = screen.width > 0 ? Util.clamp(point.x / screen.width, 0, 1) : 0.5
    var ny = screen.height > 0 ? Util.clamp(point.y / screen.height, 0, 1) : 0.5

    var edge = "top"
    var best = ny
    if (1 - ny < best) { edge = "bottom"; best = 1 - ny }
    if (nx < best) { edge = "left"; best = nx }
    if (1 - nx < best) { edge = "right"; best = 1 - nx }
    return edge
  }

  function beginBarMove(window) {
    barMoveWindow = window
    barMoveScreen = window ? window.screen : null
    barMoveCandidate = position
    barMoveActive = true
  }

  function updateBarMove(screenPoint) {
    if (!barMoveActive || !barMoveScreen) return
    barMoveCandidate = nearestScreenEdge(screenPoint, barMoveScreen)
  }

  function clearBarMove() {
    barMoveActive = false
    barMoveCandidate = ""
    barMoveWindow = null
    barMoveScreen = null
  }

  function finishBarMove() {
    var edge = barMoveCandidate
    if (!barMoveActive || !edge || edge === position) {
      clearBarMove()
      return
    }

    clearBarMove()
    setBarPosition(edge)
  }

  function setBarPosition(value) {
    var next = normalizePosition(value)
    if (root.shell && typeof root.shell.mutateShellConfig === "function") {
      root.shell.mutateShellConfig(function(config) {
        if (!Util.isPlainObject(config.bar)) config.bar = {}
        config.bar.position = next
      })
    } else {
      root.position = next
    }
  }

  function captureBarDragGhost(slot) {
    var item = slot && slot.activeItem ? slot.activeItem : null
    barDragImageUrl = ""
    if (!item || typeof item.grabToImage !== "function") return

    var grabWidth = Math.max(1, Math.ceil(item.width || item.implicitWidth || slot.width || 1))
    var grabHeight = Math.max(1, Math.ceil(item.height || item.implicitHeight || slot.height || 1))
    item.grabToImage(function(result) {
      if (root.barDragSource !== slot || !result || !result.url) return
      root.barDragImageUrl = result.url
    }, Qt.size(grabWidth, grabHeight))
  }

  function requestPopout(owner) {
    if (activePopout === owner) return
    if (activePopout) {
      if ("closeForPopoutSwitch" in activePopout) activePopout.closeForPopoutSwitch()
      else if ("close" in activePopout) activePopout.close()
    }
    activePopout = owner
  }

  function releasePopout(owner) {
    if (activePopout === owner) activePopout = null
  }

  readonly property bool vertical: position === "left" || position === "right"
  readonly property int barSize: vertical ? Style.bar.sizeVertical : Style.bar.sizeHorizontal

  function normalizePosition(value) {
    return BarModel.normalizePosition(value)
  }

  // Apply tray-pinning on top of the shared layout normalization so the
  // bar host and scriptable config helpers can't drift on entry shape.
  function normalizeLayout(layout) {
    var normalized = Util.normalizeLayout(Util.isPlainObject(layout) ? layout : fallbackBarConfig.layout)
    // `tray` is carried for the widgets that read the layout; this bar draws
    // none of it (the pixel tray keeps its icons behind a chevron, with no
    // drawer to hold a widget).
    return {
      left:        pinTrayToInner(normalized.left,        "left"),
      centerBegin: pinTrayToInner(normalized.centerBegin, "centerBegin"),
      center:      pinTrayToInner(normalized.center,      "center"),
      centerEnd:   pinTrayToInner(normalized.centerEnd,   "centerEnd"),
      right:       pinTrayToInner(normalized.right,       "right"),
      tray:        normalized.tray
    }
  }

  // The tray drawer reveals inward (away from the bar edge). Place it at the
  // section's inner edge: start of the right and centerEnd sections, end of
  // the left, centerBegin and center sections. The drawer's reserved space
  // then sits next to the bar center, not stranded mid-section.
  function pinTrayToInner(entries, section) {
    return BarModel.pinTrayToInner(entries, section)
  }

  function applyBarConfig() {
    var config = Util.isPlainObject(barConfig) ? barConfig : fallbackBarConfig

    position = normalizePosition(config.position)
    setRequestedTransparency(false)
    centerAnchor = root.anchorIn(Util.canonicalWidgetId(config.centerAnchor || ""), config.layout)

    // layoutEntries feeds plain JS arrays to the module Repeaters, and QML
    // cannot diff those: reassigning layoutConfig rebuilds every widget on
    // every monitor. When a shell.json write only changed inline widget
    // settings, patch the live layout and running widgets in place instead.
    var next = normalizeLayout(config.layout)
    var delta = BarModel.inlineSettingsDelta(layoutConfig, next)
    if (delta) {
      applySettingsDelta(delta)
      return
    }
    layoutConfig = next
    barConfigSerial++
  }

  function applySettingsDelta(delta) {
    for (var i = 0; i < delta.length; i++) {
      var change = delta[i]
      layoutConfig[change.region][change.index] = change.entry
      var settings = entrySettings(change.entry)
      for (var s = 0; s < moduleSlots.length; s++) {
        var slot = moduleSlots[s]
        if (!slot || slot.region !== change.region || slot.moduleName !== entryId(change.entry)) continue
        var item = slot.activeItem
        if (item && "settings" in item) item.settings = settings
      }
    }
  }

  onBarConfigChanged: applyBarConfig()

  function layoutEntries(region) {
    var serial = barConfigSerial
    var entries = layoutConfig ? layoutConfig[region] : null
    return Array.isArray(entries) ? entries : []
  }

  // Tab order for the panels in one bar region, with the three center
  // sections taken as one. Scoped to a single bar surface so tabbing walks the
  // bar the open panel belongs to instead of hopping the panel to another
  // monitor's copy of the same widget.
  function panelNavigationSlots(region, window) {
    var regions = BarModel.navigationRegions(region)
    var slots = []
    for (var r = 0; r < regions.length; r++) {
      var entries = layoutEntries(regions[r])
      for (var i = 0; i < entries.length; i++) {
        var id = entryId(entries[i])
        for (var j = 0; j < moduleSlots.length; j++) {
          var slot = moduleSlots[j]
          if (!slot || slot.region !== regions[r] || slot.moduleName !== id) continue
          if (window && !sameWindow(slotWindow(slot), window)) continue
          var item = slot.activeItem
          if (!item || item.visible !== true || slot.visible !== true || slot.width <= 0 || slot.height <= 0) continue
          if (typeof item.open !== "function" || typeof item.close !== "function" || item.opened === undefined) continue
          slots.push(slot)
          break
        }
      }
    }
    return slots
  }

  // The Nth panel in a bar region, counted the way the bar reads: layout order,
  // and only the panels actually on screen. A widget with no panel (the tray)
  // and one that is hiding itself are passed over, so the number lands on the
  // Nth panel icon the user can see rather than the Nth layout entry.
  // One-based, because it exists for hotkeys; anything else lands on no slot.
  //
  // Counting any bar surface is enough: every monitor lays its bar out from the
  // one layout, and summoning the id routes through pickPanelSlot, which opens
  // the focused monitor's copy whichever surface was counted.
  function panelWidgetIdAt(region, index) {
    var slots = panelNavigationSlots(String(region || ""), null)
    var slot = slots[Math.round(Number(index)) - 1]
    return slot ? String(slot.moduleName || "") : ""
  }

  function switchPanelFrom(owner, direction) {
    if (!owner) return false

    var currentSlot = null
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.activeItem === owner) {
        currentSlot = slot
        break
      }
    }
    if (!currentSlot) return false

    var slots = panelNavigationSlots(currentSlot.region, slotWindow(currentSlot))
    if (slots.length < 2) return false

    var currentIndex = -1
    for (var j = 0; j < slots.length; j++) {
      if (slots[j] === currentSlot) {
        currentIndex = j
        break
      }
    }
    if (currentIndex < 0) return false

    var step = direction < 0 ? -1 : 1
    var nextSlot = slots[(currentIndex + step + slots.length) % slots.length]
    if (!nextSlot || !nextSlot.activeItem || nextSlot.activeItem === owner) return false

    nextSlot.activeItem.open()
    return true
  }

  // Every live instance of a widget id. A bar surface is built per monitor, so
  // a widget that appears once in the layout is still live once per screen.
  function moduleWidgets(pluginId) {
    var id = String(pluginId || "")
    var items = []
    if (!id) return items
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem || slot.moduleName !== id) continue
      items.push(slot.activeItem)
    }
    return items
  }

  function slotScreenName(slot) {
    var window = slotWindow(slot)
    return window && window.screen ? String(window.screen.name || "") : ""
  }

  // The output Hyprland has focused, which is where a keyboard-summoned panel
  // belongs. Empty until Hyprland reports one, which leaves panel routing on
  // its per-monitor fallback rather than guessing at an output.
  function focusedScreenName() {
    var monitor = Hyprland.focusedMonitor
    return monitor ? String(monitor.name || "") : ""
  }

  // Resolve the live bar-widget instance for a plugin id (e.g. "omarchy.bluetooth").
  // Only widgets that expose popup open/close methods count; plain indicators
  // (clock, workspaces, tray) return null. Used by shell.summon/toggle so
  // panel hotkeys route through the bar instead of a per-target IPC handler
  // that only reaches whichever per-monitor instance claimed the target.
  function findPanelWidget(pluginId) {
    var id = String(pluginId || "")
    if (!id) return null
    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem) continue
      if (slot.moduleName !== id) continue
      var item = slot.activeItem
      if (typeof item.open !== "function" || typeof item.close !== "function" || item.opened === undefined) continue
      candidates.push({ slot: slot, screenName: slotScreenName(slot), opened: item.opened === true })
    }
    // One copy per monitor, plus a zero-size placeholder for anchored center
    // modules. See BarModel.pickPanelSlot for which one a hotkey acts on.
    var chosen = BarModel.pickPanelSlot(candidates, focusedScreenName())
    return chosen ? chosen.activeItem : null
  }

  function summonBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item || typeof item.open !== "function") return false
    item.open()
    return true
  }

  function hideBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item || typeof item.close !== "function") return false
    item.close()
    return true
  }

  function isBarWidgetOpen(pluginId) {
    var item = findPanelWidget(pluginId)
    return !!item && item.opened === true
  }

  function entrySettings(entry) {
    return BarModel.entrySettings(entry)
  }

  function entryId(entry) {
    return BarModel.entryId(entry)
  }

  function moduleString(entry, key, fallback) {
    return BarModel.moduleString(entry, key, fallback)
  }

  function entryIndex(entries, name) {
    return BarModel.entryIndex(entries, name)
  }

  function entriesBefore(entries, name) {
    return BarModel.entriesBefore(entries, name)
  }

  function entriesAfter(entries, name) {
    return BarModel.entriesAfter(entries, name)
  }

  function canonicalWidgetId(name) {
    return Util.canonicalWidgetId(name)
  }

  function expandPath(path) {
    return BarModel.expandPath(path, home)
  }

  function customModuleSafeName(name) {
    return BarModel.customModuleSafeName(name)
  }

  function customModuleType(entry) {
    return BarModel.customModuleType(entry)
  }

  function customModuleSource(entry) {
    var source = BarModel.customModulePath(entry, home, omarchyConfigDir)
    return source ? Util.fileUrl(source) : ""
  }

  Component.onCompleted: applyBarConfig()

  // Hot-switching from the stock bar can hand a replacement bar a widget
  // catalogue that was copied before it filled, and the host does not refresh a
  // replacement's copy until the next plugin change. If the catalogue is still
  // empty a moment after load, ask for one (once): the same rescan that
  // `omarchy-shell shell rescanPlugins` does by hand.
  property bool catalogueNudged: false
  Timer {
    interval: 2500; running: true; repeat: false
    onTriggered: {
      if (!root.catalogueNudged && Object.keys(root.barWidgetRegistry.widgets || {}).length === 0) {
        root.catalogueNudged = true
        root.run("omarchy-shell shell rescanPlugins")
      }
    }
  }

  function run(command) {
    if (!command) return

    Util.execDetached(command)
  }

  // A flat zone has no glass to see through: accepted, ignored. (The host asks
  // for `cycleBackground`; `toggleTransparency` is what the bar called it before.)
  function cycleBackground() { }
  function toggleTransparency() { cycleBackground() }

  function rawLayoutSection(config, region) {
    if (!Util.isPlainObject(config.bar)) config.bar = {}
    if (!Util.isPlainObject(config.bar.layout)) config.bar.layout = {}
    if (!Array.isArray(config.bar.layout[region])) config.bar.layout[region] = []

    return config.bar.layout[region]
  }

  function rawEntryIndex(entries, name) {
    for (var i = 0; i < entries.length; i++) {
      if (root.entryId(entries[i]) === name) return i
    }

    return -1
  }

  function moveModuleInConfig(config, fromRegion, fromName, toRegion, beforeName) {
    var fromEntries = rawLayoutSection(config, fromRegion)
    var toEntries = rawLayoutSection(config, toRegion)
    var fromIndex = rawEntryIndex(fromEntries, fromName)
    if (fromIndex < 0) return false

    var toIndex = beforeName ? rawEntryIndex(toEntries, beforeName) : toEntries.length
    if (toIndex < 0) toIndex = toEntries.length

    if (fromRegion === toRegion && fromIndex === toIndex) return false

    var movedEntry = fromEntries[fromIndex]
    fromEntries.splice(fromIndex, 1)

    if (fromRegion === toRegion && fromIndex < toIndex) toIndex -= 1
    if (toIndex < 0) toIndex = 0
    if (toIndex > toEntries.length) toIndex = toEntries.length
    if (fromRegion === toRegion && fromIndex === toIndex) {
      fromEntries.splice(fromIndex, 0, movedEntry)
      return false
    }

    toEntries.splice(toIndex, 0, movedEntry)
    return true
  }

  function dropBarModule(source, toRegion, beforeName) {
    if (!source || !source.region || !source.moduleName || !toRegion) return false
    if (source.region === toRegion && source.moduleName === beforeName) return false
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return false

    var changed = false
    root.shell.mutateShellConfig(function(config) {
      changed = moveModuleInConfig(config, source.region, source.moduleName, toRegion, beforeName)
    })
    return changed
  }

  function moduleDropAtScene(scenePoint, sourceSlot) {
    var sourceWindow = root.slotWindow(sourceSlot) || root.barDragWindow
    if (sourceWindow && sourceWindow.contentItem) {
      var barPoint = sourceWindow.contentItem.mapFromItem(null, scenePoint.x, scenePoint.y)
      if (barPoint.x < 0 || barPoint.x > sourceWindow.contentItem.width ||
          barPoint.y < 0 || barPoint.y > sourceWindow.contentItem.height)
        return null
    }

    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || slot === sourceSlot || !slot.visible || slot.width <= 0 || slot.height <= 0) continue
      if (sourceWindow && !root.sameWindow(root.slotWindow(slot), sourceWindow)) continue

      var slotPoint = { x: slot.x, y: slot.y }
      try {
        slotPoint = slot.mapToItem(null, 0, 0)
      } catch (e) {
      }

      candidates.push({
        slot: slot,
        x: slotPoint.x,
        y: slotPoint.y,
        width: slot.width,
        height: slot.height
      })
    }

    return BarModel.nearestDropTarget(candidates, scenePoint, root.vertical)
  }

  function visibleModuleSlot(region, name, sourceSlot) {
    var sourceWindow = root.slotWindow(sourceSlot) || root.barDragWindow
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || slot === sourceSlot || slot.region !== region || slot.moduleName !== name ||
          !slot.visible || slot.width <= 0 || slot.height <= 0) continue
      if (sourceWindow && !root.sameWindow(root.slotWindow(slot), sourceWindow)) continue
      return slot
    }

    return null
  }

  function nextVisibleModuleName(region, afterName, sourceSlot) {
    var entries = layoutEntries(region)
    var found = false
    for (var i = 0; i < entries.length; i++) {
      var name = entryId(entries[i])
      if (!found) {
        found = name === afterName
        continue
      }

      if (visibleModuleSlot(region, name, sourceSlot)) return name
    }

    return ""
  }

  function dropBarModuleAtTarget(sourceSlot, targetSlot, afterTarget) {
    if (!sourceSlot || !targetSlot) return false

    var beforeName = afterTarget ? nextVisibleModuleName(targetSlot.region, targetSlot.moduleName, sourceSlot) : targetSlot.moduleName
    return dropBarModule(sourceSlot, targetSlot.region, beforeName)
  }

  function moduleTargetClickable(target) {
    return target
      && target.visible !== false
      && target.opacity !== 0
      && target.interactive !== false
      && target.pressable !== false
      && target.concealed !== true
      && typeof target.triggerPress === "function"
  }

  function moduleClickTargetAt(slot, localX, localY) {
    for (var i = clickTargets.length - 1; i >= 0; i--) {
      var target = clickTargets[i]
      if (!moduleTargetClickable(target)) continue

      var targetPoint = { x: localX, y: localY }
      try {
        targetPoint = slot.mapToItem(target, localX, localY)
      } catch (e) {
        continue
      }

      if (targetPoint.x >= 0 && targetPoint.x <= target.width &&
          targetPoint.y >= 0 && targetPoint.y <= target.height) {
        return target
      }
    }

    if (moduleTargetClickable(slot.activeItem)) return slot.activeItem
    return null
  }

  function pressModuleClickTarget(slot, button, localX, localY) {
    var target = moduleClickTargetAt(slot, localX, localY)
    if (!target) return false

    target.triggerPress(button)
    return true
  }

  function colorHex(colorValue) {
    var c = colorValue
    if (typeof c === "string") c = Qt.color(c)
    function hexChannel(value) {
      var s = Math.round(Util.clamp(value, 0, 1) * 255).toString(16)
      return s.length < 2 ? "0" + s : s
    }
    return "#" + hexChannel(c.r) + hexChannel(c.g) + hexChannel(c.b)
  }

  // (The stock bar's transparent-foreground probe, which runs
  // omarchy-bar-text-color to pick a text colour over the wallpaper, is gone
  // with the transparency it served.)
  function setRequestedTransparency(value) { requestedTransparent = false }

  function runProcess(process) {
    if (!process.running)
      process.running = true
  }

  function showTooltip(target, text) {
    clearTooltip()

    if (!targetTooltipHovered(target) || !text) {
      tooltipRequest += 1
      return
    }

    var request = tooltipRequest + 1
    tooltipRequest = request
    pendingTooltipTarget = target
    pendingTooltipText = text

    Qt.callLater(function() {
      if (request !== tooltipRequest) return
      if (!targetTooltipHovered(pendingTooltipTarget)) {
        clearTooltip()
        return
      }
      tooltipTarget = pendingTooltipTarget
      tooltipText = pendingTooltipText
      pendingTooltipTarget = null
      pendingTooltipText = ""
      tooltipTimer.restart()
    })
  }

  function hideTooltip(target) {
    if (tooltipTarget !== target && pendingTooltipTarget !== target) return

    tooltipRequest += 1
    clearTooltip()
  }

  Timer {
    id: tooltipTimer
    interval: 400
    onTriggered: {
      if (root.targetTooltipHovered(root.tooltipTarget)) root.tooltipShown = true
      else root.clearTooltip()
    }
  }

  Timer {
    interval: 100
    running: root.tooltipShown
    repeat: true
    onTriggered: if (!root.targetTooltipHovered(root.tooltipTarget)) root.hideTooltip(root.tooltipTarget)
  }

  // Presence of the `bar-off` flag = bar hidden. Watching the parent toggles
  // directory because FileView can't observe a file that doesn't exist yet,
  // and the flag is created/removed by `omarchy-toggle-bar`.
  Process {
    id: barHiddenProbe
    running: true
    command: ["bash", "-c", "[[ -f $HOME/.local/state/omarchy/toggles/bar-off ]] && echo yes || echo no"]
    stdout: SplitParser { onRead: function(line) { root.barHidden = String(line).trim() === "yes" } }
  }
  FileView {
    path: root.home + "/.local/state/omarchy/toggles"
    watchChanges: true
    printErrors: false
    onFileChanged: barHiddenProbe.running = true
  }

  // QUADRILLE_DEBUG_SURFACES=1 only: show a tooltip without a pointer, on the
  // `index`-th click target, to read its first frames in the log (SurfaceProbe).
  IpcHandler {
    target: "quadrille.debug"
    enabled: Quickshell.env("QUADRILLE_DEBUG_SURFACES") === "1"

    function tooltip(index: int, text: string): string {
      var targets = root.clickTargets
      if (!targets || index < 0 || index >= targets.length) return "no such target (" + (targets ? targets.length : 0) + ")"
      root.tooltipTarget = targets[index]
      root.tooltipText = text
      root.tooltipShown = true
      return "ok"
    }
    function targets(): string { return String(root.clickTargets ? root.clickTargets.length : 0) }
  }

  // The directory watch can permanently stop delivering events after flag
  // changes land in quick succession, stranding the bar off screen until the
  // shell restarts. `omarchy-toggle-bar` nudges this after flipping the flag
  // so the probe re-reads it even when the watch has gone quiet.
  //
  // A ShellIpc, as stock's is: omarchy-shell reaches it over the shell's own
  // socket, and the first live copy leads, so a handler registered while its
  // predecessor is still being torn down (a hot switch of bars) takes over.
  ShellIpc {
    target: "omarchy.bar"

    // Start rather than restart: a probe already in flight was launched by the
    // directory watch after the flag flipped, so its answer is current, and
    // killing it here can swallow the result entirely.
    function syncHidden(): void {
      barHiddenProbe.running = true
    }

  }

  // Hyprland's window list does not follow fullscreen on its own, and each
  // BarPanel reads it to drop its input under a fullscreen window. Scrolling
  // layouts change what is fullscreen by moving focus alone, and a special
  // workspace shown over the active one changes what covers the bar.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "fullscreen" || name === "activewindowv2" || name === "moveworkspacev2") {
        Hyprland.refreshToplevels()
        Hyprland.refreshWorkspaces()
      } else if (name === "activespecial") {
        Hyprland.refreshMonitors()
      }
    }
  }

  // The screens a fullscreen window covers, by name, as each BarPanel reports
  // it. The widgets that keep animating hidden (a scrolling title) are told, so
  // they stand still under it.
  property var fullscreenScreens: ({})
  function noteFullscreen(screenName, covered) {
    var name = String(screenName || "")
    if (!name || (root.fullscreenScreens[name] === true) === covered) return
    var next = {}
    for (var key in root.fullscreenScreens) next[key] = root.fullscreenScreens[key]
    if (covered) next[name] = true
    else delete next[name]
    root.fullscreenScreens = next
  }

  // Whether every screen's bar is on screen with its widgets in it, where the
  // layout has any. A bar maps empty and fills as its widgets load, so the
  // shell's startup cover asks before it fades (shell.desktopReady).
  function drawn() {
    var wanted = false
    var sections = ["left", "centerBegin", "center", "centerEnd", "right"]
    for (var i = 0; i < sections.length; i++) if (root.layoutEntries(sections[i]).length > 0) wanted = true
    return panels.instances.every(function(panel) { return panel.presented }) &&
      (!wanted || moduleSlots.some(function(slot) {
        return slot && slot.visible && slot.width > 0 && slot.height > 0
      }))
  }

  // QUADRILLE_ONLY_SCREEN=NAME (a scratch shell only): one bar, on that output.
  readonly property var barScreens: {
    var only = Quickshell.env("QUADRILLE_ONLY_SCREEN")
    return only ? Quickshell.screens.filter(function(s) { return s.name === only }) : Quickshell.screens
  }

  Variants {
    id: panels
    model: root.barScreens

    delegate: Component {
      BarPanel {
        required property var modelData

        screen: modelData
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      DragGhostPanel {
        required property var modelData

        screen: modelData
        ghostScreen: modelData
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      BarMoveGhostPanel {
        required property var modelData

        screen: modelData
        ghostScreen: modelData
      }
    }
  }

  component BarPanel: PanelWindow {
    id: barWindow

    // Hiding parks the bar just past its screen edge instead of unmapping it.
    // Unmapping frees the layer surface and the whole scene graph, so every
    // reveal has to rebuild them — new surface, re-shaped glyphs, re-uploaded
    // textures — which measures ~150ms against ~20ms to tear down. Parking
    // keeps the surface alive, so showing is only a margin change.
    exclusionMode: root.barHidden ? ExclusionMode.Ignore : ExclusionMode.Auto

    // The pixel grid of THIS window: a virtual pixel is a whole number of its
    // device pixels, so what it is depends on the screen it is on. `g.bar` is
    // the bar's frame (16 vpx); the layer surface is that rounded up to a whole
    // logical pixel (29 at scale 1.666667, where 16 vpx are 28.8), and the
    // frame sits at the surface's origin.
    readonly property var g: Px.forWindow(barWindow)

    // Where the centre group (the anchored clock and what flanks it) ends, in
    // window coordinates: the left and right sections may grow up to it, and
    // the elastic widgets in them (the tray) are given what is left.
    property real centerLeftEdge: width / 2
    property real centerRightEdge: width / 2

    // Whether a real fullscreen window covers this screen, which Hyprland hides
    // the bar under. A special workspace shown over the active one is checked in
    // its place: it exposes the bar above the workspace beneath it.
    readonly property bool underFullscreen: {
      var monitor = Hyprland.monitorFor(screen)
      var workspace = monitor ? monitor.activeWorkspace : null
      var ipc = monitor ? monitor.lastIpcObject : null
      var special = ipc ? ipc.specialWorkspace : null
      return !!workspace && !!ipc && BarModel.fullscreenOn(Hyprland.toplevels.values,
        workspace.id, workspace.hasFullscreen, special ? special.name : null,
        { x: ipc.x, y: ipc.y, width: screen.width, height: screen.height })
    }
    onUnderFullscreenChanged: root.noteFullscreen(screen ? screen.name : "", underFullscreen)
    Component.onCompleted: root.noteFullscreen(screen ? screen.name : "", underFullscreen)
    Component.onDestruction: root.noteFullscreen(screen ? screen.name : "", false)

    // A monitor's geometry moves its windows' coordinates with it.
    Connections {
      target: barWindow.screen
      function onGeometryChanged() {
        Hyprland.refreshMonitors()
        Hyprland.refreshToplevels()
      }
    }

    // While this window's widget or bar-move drag is live, the pointer must stay
    // on the surface: dropping the input region under it would end the gesture
    // with a synthesized release. sameWindow, not identity: the drag records the
    // QsWindow interface of the slot's window, which is not this PanelWindow.
    readonly property bool dragActive: (root.barDragSource !== null && root.sameWindow(root.barDragWindow, barWindow)) ||
      (root.barMoveActive && root.sameWindow(root.barMoveWindow, barWindow))

    // Under a fullscreen window nothing takes input. Hyprland 0.56 passes the
    // pointer through a hidden top layer only while it holds the layer below
    // the fullscreen window, and lifts every layer on the monitor back above
    // it whenever a window on any other workspace leaves fullscreen, or the
    // layer remaps. The invisible bar would then take the clicks meant for
    // the top of the fullscreen window.
    mask: underFullscreen && !dragActive ? noInputRegion : null

    Region {
      id: noInputRegion
    }

    // The surface is the strip and nothing more. Its edge and thickness follow
    // the bar through `settle`, below: a resize commits the new size with the
    // last buffer still attached, and Hyprland draws that buffer across the new
    // size until a frame at it lands, which stretches the strip's contents. So
    // a resize settles: the contents go away, the surface resizes behind a
    // plain ground frame, and the contents come back once a frame at the new
    // size is up. Until its first frame is up the surface follows the bar
    // directly. (Stock does the same on a clear bar; see Bar.qml of omarchy.bar.)
    readonly property int thickness: g.barWindow
    property string surfaceEdge: root.position
    property int surfaceThickness: thickness
    readonly property bool surfaceVertical: surfaceEdge === "left" || surfaceEdge === "right"

    // The surface has put up a frame of its own: the startup cover asks (drawn).
    property bool presented: false
    // clearing: waiting on a plain frame before resizing. revealing: waiting on
    // a frame at the new size before showing the contents again.
    property string settle: ""
    property int settleFrames: 0
    // A binding, so the contents are gone in the next frame whatever order the
    // position and thickness handlers run in.
    readonly property bool resizeDue: presented && (root.vertical !== surfaceVertical || thickness !== surfaceThickness)

    function holdSurface() {
      surfaceEdge = root.position
      surfaceThickness = thickness
    }

    function finishSettle() {
      settleWatchdog.stop()
      holdSurface()
      settle = ""
    }

    function requestFrame() {
      var window = barStrip.Window.window
      if (window) window.update()
    }

    // Runs once every binding on the position and thickness has caught up.
    // Mid-settle, the resize takes whatever is current when it lands. Moving
    // between opposite edges keeps the size, and with nothing on screen to
    // stretch, a resize needs no settle either.
    function follow() {
      if (!presented || settle !== "") return
      if (resizeDue && visible && !root.barHidden && !underFullscreen && surfaceThickness > 0 && thickness > 0) {
        settle = "clearing"
        settleFrames = 0
        settleWatchdog.restart()
        requestFrame()
      } else {
        holdSurface()
      }
    }

    onThicknessChanged: followLater.restart()
    Connections {
      target: root
      function onPositionChanged() { followLater.restart() }
      function onBarHiddenChanged() { if (root.barHidden && barWindow.settle !== "") barWindow.finishSettle() }
    }

    Timer {
      id: followLater
      interval: 0
      onTriggered: barWindow.follow()
    }

    // Frames stop for a surface Hyprland isn't showing, such as one on an
    // output that went to sleep mid-settle.
    Timer {
      id: settleWatchdog
      interval: 500
      onTriggered: if (barWindow.settle !== "") barWindow.finishSettle()
    }

    Connections {
      target: !barWindow.presented && barWindow.visible ? barStrip.Window.window : null
      function onFrameSwapped() {
        barWindow.holdSurface()
        barWindow.presented = true
      }
    }

    // Counts this window's own presented frames, asking for the next each
    // time. Two after the contents go, the plain one is up even with a frame
    // already in flight.
    Connections {
      target: barWindow.settle !== "" ? barStrip.Window.window : null
      function onFrameSwapped() {
        barWindow.settleFrames++
        if (barWindow.settle === "clearing") {
          if (barWindow.settleFrames >= 2) {
            barWindow.holdSurface()
            barWindow.settle = "revealing"
            barWindow.settleFrames = 0
          }
        } else if (barWindow.resizeDue) {
          barWindow.settle = "clearing"
          barWindow.settleFrames = 0
          settleWatchdog.restart()
        } else {
          var span = barWindow.surfaceVertical ? barWindow.width : barWindow.height
          if (span === barWindow.surfaceThickness && barWindow.settleFrames >= 1) {
            barWindow.finishSettle()
            return
          }
        }
        barWindow.requestFrame()
      }
    }

    // Parked by its whole thickness, so none of it stays on screen.
    margins {
      top: root.barHidden && barWindow.surfaceEdge === "top" ? -barWindow.surfaceThickness : 0
      bottom: root.barHidden && barWindow.surfaceEdge === "bottom" ? -barWindow.surfaceThickness : 0
      left: root.barHidden && barWindow.surfaceEdge === "left" ? -barWindow.surfaceThickness : 0
      right: root.barHidden && barWindow.surfaceEdge === "right" ? -barWindow.surfaceThickness : 0
    }

    anchors { top: barWindow.surfaceEdge === "top" || barWindow.surfaceVertical; bottom: barWindow.surfaceEdge === "bottom" || barWindow.surfaceVertical; left: barWindow.surfaceEdge === "left" || !barWindow.surfaceVertical; right: barWindow.surfaceEdge === "right" || !barWindow.surfaceVertical }

    implicitWidth: surfaceVertical ? surfaceThickness : 0
    implicitHeight: surfaceVertical ? 0 : surfaceThickness
    color: root.transparent ? "transparent" : root.background
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "omarchy-bar"
    WlrLayershell.layer: WlrLayer.Top

    // What the bar draws: the widgets and the hairline, gone while a resize
    // settles (the ground behind it is the window's own colour).
    Item {
      id: barStrip
      anchors.fill: parent
      opacity: barWindow.settle === "" && !barWindow.resizeDue ? 1 : 0

      Loader {
        anchors.fill: parent
        sourceComponent: root.vertical ? verticalBar : horizontalBar
      }

      // The bar's one hairline, on the edge that faces the desktop: the rule
      // that says where the zone ends.
      Rectangle {
        color: Role.edge
        antialiasing: false
        x: root.position === "left" ? barWindow.g.bar - barWindow.g.hair : 0
        y: root.position === "top" ? barWindow.g.bar - barWindow.g.hair : 0
        width: root.vertical ? barWindow.g.hair : parent.width
        height: root.vertical ? parent.height : barWindow.g.hair
      }
    }

    PopupWindow {
      id: tooltipWindow

      visible: root.tooltipShown && root.tooltipTarget !== null && root.tooltipText !== "" && root.targetBelongsToWindow(root.tooltipTarget, barWindow)
      color: "transparent"
      implicitWidth: Math.ceil(tooltipBubble.implicitWidth)
      implicitHeight: Math.ceil(tooltipBubble.implicitHeight)

      SurfaceProbe {
        window: tooltipWindow
        tag: "tooltip"
        extra: function() { return "bubble=" + tooltipBubble.implicitWidth + "x" + tooltipBubble.implicitHeight + " bubbleUnit=" + tooltipBubble.g.unit.toFixed(4) + " bar=" + (barWindow.screen ? barWindow.screen.name : "?") + " text=" + JSON.stringify(root.tooltipText) }
      }

      anchor {
        id: tooltipAnchor
        window: barWindow
        adjustment: PopupAdjustment.Slide
        edges: Edges.Top | Edges.Left
        gravity: Edges.Bottom | Edges.Right
        rect.width: 1
        rect.height: 1

        onAnchoring: {
          var target = root.tooltipTarget
          if (!root.targetBelongsToWindow(target, barWindow)) return

          var popupWidth = tooltipWindow.implicitWidth
          var popupHeight = tooltipWindow.implicitHeight
          var localX = target.width / 2 - popupWidth / 2
          var localY = target.height + barWindow.g.px(3)

          if (root.position === "bottom") {
            localY = -popupHeight - barWindow.g.px(3)
          } else if (root.position === "left") {
            localX = target.width + barWindow.g.px(3)
            localY = target.height / 2 - popupHeight / 2
          } else if (root.position === "right") {
            localX = -popupWidth - barWindow.g.px(3)
            localY = target.height / 2 - popupHeight / 2
          }

          var point = barWindow.contentItem.mapFromItem(target, localX, localY)
          tooltipAnchor.rect.x = barWindow.g.snap(point.x)
          tooltipAnchor.rect.y = barWindow.g.snap(point.y)
        }
      }

      Settle { id: tooltipSettle; window: tooltipWindow }

      Rectangle {
        id: tooltipBubble
        visible: tooltipSettle.ready
        readonly property var g: Px.of(tooltipBubble)
        readonly property var lines: String(root.tooltipText).split("\n")
        readonly property int columns: {
          var widest = 0
          for (var i = 0; i < lines.length; i++) widest = Math.max(widest, Array.from(lines[i]).length)
          return widest
        }
        // A hairline, 3 vpx of air either side of the ink and 1 above and below.
        implicitWidth: columns * g.cellW + g.px(2 + 5)
        implicitHeight: lines.length * g.line + g.px(2 + 2)
        color: Role.edge
        antialiasing: false

        Rectangle {
          anchors.fill: parent
          anchors.margins: tooltipBubble.g.hair
          color: Role.raised
          antialiasing: false
        }
        Column {
          x: tooltipBubble.g.px(3)
          y: tooltipBubble.g.px(2)
          Repeater {
            model: tooltipBubble.lines
            PixelText {
              required property string modelData
              text: modelData
              ink: Role.ink
            }
          }
        }
      }
    }

    Component {
      id: horizontalBar

      Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: barWindow.g.bar

        CenterModules { anchors.fill: parent }

        LeftModules {
          anchors.left: parent.left
          anchors.leftMargin: barWindow.g.gap
          anchors.top: parent.top
          maxWidth: Math.max(0, barWindow.centerLeftEdge - 2 * barWindow.g.gap)
        }

        RightModules {
          // right-aligned, but on the grid counted from the window's origin: a
          // surface 2560 device px wide is not a multiple of the 3-px unit, so
          // anchoring to its right edge would put this section one pixel off
          x: barWindow.g.floor(barWindow.width - barWindow.g.gap - width)
          anchors.top: parent.top
          maxWidth: Math.max(0, barWindow.width - barWindow.g.gap - (barWindow.centerRightEdge + barWindow.g.gap))
        }
      }
    }

    Component {
      id: verticalBar

      Item {
        anchors.fill: parent

        CenterModules { anchors.fill: parent }

        LeftModules {
          anchors.top: parent.top
          anchors.topMargin: barWindow.g.gap
          anchors.horizontalCenter: parent.horizontalCenter
        }

        RightModules {
          anchors.bottom: parent.bottom
          anchors.bottomMargin: barWindow.g.gap
          anchors.horizontalCenter: parent.horizontalCenter
        }
      }
    }
  }

  Component { id: emptyModuleComponent; Item { implicitWidth: 0; implicitHeight: 0; visible: false } }

  // Stock widgets replaced outright by pixel-drawn ones. (Workspaces are
  // drawn for a horizontal bar only; a vertical bar keeps the stock widget.)
  Component { id: menuReplacement; QMenu { } }
  Component { id: workspacesReplacement; QWorkspaces { } }
  // The pixel tray is on; QUADRILLE_PIXEL_TRAY=0 in the shell's environment (or
  // false here) brings the stock tray back.
  property bool pixelTray: Quickshell.env("QUADRILLE_PIXEL_TRAY") !== "0"
  Component { id: trayReplacement; QTray { } }
  Component { id: indicatorsReplacement; QIndicators { } }
  function replacementFor(id) {
    switch (id) {
      case "omarchy.menu": return menuReplacement
      case "omarchy.workspaces": return root.vertical ? null : workspacesReplacement
      // QTray (skins/QTray.qml). A freeze of the shell's IPC was once seen with fake
      // tray items registered; it could not be reproduced in four setups (NOTES.md,
      // "The tray hang"), so `pixelTray` is on; it is the switch back to the stock tray.
      case "omarchy.tray": return root.vertical || !root.pixelTray ? null : trayReplacement
      case "omarchy.indicators": return root.vertical ? null : indicatorsReplacement
      default: return null
    }
  }

  // Stock widgets that keep running, hidden, under a pixel face.
  Component { id: clockSkin; ClockSkin { } }
  Component { id: keyboardSkin; KeyboardSkin { } }
  Component { id: networkSkin; NetworkSkin { } }
  Component { id: bluetoothSkin; BluetoothSkin { } }
  Component { id: audioSkin; AudioSkin { } }
  Component { id: monitorSkin; MonitorSkin { } }
  Component { id: powerSkin; PowerSkin { } }
  Component { id: weatherSkin; WeatherSkin { } }
  Component { id: updateSkin; UpdateSkin { } }
  Component { id: agentsSkin; AgentsSkin { } }
  Component { id: mediaSkin; MediaSkin { } }
  Component { id: microphoneSkin; MicrophoneSkin { } }
  Component { id: activeWindowSkin; ActiveWindowSkin { } }
  Component { id: mv7plusSkin; Mv7plusSkin { } }
  // Popup clones (plugins/quadrille.audio ... : the host's own panels redrawn on
  // the pixel grid) stand in for the stock widget of the same name. They wear
  // its skin, and, like the stock widget, are handed the bar itself rather than
  // the third-party facade, so a clone sees what the stock popup saw.
  readonly property var popupClones: ({
    "quadrille.audio": "omarchy.audio", "quadrille.bluetooth": "omarchy.bluetooth",
    "quadrille.network": "omarchy.network", "quadrille.monitor": "omarchy.monitor",
    "quadrille.power": "omarchy.power", "quadrille.weather": "omarchy.weather",
    "quadrille.clock": "omarchy.clock", "quadrille.tailscale": "omarchy.tailscale",
    "quadrille.agents": "omarchy.agents"
  })
  function stockIdOf(id) { return root.popupClones[id] || id }
  // The id the layout actually holds for `id`: itself, or the clone that took
  // its place (the center anchor says omarchy.clock; after the clock is cloned
  // the layout says quadrille.clock, and the host does not rewrite the anchor).
  function anchorIn(id, layout) {
    if (!id || !layout) return id
    var found = ""
    var regions = ["left", "center", "right"]
    for (var r = 0; r < regions.length; r++) {
      var list = layout[regions[r]]
      if (!Array.isArray(list)) continue
      for (var i = 0; i < list.length; i++) {
        var eid = BarModel.entryId(list[i])
        if (eid === id) return id
        if (!found && root.stockIdOf(eid) === id) found = eid
      }
    }
    return found || id
  }
  Component { id: elsewhenSkin; ElsewhenSkin { } }
  function skinFor(id) {
    switch (root.stockIdOf(id)) {
      case "omarchy.elsewhen": return elsewhenSkin
      case "omarchy.clock": return clockSkin
      case "omarchy.keyboard-layout": return keyboardSkin
      case "omarchy.network": return networkSkin
      case "omarchy.bluetooth": return bluetoothSkin
      case "omarchy.audio": return audioSkin
      case "omarchy.monitor": return monitorSkin
      case "omarchy.power": return powerSkin
      case "omarchy.weather": return weatherSkin
      case "omarchy.system-update": return updateSkin
      case "omarchy.agents": return agentsSkin
      case "omarchy.media": return mediaSkin
      case "omarchy.microphone": return microphoneSkin
      case "omarchy.active-window": return activeWindowSkin
      case "omarchy.mv7plus": return mv7plusSkin
      default: return null
    }
  }

  component DragGhostPanel: PanelWindow {
    id: ghostWindow

    required property var ghostScreen
    readonly property bool screenMatches: root.barDragScreen === ghostScreen ||
      (root.barDragScreen && ghostScreen && root.barDragScreen.name && ghostScreen.name && root.barDragScreen.name === ghostScreen.name)
    readonly property bool active: root.barDragSource && root.barDragScreen && screenMatches
    readonly property var sourceItem: root.barDragSource ? root.barDragSource.activeItem : null
    readonly property var g: Px.forWindow(ghostWindow)
    readonly property real ghostPadding: g.hair
    readonly property int ghostWidth: sourceItem ? Math.max(1, Math.ceil(sourceItem.width)) : 1
    readonly property int ghostHeight: sourceItem ? Math.max(1, Math.ceil(sourceItem.height)) : 1

    visible: active && sourceItem !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-drag-ghost"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Visual-only drag feedback. Keep the input region empty so the ghost can
    // sit under the cursor without stealing the MouseArea's active pointer grab.
    mask: Region {}

    Item {
      visible: ghostWindow.visible
      x: Math.round(root.barDragScreenX - root.barDragOffsetX - ghostWindow.ghostPadding)
      y: Math.round(root.barDragScreenY - root.barDragOffsetY - ghostWindow.ghostPadding)
      width: ghostWindow.ghostWidth + ghostWindow.ghostPadding * 2
      height: ghostWindow.ghostHeight + ghostWindow.ghostPadding * 2

      BorderSurface {
        anchors.fill: parent
        color: root.transparent ? "transparent" : root.background
        borderSpec: Border.flat(Role.edge, ghostWindow.g.hair)
        radius: 0
      }

      Image {
        anchors.fill: parent
        anchors.margins: ghostWindow.ghostPadding
        source: root.barDragImageUrl
        fillMode: Image.Stretch
        smooth: false
      }
    }

    Rectangle {
      readonly property var targetRect: root.barDragTargetGeometry

      visible: ghostWindow.active && targetRect !== null
      x: targetRect ? Math.round(targetRect.x) : 0
      y: targetRect ? Math.round(targetRect.y) : 0
      width: targetRect ? targetRect.width : 0
      height: targetRect ? targetRect.height : 0
      color: Role.accent
    }
  }

  component BarMoveGhostPanel: PanelWindow {
    id: moveGhostWindow

    required property var ghostScreen
    readonly property bool screenMatches: root.barMoveScreen === ghostScreen ||
      (root.barMoveScreen && ghostScreen && root.barMoveScreen.name && ghostScreen.name && root.barMoveScreen.name === ghostScreen.name)
    visible: root.barMoveActive && screenMatches
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-move-ghost"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Visual-only preview of the candidate edge. Keep the input region empty
    // so the overlay never steals the gesture area's active pointer grab.
    mask: Region {}

    // One fixed-geometry slab per edge, crossfaded on candidate changes.
    // Resizing a single slab between edges repaints mid-transition and
    // flickers; fading between static ones does not.
    Repeater {
      model: ["top", "bottom", "left", "right"]

      BorderSurface {
        id: edgeSlab

        required property string modelData
        readonly property bool edgeVertical: modelData === "left" || modelData === "right"
        readonly property var g: Px.forWindow(moveGhostWindow)
        readonly property real edgeSize: g.barWindow

        x: modelData === "right" ? parent.width - edgeSize : 0
        y: modelData === "bottom" ? parent.height - edgeSize : 0
        width: edgeVertical ? edgeSize : parent.width
        height: edgeVertical ? parent.height : edgeSize
        color: root.transparent ? "transparent" : root.background
        borderSpec: Border.flat(Role.accent, edgeSlab.g.hair)
        // The candidate edge, drawn the moment it is chosen; nothing fades.
        visible: root.barMoveCandidate === modelData
      }
    }
  }

  function findCenterAnchorEntry() {
    var entries = root.layoutEntries("center")
    var idx = root.entryIndex(entries, root.centerAnchor)
    return idx === -1 ? null : entries[idx]
  }

  component LeftModules: ModuleList {
    entries: root.layoutEntries("left")
    region: "left"
    fixedEdge: "start"
  }

  component RightModules: ModuleList {
    entries: root.layoutEntries("right")
    region: "right"
    fixedEdge: "end"
  }

  // The middle of the bar. The stock bar centers the whole center section as
  // one box; here `bar.centerAnchor` still says which widget sits on the exact
  // middle, the center widgets flank it, and centerBegin and centerEnd hang off
  // the two outer edges of that group, so a widget put in either (`omarchy bar
  // move --section centerEnd`) never moves the anchor.
  component CenterModules: Item {
    id: centerRoot

    readonly property var g: Px.of(centerRoot)
    property var entries: root.layoutEntries("center")
    readonly property bool hasAnchor: root.entryIndex(entries, root.centerAnchor) !== -1
    readonly property var anchorEntry: root.findCenterAnchorEntry()

    Loader {
      anchors.fill: parent
      sourceComponent: root.vertical ? verticalCenterModules : horizontalCenterModules
    }

    Component {
      id: horizontalCenterModules

      Item {
        anchors.fill: parent

        // Where the center group (the anchored clock and what flanks it, else
        // the block) starts and ends. centerBegin and centerEnd hang off these,
        // so the clock stays where it is however much they hold.
        readonly property real groupLeft: centerRoot.hasAnchor ? (beforeList.width > 0 ? beforeList.x : centerAnchorModule.x) : blockList.x
        readonly property real groupRight: centerRoot.hasAnchor ? (afterList.width > 0 ? afterList.x + afterList.width : centerAnchorModule.x + centerAnchorModule.width) : blockList.x + blockList.width

        CenterGestureArea { anchors.fill: parent }

        ModuleList {
          id: blockList
          visible: !centerRoot.hasAnchor
          entries: centerRoot.entries
          region: "center"
          x: centerRoot.g.snap((parent.width - width) / 2)
          y: 0
        }

        ModuleList {
          id: beforeList
          visible: centerRoot.hasAnchor
          entries: root.entriesBefore(centerRoot.entries, root.centerAnchor)
          region: "center"
          fixedEdge: "end"
          anchors.right: centerAnchorModule.left
          anchors.top: centerAnchorModule.top
        }

        ModuleSlot {
          id: centerAnchorModule
          visible: centerRoot.hasAnchor
          entry: centerRoot.anchorEntry
          region: "center"
          x: centerRoot.g.snap((parent.width - width) / 2)
          y: 0
        }

        ModuleList {
          id: afterList
          visible: centerRoot.hasAnchor
          entries: root.entriesAfter(centerRoot.entries, root.centerAnchor)
          region: "center"
          fixedEdge: "start"
          anchors.left: centerAnchorModule.right
          anchors.top: centerAnchorModule.top
        }

        ModuleList {
          id: beginList
          entries: root.layoutEntries("centerBegin")
          region: "centerBegin"
          fixedEdge: "end"
          x: groupLeft - width
          y: 0
        }

        ModuleList {
          id: endList
          entries: root.layoutEntries("centerEnd")
          region: "centerEnd"
          fixedEdge: "start"
          x: groupRight
          y: 0
        }

        Binding {
          target: centerRoot.QsWindow.window
          property: "centerLeftEdge"
          value: beginList.width > 0 ? beginList.x : groupLeft
          restoreMode: Binding.RestoreNone
        }
        Binding {
          target: centerRoot.QsWindow.window
          property: "centerRightEdge"
          value: endList.width > 0 ? endList.x + endList.width : groupRight
          restoreMode: Binding.RestoreNone
        }
      }
    }

    Component {
      id: verticalCenterModules

      Item {
        anchors.fill: parent

        // The same two edges as the horizontal bar's, down the bar.
        readonly property real groupTop: centerRoot.hasAnchor ? (beforeList.height > 0 ? beforeList.y : centerAnchorModule.y) : blockList.y
        readonly property real groupBottom: centerRoot.hasAnchor ? (afterList.height > 0 ? afterList.y + afterList.height : centerAnchorModule.y + centerAnchorModule.height) : blockList.y + blockList.height

        CenterGestureArea { anchors.fill: parent }

        ModuleList {
          id: blockList
          visible: !centerRoot.hasAnchor
          entries: centerRoot.entries
          region: "center"
          anchors.centerIn: parent
        }

        ModuleList {
          id: beforeList
          visible: centerRoot.hasAnchor
          entries: root.entriesBefore(centerRoot.entries, root.centerAnchor)
          region: "center"
          fixedEdge: "end"
          anchors.bottom: centerAnchorModule.top
          anchors.horizontalCenter: centerAnchorModule.horizontalCenter
        }

        ModuleSlot {
          id: centerAnchorModule
          visible: centerRoot.hasAnchor
          entry: centerRoot.anchorEntry
          region: "center"
          anchors.centerIn: parent
        }

        ModuleList {
          id: afterList
          visible: centerRoot.hasAnchor
          entries: root.entriesAfter(centerRoot.entries, root.centerAnchor)
          region: "center"
          fixedEdge: "start"
          anchors.top: centerAnchorModule.bottom
          anchors.horizontalCenter: centerAnchorModule.horizontalCenter
        }

        ModuleList {
          entries: root.layoutEntries("centerBegin")
          region: "centerBegin"
          fixedEdge: "end"
          y: groupTop - height
          anchors.horizontalCenter: parent.horizontalCenter
        }

        ModuleList {
          entries: root.layoutEntries("centerEnd")
          region: "centerEnd"
          fixedEdge: "start"
          y: groupBottom
          anchors.horizontalCenter: parent.horizontalCenter
        }
      }
    }
  }

  component CenterGestureArea: MouseArea {
    id: gestureArea

    property bool dragging: false
    property bool suppressClick: false
    property real pressedX: 0
    property real pressedY: 0
    readonly property real dragThreshold: Style.space(4)

    acceptedButtons: Qt.LeftButton
    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
    pressAndHoldInterval: 200

    function startDrag(x, y) {
      if (dragging) return
      dragging = true
      root.beginBarMove(root.targetWindow(gestureArea))
      var scenePoint = gestureArea.mapToItem(null, x, y)
      root.updateBarMove(root.windowScreenPoint(scenePoint, root.barMoveWindow))
    }

    onPressed: function(mouse) {
      dragging = false
      suppressClick = false
      pressedX = mouse.x
      pressedY = mouse.y
    }

    onPressAndHold: function(mouse) {
      // A widget above us propagates its composed press-and-hold down here without
      // ever handing over the grab, so we'd get no release or cancel to end the move.
      if (!gestureArea.pressed) return
      startDrag(mouse.x, mouse.y)
    }

    onPositionChanged: function(mouse) {
      if (!(mouse.buttons & Qt.LeftButton)) return

      if (!dragging) {
        var distance = Math.abs(mouse.x - pressedX) + Math.abs(mouse.y - pressedY)
        if (distance < dragThreshold) return
        startDrag(mouse.x, mouse.y)
        return
      }

      var scenePoint = gestureArea.mapToItem(null, mouse.x, mouse.y)
      root.updateBarMove(root.windowScreenPoint(scenePoint, root.barMoveWindow))
    }

    onReleased: function(mouse) {
      if (!dragging) return
      dragging = false
      suppressClick = true
      root.finishBarMove()
      mouse.accepted = true
    }

    onCanceled: {
      dragging = false
      suppressClick = false
      root.clearBarMove()
    }

    onClicked: function(mouse) {
      if (suppressClick) {
        suppressClick = false
        mouse.accepted = true
      }
    }

    onDoubleClicked: function(mouse) {
      if (suppressClick) {
        suppressClick = false
        return
      }
      if (mouse.button === Qt.LeftButton) {
        root.toggleTransparency()
        mouse.accepted = true
      }
    }
  }

  component ModuleList: Loader {
    id: moduleListRoot

    property var entries: []
    property string region: ""
    // The edge of its slots that stays put when one grows ("start" is the left or top,
    // "end" the right or bottom, "center" a list that grows both ways), which the hidden
    // indicators read to decide which side they reveal on.
    property string fixedEdge: "center"
    // The most the list may take, and what of it the non-elastic slots already do:
    // the rest is the room the elastic ones (the tray, a title) share.
    property real maxWidth: 1e9
    readonly property real fixedWidth: {
      var row = item
      if (!row) return 0
      var total = 0
      var kids = row.children
      for (var i = 0; i < kids.length; i++) {
        var kid = kids[i]
        if (kid && kid.elastic === false) total += kid.width
      }
      return total
    }

    visible: entries.length > 0
    // A hidden list must not build its modules. The center section declares
    // both an anchored and an unanchored arrangement and shows whichever
    // fits, so leaving the other one loaded mounts every center module
    // twice — two IPC handlers registered for the same target, two clocks
    // ticking, two of every timer and fetch behind them.
    active: visible && entries.length > 0
    sourceComponent: root.vertical ? verticalModuleList : horizontalModuleList
    width: item ? item.implicitWidth : 0
    height: item ? item.implicitHeight : 0

    Component {
      id: horizontalModuleList

      Row {
        spacing: 0

        Repeater {
          model: moduleListRoot.entries

          ModuleSlot {
            required property var modelData
            entry: modelData
            region: moduleListRoot.region
            fixedEdge: moduleListRoot.fixedEdge
            room: Math.max(0, moduleListRoot.maxWidth - moduleListRoot.fixedWidth)
          }
        }
      }
    }

    Component {
      id: verticalModuleList

      Column {
        spacing: 0

        Repeater {
          model: moduleListRoot.entries

          ModuleSlot {
            required property var modelData
            entry: modelData
            region: moduleListRoot.region
            fixedEdge: moduleListRoot.fixedEdge
          }
        }
      }
    }
  }

  component ModuleSlot: Item {
    id: slot

    // This window's grid. A slot is the bar's frame tall (16 vpx) and a whole
    // number of vpx wide, so what is laid out after it stays on device pixels.
    readonly property var g: Px.of(slot)

    required property var entry
    property string region: ""
    // See ModuleList.fixedEdge. Handed on to a widget that declares it (the indicators).
    property string fixedEdge: "center"
    readonly property bool inTraySection: region === "tray"
    readonly property string moduleName: root.entryId(entry)
    readonly property var moduleSettings: root.entrySettings(entry)
    readonly property string customType: root.customModuleType(entry)
    readonly property var registryMetadata: root.barWidgetRegistry.metadataFor(root.canonicalWidgetId(moduleName))
    readonly property bool firstParty: (registryMetadata && registryMetadata.firstParty === true)
      || root.replacementFor(root.canonicalWidgetId(moduleName)) !== null
      || root.popupClones[root.canonicalWidgetId(moduleName)] !== undefined
    readonly property string pluginApiId: registered ? root.canonicalWidgetId(moduleName) : "bar-entry:" + moduleName
    // Re-evaluate when the registry mutates (Component reference changes,
    // plugin enabled/disabled, etc.). Reading the `widgets` property creates
    // the binding dependency — the wrapped function call alone wouldn't.
    readonly property var registryComponent: {
      var w = root.barWidgetRegistry.widgets
      if (customType) return null
      var registryName = root.canonicalWidgetId(moduleName)
      var stock = w[registryName] ? w[registryName].component : null
      // A replacement stands in for its stock widget on a horizontal bar. It
      // does not need the stock widget to be loaded (a cloned menu takes
      // omarchy.menu's bar button away with it), so it does not wait for it.
      var mine = root.replacementFor(registryName)
      return mine ? mine : stock
    }
    // This slot holds one of our own widgets in place of the stock one.
    readonly property bool replaced: root.replacementFor(root.canonicalWidgetId(moduleName)) !== null
    // A pixel face drawn over a stock widget that keeps running hidden.
    readonly property var skinComponent: registered && activeItem && !root.vertical
      ? root.skinFor(root.canonicalWidgetId(moduleName)) : null
    readonly property var skinItem: skinLoader.item
    readonly property bool skinned: skinComponent !== null && skinItem !== null
    // A slot whose widget gives way when the bar runs out of room (the tray, a
    // title, a now-playing line), and what it is offered.
    property real room: 1e9
    readonly property bool elastic: skinned ? skinItem.elastic === true : (activeItem ? activeItem.elastic === true : false)
    readonly property bool qmlCustom: customType === "qml"
    readonly property bool commandCustom: customType === "command"
    readonly property bool registered: registryComponent !== null
    readonly property var activeItem: {
      if (registered) return registryLoader.item
      if (qmlCustom) return qmlLoader.item
      return componentLoader.item
    }
    readonly property bool hovered: moduleHover.hovered
    // A fullscreen window covers this widget's bar surface.
    readonly property bool underFullscreen: root.fullscreenScreens[root.slotScreenName(slot)] === true
    readonly property bool dragSource: root.barDragSource === slot
    readonly property bool panelOpen: root.activePopout === slot.activeItem
    // Modules bigger than the mark they want (a text label in a padded slot,
    // a multi-line stack on a vertical bar) can say how long the open-panel
    // dot should be along the bar, so it tracks what the module paints
    // instead of a fraction of whatever slot it happens to fill.
    // The pointer is over something here that a click would do something to.
    readonly property bool pointable: moduleHover.hovered && !dragSource
      && root.moduleClickTargetAt(slot, moduleHover.point.position.x, moduleHover.point.position.y) !== null
    // The box an open popup is marked with corner brackets around.
    readonly property rect mark: skinned ? skinItem.mark : Qt.rect(0, slot.g.px(2), slot.width, slot.g.px(12))
    implicitWidth: activeItem && activeItem.visible
      ? (skinned ? skinItem.implicitWidth : (root.vertical ? g.barWindow : g.whole(activeItem.implicitWidth))) : 0
    implicitHeight: activeItem && activeItem.visible ? (root.vertical ? activeItem.implicitHeight : g.bar) : 0
    width: implicitWidth
    height: implicitHeight
    z: modulePointer.dragging ? 100 : 0

    Component.onCompleted: root.registerModuleSlot(slot)
    Component.onDestruction: {
      if (root.barDragSource === slot) root.clearBarDrag()
      root.unregisterModuleSlot(slot)
    }

    HoverHandler { id: moduleHover }

    // Under the cursor a thing a click would do something to steps up to
    // raised; the slot being dragged is a raised blank.
    Rectangle {
      visible: slot.pointable || slot.dragSource
      x: 0; y: slot.g.px(2)
      width: parent.width; height: slot.g.px(12)
      antialiasing: false
      color: Role.raised
    }

    Loader {
      id: componentLoader
      active: !slot.qmlCustom && !slot.registered
      sourceComponent: slot.commandCustom ? customCommandModuleComponent : emptyModuleComponent
      anchors.fill: parent
      opacity: slot.skinned || slot.dragSource ? 0 : 1
      onLoaded: {
        slot.injectProps()
        Qt.callLater(slot.injectProps)
      }
    }

    Loader {
      id: registryLoader
      active: slot.registered
      sourceComponent: slot.registered ? slot.registryComponent : null
      anchors.fill: parent
      opacity: slot.skinned || slot.dragSource ? 0 : 1
      onLoaded: {
        slot.injectProps()
        Qt.callLater(slot.injectProps)
      }
    }

    Loader {
      id: qmlLoader
      active: slot.qmlCustom
      source: slot.qmlCustom ? root.customModuleSource(slot.entry) : ""
      anchors.fill: parent
      opacity: slot.skinned || slot.dragSource ? 0 : 1
      onLoaded: {
        slot.injectProps()
        Qt.callLater(slot.injectProps)
      }
    }

    Loader {
      id: skinLoader
      active: slot.skinComponent !== null
      sourceComponent: slot.skinComponent
      anchors.fill: parent
      visible: !slot.dragSource
    }
    Binding { target: skinLoader.item; property: "host"; value: slot.activeItem; when: skinLoader.item !== null }
    Binding { target: skinLoader.item; property: "bar"; value: root; when: skinLoader.item !== null }
    Binding { target: skinLoader.item; property: "hot"; value: slot.pointable; when: skinLoader.item !== null }
    Binding { target: skinLoader.item; property: "open"; value: slot.panelOpen; when: skinLoader.item !== null }
    Binding { target: skinLoader.item; property: "room"; value: slot.room; when: skinLoader.item !== null; restoreMode: Binding.RestoreNone }
    Binding { target: slot.activeItem; property: "room"; value: slot.room; when: slot.activeItem !== null && slot.replaced; restoreMode: Binding.RestoreNone }

    // An open popup is marked by the corners of its button, not a dot: a
    // selection is brackets.
    Loader {
      active: slot.panelOpen && !slot.dragSource && slot.width > 0
      x: slot.mark.x; y: slot.mark.y
      width: slot.mark.width; height: slot.mark.height
      z: 50
      sourceComponent: Component { Brackets { arm: 3 } }
    }

    MouseArea {
      id: modulePointer

      property bool dragging: false
      property bool suppressClick: false
      property real pressedX: 0
      property real pressedY: 0
      readonly property bool canReorder: root.shell && typeof root.shell.mutateShellConfig === "function"
      readonly property real dragThreshold: Style.space(4)

      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      enabled: slot.visible && slot.width > 0 && slot.height > 0
      propagateComposedEvents: true
      // Only the hovered slot needs the hit test; the hover handler's point is
      // the pointer's, where this area's own mouseX stays at its last event.
      cursorShape: moduleHover.hovered && root.moduleClickTargetAt(slot, moduleHover.point.position.x, moduleHover.point.position.y) ? Qt.PointingHandCursor : Qt.ArrowCursor
      // Do not assign drag.target here: ModuleSlot is owned by Row/Column
      // positioners, and mutating slot.x/slot.y can leave stale offsets that
      // make neighboring modules overlap after a small aborted drag.

      onPressed: function(mouse) {
        dragging = false
        suppressClick = false
        pressedX = mouse.x
        pressedY = mouse.y
        root.clearBarDrag()
      }

      onPositionChanged: function(mouse) {
        if (!canReorder || !(mouse.buttons & Qt.LeftButton)) return

        var distance = Math.abs(mouse.x - pressedX) + Math.abs(mouse.y - pressedY)
        if (distance >= dragThreshold) {
          if (!dragging) {
            root.barDragWindow = root.targetWindow(slot.activeItem) || root.targetWindow(slot)
            root.barDragScreen = root.barDragWindow ? root.barDragWindow.screen : null
            root.barDragOffsetX = pressedX
            root.barDragOffsetY = pressedY
            root.captureBarDragGhost(slot)
            root.barDragSource = slot
          }
          dragging = true
          root.hideTooltip(slot.activeItem)
        }

        if (dragging) {
          var scenePoint = slot.mapToItem(null, mouse.x, mouse.y)
          var screenPoint = root.barDragScreenPoint(scenePoint)
          root.barDragSceneX = scenePoint.x
          root.barDragSceneY = scenePoint.y
          root.barDragScreenX = screenPoint.x
          root.barDragScreenY = screenPoint.y

          var drop = root.moduleDropAtScene(scenePoint, slot)
          root.barDragTarget = drop ? drop.slot : null
          root.barDragAfter = drop ? drop.after : false
          root.barDragTargetGeometry = drop ? root.dropMarkerRect(drop.slot, drop.after) : null
        }
      }

      onReleased: function(mouse) {
        var wasDragging = dragging
        var targetSlot = root.barDragTarget
        var afterTarget = root.barDragAfter

        if (wasDragging) suppressClick = true

        dragging = false
        root.clearBarDrag()

        if (wasDragging && targetSlot) {
          root.dropBarModuleAtTarget(slot, targetSlot, afterTarget)
          mouse.accepted = true
        } else if (!wasDragging) {
          mouse.accepted = false
        }
      }

      onCanceled: {
        dragging = false
        suppressClick = false
        root.clearBarDrag()
      }

      onClicked: function(mouse) {
        if (suppressClick) {
          suppressClick = false
          mouse.accepted = true
          return
        }

        if (!root.pressModuleClickTarget(slot, mouse.button, mouse.x, mouse.y)) mouse.accepted = false
      }
    }

    onActiveItemChanged: Qt.callLater(injectProps)
    onModuleSettingsChanged: injectProps()
    onUnderFullscreenChanged: injectProps()
    onFixedEdgeChanged: injectProps()

    function injectProps() {
      var target = activeItem
      if (!target) return
      if ("bar" in target) target.bar = firstParty
        ? root : root.pluginBarApiFor(pluginApiId, moduleName, registered)
      if ("moduleName" in target) target.moduleName = moduleName
      if ("settings" in target) target.settings = moduleSettings
      if ("fixedEdge" in target) target.fixedEdge = fixedEdge
      if ("inTraySection" in target) target.inTraySection = inTraySection
      // The stock widgets that animate by themselves ask (BarWidget); a third
      // party's only if it says it can cope (`acceptsUnderFullscreen`).
      if ("underFullscreen" in target && ((registered && firstParty) || target.acceptsUnderFullscreen === true))
        target.underFullscreen = underFullscreen
    }

    Component {
      id: customCommandModuleComponent
      CustomCommandModule { entry: slot.entry }
    }
  }

  component CustomCommandModule: WidgetButton {
    id: customRoot

    required property var entry
    readonly property string moduleName: root.entryId(entry)
    readonly property var settings: root.entrySettings(entry)
    property string outputText: ""
    property string outputTooltip: ""
    property bool outputActive: false

    function setting(name, fallback) {
      var value = settings ? settings[name] : undefined
      return value === undefined || value === null ? fallback : value
    }

    function update(raw) {
      var data = Util.parseModuleJson(raw)
      var klass = data.class || data.alt || ""

      outputText = data.text || String(raw || "").trim()
      outputTooltip = data.tooltip || String(setting("tooltip", ""))
      outputActive = klass === "active" || (Array.isArray(klass) && klass.indexOf("active") !== -1)
    }

    bar: root
    text: outputText || String(setting("text", ""))
    tooltipText: outputTooltip || String(setting("tooltip", ""))
    active: outputActive
    keepSpace: setting("keepSpace", false) === true
    horizontalMargin: Number(setting("horizontalMargin", 7.5))
    verticalPadding: Number(setting("verticalPadding", 6))
    fontSize: Number(setting("fontSize", 12))

    onPressed: function(button) {
      var command = ""
      if (button === Qt.RightButton)
        command = String(setting("onRightClick", ""))
      else if (button === Qt.MiddleButton)
        command = String(setting("onMiddleClick", ""))
      else
        command = String(setting("onClick", ""))

      if (command) root.run(command)
    }

    Process {
      id: customProc
      command: ["bash", "-lc", String(customRoot.setting("exec", ""))]
      stdout: StdioCollector {
        waitForEnd: true
        onStreamFinished: customRoot.update(text)
      }
    }

    Timer {
      interval: Math.max(1, Number(customRoot.setting("interval", 5))) * 1000
      running: String(customRoot.setting("exec", "")) !== ""
      repeat: true
      triggeredOnStart: true
      onTriggered: root.runProcess(customProc)
    }
  }
}
