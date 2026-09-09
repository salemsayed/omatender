import QtQuick
import Quickshell.Io
import "Omatender.js" as Model

Item {
  id: root

  property var shell: null
  property var settings: ({})
  property var states: ({})
  property var managedIds: []
  property var hoverSources: []
  property var hoveredWidgetIds: []
  property bool controllerHoverGrace: false
  property var slotAnimations: []
  property var positionerTransitions: []
  property var panelHosts: []
  property bool manualReveal: false
  property var manualRevealDeadlines: ({})
  property var changeEvents: []
  property string lastDropAction: ""
  property string lastDropWidgetId: ""
  property string lastDropError: ""
  property bool reconcilingLayout: false
  property int hiddenCount: 0
  property int revealedCount: 0
  // Of the revealed, the ones that actually come out beside the mark. A
  // widget whose home is another bar section reveals in place instead: it is
  // genuinely on show, but somewhere else entirely on the bar. The two are
  // worth telling apart, because "2 visible" next to a mark with nothing
  // beside it is what a stuck Omatender looks like. The tooltip reports them
  // separately.
  property int groupedRevealedCount: 0
  property int revision: 0

  readonly property var selectedIds: Model.parseWidgetIds(settings.hiddenWidgets)
  readonly property var watchRules: Model.parseWatchRules(settings.watchProperties)
  readonly property var widgetPolicies: Model.parseWidgetPolicies(settings.widgetPolicies)
  readonly property int revealDurationMs: Model.boundedInteger(settings.revealSeconds, 8, 1, 300) * 1000
  readonly property int settleDurationMs: 400
  // A layout commit rebuilds the bar's slots, and a rebuilt widget reports
  // its loading values ("Offline", an empty count) before its real ones. Each
  // step differed from the last real snapshot, so every untouched widget
  // popped out for a status change that was only the bar being rebuilt under
  // it. For this long after the layout changes, observations are ignored and
  // the baseline from before the rebuild is held — the widget is not telling
  // the user anything yet; it is still loading, and when it has loaded it
  // will usually say what it said before. Adopting the loading values as the
  // baseline instead was tried, and turned the real value arriving afterwards
  // into the change. A slot's item cannot be watched for this directly: a JS
  // reference to the destroyed one reads as null, not as a different object.
  //
  // Shell startup is the same story at a larger scale — every widget loads at
  // once, and the network-backed ones take several seconds to report anything
  // real — so it gets a longer window. Harnesses set it to zero.
  readonly property int rebuildGraceMs: 8000
  property int startupGraceMs: 10000
  property real rebuildGraceUntil: 0
  property string layoutSignature: ""

  function noteLayoutSignature() {
    var signature = ""
    try {
      signature = JSON.stringify(shell && shell.shellConfig && shell.shellConfig.bar
        ? shell.shellConfig.bar.layout : null)
    } catch (error) { signature = "" }
    if (layoutSignature === "") rebuildGraceUntil = Date.now() + startupGraceMs
    else if (signature !== layoutSignature) rebuildGraceUntil = Date.now() + rebuildGraceMs
    layoutSignature = String(signature || "")
  }
  readonly property string interactionMode: {
    var configured = String(settings.interactionMode || "")
    var allowed = ["Hover + click", "Hover only", "Click only", "Disabled"]
    if (allowed.indexOf(configured) !== -1) return configured
    // Compatibility with the 0.2 boolean setting.
    return Model.boolValue(settings.revealOnHover, true) ? "Hover + click" : "Click only"
  }
  readonly property bool hoverInteractionEnabled: interactionMode === "Hover + click" || interactionMode === "Hover only"
  readonly property bool clickInteractionEnabled: interactionMode === "Hover + click" || interactionMode === "Click only"
  readonly property bool animationsEnabled: Model.boolValue(settings.animations, true)
  readonly property bool controllerHoverActive: hoverInteractionEnabled
    && (hoverSources.length > 0 || controllerHoverGrace)
  readonly property bool peeking: manualReveal || controllerHoverActive
    || (hoverInteractionEnabled && hoveredWidgetIds.length > 0)

  function registerPanelHost(host) {
    if (!host || panelHosts.indexOf(host) !== -1) return
    var next = panelHosts.slice()
    next.push(host)
    panelHosts = next
  }

  function unregisterPanelHost(host) {
    var next = []
    for (var i = 0; i < panelHosts.length; i++)
      if (panelHosts[i] !== host) next.push(panelHosts[i])
    panelHosts = next
  }

  function panelHost() {
    return panelHosts.length > 0 ? panelHosts[0] : null
  }

  function pickerOpen() {
    for (var i = 0; i < panelHosts.length; i++)
      if (panelHosts[i] && panelHosts[i].opened === true) return true
    return false
  }

  function hostAction(action, argument) {
    var host = panelHost()
    if (!host || typeof host[action] !== "function") return false
    return argument === undefined ? host[action]() : host[action](argument)
  }

  function captureDragOrigin() {
    var config = shell && shell.shellConfig ? shell.shellConfig : null
    var layout = config ? Model.layoutSections(config) : null
    return layout ? Model.captureLayoutOrigin(layout) : null
  }

  // Queue behind the bar's native release handler. That handler first clears
  // the transient drag state and then persists its adjacent-slot move; doing
  // our semantic manage/unmanage write on the next event turn prevents a bar
  // rebuild from destroying the source slot while its MouseArea is on-stack.
  function queueWidgetDrop(widgetId, action, capturedOrigin) {
    var id = String(widgetId || "")
    var wanted = String(action || "")
    if (!id || (wanted !== "manage" && wanted !== "unmanage")) return false
    var shellRef = shell
    var origin = null
    try {
      origin = capturedOrigin ? JSON.parse(JSON.stringify(capturedOrigin)) : null
    } catch (error) {}
    Qt.callLater(function() {
      if (!shellRef || typeof shellRef.mutateShellConfig !== "function") {
        root.lastDropAction = wanted
        root.lastDropWidgetId = id
        root.lastDropError = "Could not reach Omarchy's bar settings"
        root.revision++
        return
      }
      var result = null
      shellRef.mutateShellConfig(function(config) {
        result = wanted === "manage"
          ? Model.manageDroppedWidget(config, id, origin, Model.controllerId)
          : Model.unmanageDroppedWidget(config, id, Model.controllerId)
      })
      root.lastDropAction = wanted
      root.lastDropWidgetId = id
      root.lastDropError = result && result.error ? String(result.error) : ""
      root.loadSettings()
      root.tick()
    })
    return true
  }

  IpcHandler {
    target: Model.controllerId
    function toggle(): void { root.toggleManualReveal() }
    function show(): void { root.setManualReveal(true) }
    function hide(): void { root.setManualReveal(false) }
    function picker(): void { root.hostAction("open") }
    function arrange(): string {
      return root.hostAction("arrangeCurrentSelection") ? "ok" : "arrange failed"
    }
    function rebase(): string {
      return root.hostAction("rebaseLayout") ? "ok" : "rebase failed"
    }
    function restore(): string {
      return root.hostAction("restoreSelection") ? "ok" : "restore failed"
    }
    function choose(widgetIds: string): string {
      return root.hostAction("chooseSelection", widgetIds) ? "ok" : "arrange failed"
    }
    function status(): string {
      return JSON.stringify({
        hidden: root.hiddenCount,
        revealed: root.revealedCount,
        revealedBeside: root.groupedRevealedCount,
        expanded: root.peeking,
        pickerOpen: root.pickerOpen(),
        lastDropAction: root.lastDropAction,
        lastDropWidgetId: root.lastDropWidgetId,
        lastDropError: root.lastDropError
      })
    }
    function debug(): string { return JSON.stringify(root.debugState()) }
    function diagnostics(): string { return JSON.stringify(root.changeEvents) }
  }

  Component {
    id: slotAnimationComponent

    SequentialAnimation {
      id: slotAnimation

      property var slotTarget: null
      property bool revealing: false
      property real startOpacity: 1
      property real startScale: 1
      property int delayMs: 0

      PauseAnimation { duration: slotAnimation.delayMs }

      ParallelAnimation {
        NumberAnimation {
          target: slotAnimation.slotTarget
          property: "opacity"
          from: slotAnimation.startOpacity
          to: slotAnimation.revealing ? 1 : 0
          duration: slotAnimation.revealing ? 220 : 160
          easing.type: slotAnimation.revealing ? Easing.OutCubic : Easing.InCubic
        }
        NumberAnimation {
          target: slotAnimation.slotTarget
          property: "scale"
          from: slotAnimation.startScale
          to: slotAnimation.revealing ? 1 : 0.82
          duration: slotAnimation.revealing ? 240 : 160
          easing.type: slotAnimation.revealing ? Easing.OutBack : Easing.InCubic
          easing.overshoot: 1.08
        }
      }

      onFinished: root.finishSlotAnimation(slotAnimation)
    }
  }

  Component {
    id: positionerTransitionComponent

    Transition {
      NumberAnimation {
        properties: "x,y"
        duration: root.animationsEnabled ? 220 : 0
        easing.type: Easing.OutCubic
      }
    }
  }

  Component {
    id: pulseAnimationComponent

    SequentialAnimation {
      id: pulseAnimation
      property var slotTarget: null

      NumberAnimation {
        target: pulseAnimation.slotTarget
        property: "scale"
        from: 1
        to: 1.1
        duration: 90
        easing.type: Easing.OutCubic
      }
      NumberAnimation {
        target: pulseAnimation.slotTarget
        property: "scale"
        from: 1.1
        to: 1
        duration: 180
        easing.type: Easing.OutBack
        easing.overshoot: 1.05
      }
      onFinished: {
        if (slotTarget) slotTarget.scale = 1
        destroy()
      }
    }
  }

  function loadSettings() {
    var config = shell && shell.shellConfig ? shell.shellConfig : null
    var layout = config && config.bar && config.bar.layout ? config.bar.layout : null
    var sections = ["left", "center", "right"]
    for (var s = 0; layout && s < sections.length; s++) {
      var entries = layout[sections[s]]
      if (!Array.isArray(entries)) continue
      for (var i = 0; i < entries.length; i++) {
        var entry = entries[i]
        if (!entry || String(entry.id || "") !== Model.controllerId) continue
        var next = {}
        for (var key in entry) if (key !== "id") next[key] = entry[key]
        settings = next
        return
      }
    }
    settings = ({})
  }

  function slots() {
    var bar = shell ? shell.bar : null
    return bar && Array.isArray(bar.moduleSlots) ? bar.moduleSlots : []
  }

  function slotsFor(pluginId) {
    var result = []
    var all = slots()
    for (var i = 0; i < all.length; i++) {
      var slot = all[i]
      if (slot && String(slot.moduleName || "") === pluginId) result.push(slot)
    }
    return result
  }

  function transitionEntryFor(positioner) {
    for (var i = 0; i < positionerTransitions.length; i++)
      if (positionerTransitions[i].positioner === positioner) return positionerTransitions[i]
    return null
  }

  function ensurePositionerTransition(positioner) {
    if (!animationsEnabled || !positioner || transitionEntryFor(positioner)) return
    if (!("move" in positioner)) return
    var previousMove = positioner.move
    var transition = positionerTransitionComponent.createObject(positioner)
    if (!transition) return
    positioner.move = transition
    var next = positionerTransitions.slice()
    next.push({ positioner: positioner, transition: transition, previousMove: previousMove })
    positionerTransitions = next
  }

  function animationEntryFor(slot) {
    for (var i = 0; i < slotAnimations.length; i++)
      if (slotAnimations[i].slot === slot) return slotAnimations[i]
    return null
  }

  function removeAnimationEntry(animation) {
    var next = []
    for (var i = 0; i < slotAnimations.length; i++)
      if (slotAnimations[i].animation !== animation) next.push(slotAnimations[i])
    slotAnimations = next
  }

  function cancelSlotAnimation(slot) {
    var entry = animationEntryFor(slot)
    if (!entry) return
    entry.animation.stop()
    removeAnimationEntry(entry.animation)
    entry.animation.destroy()
  }

  function finishSlotAnimation(animation) {
    var slot = animation ? animation.slotTarget : null
    if (slot) {
      if (!animation.revealing) slot.visible = false
      slot.opacity = 1
      slot.scale = 1
    }
    removeAnimationEntry(animation)
    if (animation) animation.destroy()
  }

  function pulseSlot(slot) {
    if (!animationsEnabled || !slot || !slot.visible || animationEntryFor(slot)) return
    var pulse = pulseAnimationComponent.createObject(root, { slotTarget: slot })
    if (pulse) pulse.start()
  }

  function setSlotShown(slot, shown, delayMs, pulse) {
    if (!slot) return
    var running = animationEntryFor(slot)
    if (running && running.revealing === shown) return

    if (!animationsEnabled) {
      cancelSlotAnimation(slot)
      slot.opacity = 1
      slot.scale = 1
      slot.visible = shown
      return
    }

    if (running) cancelSlotAnimation(slot)
    if (shown && slot.visible && slot.opacity >= 0.999) {
      if (pulse) pulseSlot(slot)
      return
    }
    if (!shown && !slot.visible) return

    // Omarchy anchors its right section's entire Row to the bar's right edge
    // (or the bottom edge on a vertical bar). Its parent origin and a child's
    // local position change by equal, opposite amounts when a preceding slot
    // appears, so later siblings are naturally stationary. A Row.move
    // transition delays only the local half of that cancellation and makes
    // every widget to Omatender's right visibly wobble. Keep fade/scale for
    // managed slots, but let the anchored right positioner reflow atomically.
    if (String(slot.region || "") !== "right")
      ensurePositionerTransition(slot.parent)
    var startOpacity = Number(slot.opacity)
    var startScale = Number(slot.scale)
    if (shown && !slot.visible) {
      slot.opacity = 0
      slot.scale = 0.82
      slot.visible = true
      startOpacity = 0
      startScale = 0.82
    }

    var animation = slotAnimationComponent.createObject(root, {
      slotTarget: slot,
      revealing: shown,
      startOpacity: startOpacity,
      startScale: startScale,
      delayMs: Math.max(0, Number(delayMs || 0))
    })
    if (!animation) {
      slot.opacity = 1
      slot.scale = 1
      slot.visible = shown
      return
    }
    var next = slotAnimations.slice()
    next.push({ slot: slot, animation: animation, revealing: shown })
    slotAnimations = next
    animation.start()
  }

  function showId(pluginId, shown, delayMs, pulse) {
    var matches = slotsFor(pluginId)
    for (var i = 0; i < matches.length; i++)
      setSlotShown(matches[i], shown, delayMs, pulse === true)
  }

  function ownsActivePopout(targets) {
    var bar = shell ? shell.bar : null
    var owner = null
    try { owner = bar ? bar.activePopout : null } catch (error) {}
    if (!owner) return false
    for (var i = 0; i < targets.length; i++)
      if (targets[i] && targets[i].activeItem === owner) return true
    return false
  }

  function syncNestedReveal(pluginId, targets, shown) {
    // The system tray is itself a drawer. Revealing only its outer bar slot
    // leaves Omarchy's inner chevron collapsed, so the icon which triggered a
    // status reveal is still invisible. Treat Omatender as the outer drawer:
    // whenever it shows the tray, open the tray's own drawer as well.
    if (pluginId !== "omarchy.tray") return
    for (var i = 0; i < targets.length; i++) {
      var item = targets[i] ? targets[i].activeItem : null
      if (!item) continue
      try { item.expanded = shown === true } catch (error) {}
    }
  }

  function nestedExpandedFor(slot) {
    try { return slot && slot.activeItem ? slot.activeItem.expanded === true : false }
    catch (error) { return false }
  }

  function debugState() {
    var slotRows = []
    var observations = {}
    var all = slots()
    for (var i = 0; i < all.length; i++) {
      var slot = all[i]
      if (!slot || selectedIds.indexOf(String(slot.moduleName || "")) === -1) continue
      var entry = animationEntryFor(slot)
      var id = String(slot.moduleName || "")
      if (!observations[id] && slot.activeItem) {
        var state = states[id] || {}
        observations[id] = {
          changeSerial: Number(state.changeSerial || 0),
          revealUntil: Number(state.revealUntil || 0),
          baseline: String(state.snapshot || ""),
          current: Model.statusSnapshot(slot.activeItem, id, watchRules)
        }
      }
      slotRows.push({
        id: id,
        visible: slot.visible === true,
        opacity: Number(slot.opacity),
        scale: Number(slot.scale),
        nestedExpanded: id === "omarchy.tray" ? nestedExpandedFor(slot) : undefined,
        animation: entry ? {
          revealing: entry.revealing === true,
          running: entry.animation.running === true
        } : null
      })
    }
    return {
      peeking: peeking,
      hiddenCount: hiddenCount,
      revealedCount: revealedCount,
      groupedRevealedCount: groupedRevealedCount,
      animationsEnabled: animationsEnabled,
      graceRemainingMs: Math.max(0, rebuildGraceUntil - Date.now()),
      selectedIds: selectedIds,
      placements: Model.selectionPlacements(shell ? shell.shellConfig : null, selectedIds, Model.controllerId),
      policies: widgetPolicies,
      recentChanges: changeEvents,
      observations: observations,
      slots: slotRows
    }
  }

  function restoreManagedSlots() {
    // Teardown must not use setSlotShown(): with animations enabled that would
    // create a new animation owned by the object currently being destroyed,
    // leaving the slot stuck at its reveal starting values.
    var managed = {}
    for (var i = 0; i < managedIds.length; i++) managed[managedIds[i]] = true
    var all = slots()
    for (var slotIndex = 0; slotIndex < all.length; slotIndex++) {
      var slot = all[slotIndex]
      if (!slot || !managed[String(slot.moduleName || "")]) continue
      slot.visible = true
      slot.opacity = 1
      slot.scale = 1
    }
  }

  function policyFor(widgetId) {
    return Model.widgetPolicy(widgetPolicies, widgetId)
  }

  function revealMsFor(widgetId) {
    var configured = policyFor(widgetId).revealSeconds
    return (configured > 0 ? configured * 1000 : revealDurationMs)
  }

  function recordChange(widgetId, before, after, now) {
    var next = changeEvents.slice()
    next.unshift({
      id: widgetId,
      timestamp: now,
      reason: Model.describeStatusChange(before, after)
    })
    if (next.length > 20) next = next.slice(0, 20)
    changeEvents = next
  }

  function restartManualRevealTimer(now) {
    var latest = 0
    for (var id in manualRevealDeadlines)
      latest = Math.max(latest, Number(manualRevealDeadlines[id] || 0))
    if (latest <= now) {
      manualReveal = false
      manualRevealTimer.stop()
      return
    }
    manualRevealTimer.interval = Math.max(1, latest - now)
    manualRevealTimer.restart()
  }

  function revealTemporarily(force) {
    if (!force && !clickInteractionEnabled) return
    var now = Date.now()
    var deadlines = {}
    for (var i = 0; i < selectedIds.length; i++)
      deadlines[selectedIds[i]] = now + revealMsFor(selectedIds[i])
    manualRevealDeadlines = deadlines
    manualReveal = true
    restartManualRevealTimer(now)
    tick()
  }

  function concealTemporaryReveal() {
    manualRevealTimer.stop()
    manualReveal = false
    manualRevealDeadlines = ({})
    tick()
  }

  function setManualReveal(shown) {
    if (shown === true) revealTemporarily(true)
    else concealTemporaryReveal()
  }

  function toggleManualReveal() {
    if (manualReveal) concealTemporaryReveal()
    else revealTemporarily(true)
  }

  function setHoverReveal(source, shown) {
    if (!source) return
    if (shown === true && !hoverInteractionEnabled) return
    var next = hoverSources.slice()
    var index = next.indexOf(source)
    var released = false
    if (shown === true && index === -1) {
      next.push(source)
      controllerHoverGrace = false
      hoverGraceTimer.stop()
    } else if (shown !== true && index !== -1) {
      next.splice(index, 1)
      released = true
    }
    hoverSources = next
    // The grace window exists so the group stays open while the pointer
    // crosses from the mark onto a revealed widget. It only makes sense after
    // a hover that was actually held: the mark also clears its hover when a
    // drag begins, and starting the grace then flashed the whole group open
    // for a quarter second at the start of every drag.
    if (released && next.length === 0) {
      controllerHoverGrace = true
      hoverGraceTimer.restart()
    }
    tick()
  }

  function syncHoveredSlots() {
    if (!hoverInteractionEnabled) {
      hoveredWidgetIds = []
      controllerHoverGrace = false
      return
    }
    var hovered = []
    var seen = {}
    var all = slots()
    for (var i = 0; i < all.length; i++) {
      var slot = all[i]
      var id = slot ? String(slot.moduleName || "") : ""
      if (!id || selectedIds.indexOf(id) === -1 || slot.hovered !== true || seen[id]) continue
      seen[id] = true
      hovered.push(id)
    }
    if (hovered.length > 0) {
      hoveredWidgetIds = hovered
      controllerHoverGrace = false
      hoverGraceTimer.stop()
    } else if (hoveredWidgetIds.length > 0 && !hoverGraceTimer.running) {
      // Retain the last hovered id briefly so crossing the tiny boundary
      // between adjacent slots cannot collapse the group under the pointer.
      hoverGraceTimer.restart()
    }
  }

  // Keep the live bar and the remembered layout in step with the config,
  // whoever changed it — `omarchy bar move`, a hand-edited shell.json, a plugin
  // being installed or removed. This runs on every shellConfigChanged, so the
  // picker's Re-learn button is an escape hatch rather than routine upkeep.
  //
  // One comparison covers both halves because the remembered layout is stored
  // on Omatender's own bar entry: `omatenderLayoutOrigin` sits inside
  // bar.layout, so stringifying the layout compares the packed arrangement and
  // the remembered positions together. Rearranging a widget Omatender does not
  // manage leaves the packed result identical but still shows up here, through
  // the origin riding along in the same object.
  //
  // The work is done on a throwaway copy first and written only if something
  // actually differs, which keeps this idempotent — otherwise every write would
  // re-enter through onShellConfigChanged and never settle.
  function maybeReconcileLayout() {
    if (reconcilingLayout || !shell || !shell.shellConfig
        || typeof shell.mutateShellConfig !== "function" || selectedIds.length === 0) return
    var before
    var copy
    try {
      before = JSON.stringify(shell.shellConfig.bar && shell.shellConfig.bar.layout)
      copy = JSON.parse(JSON.stringify(shell.shellConfig))
    } catch (error) { return }
    var result = Model.applySelectionLayout(copy, selectedIds, Model.controllerId)
    if (result.error) return
    var after = JSON.stringify(copy.bar && copy.bar.layout)
    if (before === after) return
    reconcilingLayout = true
    shell.mutateShellConfig(function(config) {
      Model.applySelectionLayout(config, selectedIds, Model.controllerId)
    })
    reconcileGuardTimer.restart()
  }

  function tick() {
    var now = Date.now()
    var ids = selectedIds
    syncHoveredSlots()
    var selected = {}
    for (var i = 0; i < ids.length; i++) selected[ids[i]] = true

    // A widget removed from Omatender's selection must immediately return to
    // normal bar ownership.
    for (var oldIndex = 0; oldIndex < managedIds.length; oldIndex++) {
      var oldId = managedIds[oldIndex]
      if (!selected[oldId]) showId(oldId, true, 0, false)
    }

    var nextStates = {}
    var hidden = 0
    var revealed = 0
    var groupedRevealed = 0
    var placements = Model.selectionPlacements(shell ? shell.shellConfig : null, ids, Model.controllerId)
    var hoveredSet = {}
    var localHover = controllerHoverActive
    for (var hoveredIndex = 0; hoveredIndex < hoveredWidgetIds.length; hoveredIndex++) {
      var hoveredId = hoveredWidgetIds[hoveredIndex]
      hoveredSet[hoveredId] = true
      if (placements[hoveredId] && placements[hoveredId].local) localHover = true
    }
    var anyManual = false
    for (var j = 0; j < ids.length; j++) {
      var id = ids[j]
      var policy = policyFor(id)
      var targets = slotsFor(id)
      var previous = states[id] || null
      var state = previous || {
        snapshot: "",
        candidate: "",
        candidateSince: 0,
        revealUntil: 0,
        changeSerial: 0
      }

      if (targets.length === 0 || !targets[0].activeItem) {
        // Do not leave half-loaded or temporarily removed widgets controlled.
        showId(id, true, 0, false)
        nextStates[id] = state
        continue
      }

      // Right after a layout commit the observation is not advanced at all:
      // the slots were just rebuilt, and a rebuilt widget reports its loading
      // values before its real ones. The baseline from before the rebuild is
      // held instead, so once the widget has loaded it usually matches and
      // nothing happens. See rebuildGraceMs.
      var snapshot = Model.statusSnapshot(targets[0].activeItem, id, watchRules)
      var previousSnapshot = String(state.snapshot || "")
      var previousSerial = Number(state.changeSerial || 0)
      if (rebuildGraceUntil <= now)
        state = Model.advanceObservation(
          state, snapshot, now, settleDurationMs, revealMsFor(id)
        )

      var statusTriggered = Number(state.changeSerial || 0) > previousSerial
      if (statusTriggered && policy.mode === "automatic")
        recordChange(id, previousSnapshot, state.snapshot, now)
      if (policy.mode !== "automatic") state.revealUntil = 0
      var local = placements[id] && placements[id].local
      var hoverShown = hoverInteractionEnabled
        && ((local && localHover) || hoveredSet[id] === true)
      var manualShown = manualReveal && Number(manualRevealDeadlines[id] || 0) > now
      if (manualShown) anyManual = true
      var statusShown = policy.mode === "automatic" && state.revealUntil > now
      // PopupCard registers its widget owner on the bar while open. Never
      // collapse that owner's anchor out from underneath the popup merely
      // because the pointer moved off the bar and into the popup window.
      var popupShown = ownsActivePopout(targets)
      var shown = manualShown || hoverShown || statusShown || popupShown
      syncNestedReveal(id, targets, shown)
      var stagger = (manualShown || hoverShown)
        ? j * 28
        : (!shown ? (ids.length - j - 1) * 18 : 0)
      showId(id, shown, stagger, statusTriggered && policy.mode === "automatic")
      if (shown) {
        revealed++
        if (local) groupedRevealed++
      } else hidden++
      nextStates[id] = state
    }

    if (manualReveal && !anyManual) {
      manualReveal = false
      manualRevealDeadlines = ({})
      manualRevealTimer.stop()
    }

    states = nextStates
    managedIds = ids.slice()
    hiddenCount = hidden
    revealedCount = revealed
    groupedRevealedCount = groupedRevealed
    revision++
  }

  Component.onCompleted: {
    noteLayoutSignature()
    loadSettings()
    Qt.callLater(tick)
    // Reconciliation otherwise only runs on a config *change*, so a bar
    // rearranged while the shell was down would stay stale until the next
    // edit. Settle once on startup too; it is idempotent and writes nothing
    // when the remembered layout already matches.
    layoutReconcileTimer.restart()
  }

  Component.onDestruction: {
    for (var i = slotAnimations.length - 1; i >= 0; i--) {
      var entry = slotAnimations[i]
      if (entry && entry.animation) entry.animation.stop()
      if (entry && entry.slot) {
        entry.slot.visible = true
        entry.slot.opacity = 1
        entry.slot.scale = 1
      }
    }
    for (var transitionIndex = positionerTransitions.length - 1; transitionIndex >= 0; transitionIndex--) {
      var transitionEntry = positionerTransitions[transitionIndex]
      if (!transitionEntry) continue
      // A bar rebuild may dispose the positioner-owned Transition before the
      // service itself is torn down. Cleanup is therefore deliberately
      // best-effort: restore the move binding when both objects are still
      // alive, but do not dereference an already-invalid QML wrapper.
      try {
        if (transitionEntry.positioner && transitionEntry.positioner.move === transitionEntry.transition)
          transitionEntry.positioner.move = transitionEntry.previousMove || null
        if (transitionEntry.transition && typeof transitionEntry.transition.destroy === "function")
          transitionEntry.transition.destroy()
      } catch (error) {}
    }
    restoreManagedSlots()
  }

  onShellChanged: {
    loadSettings()
    Qt.callLater(tick)
  }
  onSettingsChanged: Qt.callLater(tick)

  Connections {
    target: root.shell
    function onShellConfigChanged() {
      root.noteLayoutSignature()
      root.loadSettings()
      Qt.callLater(root.tick)
      layoutReconcileTimer.restart()
    }
    function onBarChanged() { Qt.callLater(root.tick) }
  }

  Timer {
    id: manualRevealTimer
    interval: root.revealDurationMs
    onTriggered: {
      root.restartManualRevealTimer(Date.now())
      root.tick()
    }
  }

  Timer {
    id: hoverGraceTimer
    interval: 260
    onTriggered: {
      root.controllerHoverGrace = false
      root.hoveredWidgetIds = []
      root.tick()
    }
  }

  Timer {
    id: layoutReconcileTimer
    interval: 500
    onTriggered: root.maybeReconcileLayout()
  }

  Timer {
    id: reconcileGuardTimer
    interval: 500
    onTriggered: root.reconcilingLayout = false
  }

  Timer {
    // Status changes must already remain stable for 400 ms. Polling faster
    // than this provided little visible benefit while scanning complex widget
    // trees unnecessarily often on an otherwise idle desktop.
    interval: 500
    repeat: true
    running: true
    onTriggered: root.tick()
  }
}
