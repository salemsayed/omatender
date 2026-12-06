import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Omatender.js" as Model

// The Omatender picker. Every bar widget is a tile in one grid; a filled tile
// under an accent underline is tucked away, a hairline outline is still on the
// bar. Clicking a tile moves it between the two. Membership therefore reads as
// a single block at a glance, which a column of identical toggle switches never
// did, and a corner dot turns the same grid into a live status readout.
//
// Under the grid sits an inspector of fixed height. It follows the cursor so a
// policy is always one hover away, and it holds still while the pointer is
// inside it — otherwise reaching for a control would swap the widget out from
// under the hand that was reaching. Fixed height matters as much: a strip that
// grew and shrank would shove the grid around as the pointer crossed it.
//
// Edits are drafted locally and committed with Apply, because committing a
// layout change rebuilds the bar slots (and this popup's anchor with them).
// Mouse and keyboard share one cursor: hover moves it, j/k and the arrows walk
// the grid (up and down cross a whole row), Space tucks or releases, r flips
// the live reveal, m cycles the policy, +/-/0 set its duration, Enter applies,
// Esc steps back out.
Panel {
  id: root

  moduleName: "io.github.salemsayed.omatender"
  ipcTarget: moduleName
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root
  readonly property var service: hostWidget && hostWidget.service ? hostWidget.service : null
  readonly property var controlShell: service && service.shell ? service.shell : (bar ? bar.shell : null)

  // ---- draft state -------------------------------------------------------
  property var availableWidgets: []
  property var selectedIds: []
  property var widgetPolicies: ({})
  property int revealSeconds: 8
  property string interactionMode: "Hover + click"
  property string selectedPolicyId: ""
  property string baselineDraft: ""
  property var diagnosticRows: []
  property bool disableArmed: false
  property string saveError: ""

  // ---- shared cursor (mouse hover and keyboard drive the same highlight) --
  property bool cursorActive: false
  property int cursorIndex: -1

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color surface: Commons.Color.popups.background
  // Qt.darker() raises contrast on a light ground, so deriving the quiet text
  // colors that way made captions *darker* than the labels above them on every
  // light theme. Fading toward the panel's own background instead reads as
  // quieter in both directions.
  function towardSurface(amount) {
    return Qt.rgba(
      foreground.r + (surface.r - foreground.r) * amount,
      foreground.g + (surface.g - foreground.g) * amount,
      foreground.b + (surface.b - foreground.b) * amount,
      1)
  }
  readonly property color dim: towardSurface(0.34)
  readonly property color faint: towardSurface(0.55)
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // The projected bar — what the bar will look like once this draft is applied.
  // It has to be a binding rather than a rebuilt snapshot: every toggle must
  // move the tile on the map immediately, long before anything is committed.
  readonly property var shellConfig: controlShell ? controlShell.shellConfig : ({})
  readonly property var barMap: Model.barMapModel(shellConfig, manifests(), selectedIds, moduleName)

  // Tile order is decided once, when the picker opens, and then held still for
  // as long as it stays open.
  //
  // Sorting tucked tiles to the front is worth doing — the set you curated
  // reads as one block. Doing it live is not: tucking a widget would send its
  // tile to the front, slide every other tile along by one, and drop a
  // different widget under a pointer that has not moved. The next click then
  // lands on something you never meant to touch. It also invalidates the
  // keyboard cursor, which addresses tiles by index.
  //
  // So the grouping is applied on open and on every commit, and a toggle in
  // between only changes a tile's fill. Nothing moves under the hand.
  property var gridOrder: []

  function captureGridOrder() {
    var tucked = []
    var loose = []
    var items = barMap && barMap.items ? barMap.items : []
    for (var i = 0; i < items.length; i++) {
      if (items[i].managed) tucked.push(items[i].id)
      else loose.push(items[i].id)
    }
    gridOrder = tucked.concat(loose)
  }

  readonly property var gridItems: {
    var byId = ({})
    var items = barMap && barMap.items ? barMap.items : []
    for (var i = 0; i < items.length; i++) {
      var item = items[i]
      var option = optionFor(item.id)
      byId[item.id] = {
        id: item.id,
        label: item.label,
        icon: item.icon,
        monogram: item.monogram,
        managed: item.managed,
        remote: item.remote,
        missing: item.missing,
        section: item.section,
        sectionLabel: option ? option.sectionLabel : "",
        duplicate: option ? option.duplicate === true : false,
        duplicateCount: option ? option.duplicateCount : 0
      }
    }

    var out = []
    var placed = ({})
    for (var o = 0; o < gridOrder.length; o++) {
      var id = gridOrder[o]
      if (byId[id] && !placed[id]) {
        placed[id] = true
        out.push(byId[id])
      }
    }
    // A widget that joined the bar while the picker was open has no place in
    // the frozen order, so it lands at the end rather than displacing anything.
    for (var n = 0; n < items.length; n++)
      if (!placed[items[n].id] && byId[items[n].id]) {
        placed[items[n].id] = true
        out.push(byId[items[n].id])
      }
    return out
  }
  readonly property int looseCount: barMap && barMap.looseCount ? barMap.looseCount : 0
  // Two facts, and short enough that PanelHero never elides them. Which
  // second fact earns the slot depends on whether anything is out right now.
  readonly property string heroSummary: {
    if (selectedIds.length === 0) return "nothing tucked away yet"
    if (liveRevealed > 0) return selectedIds.length + " tucked · " + liveRevealed + " showing"
    return selectedIds.length + " tucked · " + looseCount + " on the bar"
  }

  // Which ids are actually out on the bar right now, so a tile can carry a
  // live dot. Rebuilt whenever the service bumps its revision.
  readonly property var liveIds: {
    var map = ({})
    void liveRevision
    var items = barMap && barMap.items ? barMap.items : []
    for (var i = 0; i < items.length; i++)
      if (items[i].managed && visibleNow(items[i].id)) map[items[i].id] = true
    return map
  }

  // ---- inspector ---------------------------------------------------------
  //
  // The strip under the grid follows the cursor so a policy is one hover away,
  // but holds still while the pointer is inside it — otherwise moving toward a
  // control would swap the subject out from under the hand reaching for it.
  property bool inspectorHeld: false
  readonly property string inspectId: selectedPolicyId
  // The grid derives its own column count from the panel's width, and keyboard
  // navigation has to agree with it or up/down lands on the wrong tile.
  readonly property int gridColumns: widgetGrid ? widgetGrid.columns : 4

  onCursorIdChanged: if (!inspectorHeld && cursorId !== "") selectedPolicyId = cursorId

  readonly property var inspectItem: {
    var id = inspectId
    if (id === "") return null
    for (var i = 0; i < gridItems.length; i++) if (gridItems[i].id === id) return gridItems[i]
    return null
  }
  readonly property bool inspectTucked: inspectItem ? inspectItem.managed === true : false
  readonly property bool inspectLive: inspectItem ? liveIds[inspectItem.id] === true : false
  readonly property var inspectPolicy: selectedPolicy
  readonly property string inspectLabel: inspectItem
    ? inspectItem.label : (selectedIds.length === 0 ? "Nothing tucked away yet" : "Pick a widget")
  readonly property string inspectDurationLabel: inspectPolicy.revealSeconds > 0
    ? inspectPolicy.revealSeconds + "s" : revealSeconds + "s"
  readonly property string inspectState: {
    if (!inspectItem) return ""
    if (inspectItem.duplicate) return inspectItem.duplicateCount + " instances"
    if (inspectItem.missing) return "not on the bar"
    if (inspectLive) return "showing now"
    if (!inspectItem.managed) return inspectItem.sectionLabel
      ? inspectItem.sectionLabel.toLowerCase() + " section" : "on the bar"
    return inspectItem.remote ? "reveals in place" : "grouped beside Omatender"
  }
  readonly property string inspectHint: {
    if (!inspectItem)
      return selectedIds.length === 0
        ? "Click a widget to tuck it away behind Omatender."
        : "Hover a widget to see how it behaves; click one to tuck it away or let it go."
    if (inspectItem.duplicate && !inspectItem.managed)
      return "The bar has " + inspectItem.duplicateCount + " of these and the layout cannot tell them apart, so Omatender leaves them alone."
    if (!inspectItem.managed) return "Click to tuck it away behind Omatender."
    var change = latestChange(inspectId)
    if (change && Number(change.timestamp || 0) > Date.now() - 120000)
      return "Last came out " + Model.relativeTime(change.timestamp, Date.now())
        + " — " + String(change.reason || "status changed") + "."
    if (inspectPolicy.mode === "manual")
      return "Never comes out on its own. Hover or click the mark to bring it out."
    return "Comes out by itself when its status changes, and on hover or click."
  }

  readonly property var selectedPolicy: Model.widgetPolicy(widgetPolicies, selectedPolicyId)
  readonly property string draft: JSON.stringify({
    ids: selectedIds,
    policies: Model.serializeWidgetPolicies(widgetPolicies),
    seconds: revealSeconds,
    mode: interactionMode
  })
  readonly property bool dirty: draft !== baselineDraft

  readonly property int liveRevealed: service ? service.revealedCount : 0
  readonly property int liveManaged: service ? service.selectedIds.length : 0
  readonly property bool liveRevealing: service ? service.manualReveal === true : false
  readonly property int liveRevision: service ? service.revision : 0

  readonly property var interactionOptions: [
    { value: "Hover + click", label: "Hover + click", tooltip: "Hover peeks at this group; click reveals everything" },
    { value: "Hover only", label: "Hover", tooltip: "Only hovering the Omatender mark reveals" },
    { value: "Click only", label: "Click", tooltip: "Only clicking the Omatender mark reveals" },
    { value: "Disabled", label: "Off", tooltip: "Only status changes reveal" }
  ]
  readonly property var policyOptions: [
    // Named for what you get, not for the mechanism. "Automatic / Manual"
    // described how the code decides; these describe what the widget does.
    { value: "automatic", label: "Auto-reveal",
      tooltip: "Comes out by itself when its status changes, and on hover or click" },
    { value: "manual", label: "Only when asked",
      tooltip: "Never comes out on its own — hover or click the mark to bring it out" }
  ]

  // ---- model helpers -----------------------------------------------------
  function manifests() {
    return controlShell && controlShell.pluginRegistry
      ? controlShell.pluginRegistry.installedPlugins : ({})
  }

  function rebuildOptions() {
    var config = controlShell ? controlShell.shellConfig : ({})
    availableWidgets = Model.barWidgetOptions(config, manifests(), selectedIds)
  }

  // The draft is read from the shell config itself, not from the `settings`
  // object the bar injected into this widget. A drop commits in two writes —
  // the bar's own reorder, then Omatender's selection change — and the
  // widget rebuilt by the first can miss the in-place patch from the second,
  // leaving its `settings` one step behind. The config is never behind; the
  // service reads its selection from the same place.
  function currentSettings() {
    var config = controlShell ? controlShell.shellConfig : null
    var entry = config ? Model.controllerEntryFor(config, moduleName) : null
    return entry || settings || ({})
  }

  function loadSettingsDraft() {
    var current = currentSettings()
    revealSeconds = Model.boundedInteger(current.revealSeconds, 8, 1, 300)
    var mode = String(current.interactionMode || "")
    interactionMode = Model.interactionModes.indexOf(mode) !== -1 ? mode : "Hover + click"
    widgetPolicies = Model.parseWidgetPolicies(current.widgetPolicies)
  }

  function beginEditing() {
    selectedIds = Model.parseWidgetIds(currentSettings().hiddenWidgets)
    loadSettingsDraft()
    // Point the inspector at something on open. An empty strip is a hole in
    // the panel, and the first tucked widget is the likeliest thing you came
    // here to adjust.
    selectedPolicyId = selectedIds.length > 0 ? selectedIds[0] : ""
    disableArmed = false
    saveError = ""
    cursorActive = false
    cursorIndex = -1
    rebuildOptions()
    captureGridOrder()
    refreshDiagnostics()
    baselineDraft = draft
  }

  function policyModeLabel(mode) {
    return mode === "manual" ? "Only when asked" : "Auto-reveal"
  }

  function isSelected(widgetId) {
    return selectedIds.indexOf(String(widgetId || "")) !== -1
  }

  function optionFor(widgetId) {
    var id = String(widgetId || "")
    for (var i = 0; i < availableWidgets.length; i++)
      if (String(availableWidgets[i].value || "") === id) return availableWidgets[i]
    return null
  }

  function toggleWidget(widgetId) {
    var option = optionFor(widgetId)
    // Existing advanced/manual duplicate selections can always be removed,
    // but the picker never creates a layout state it cannot restore safely.
    if (option && option.duplicate && !isSelected(widgetId)) return
    selectedIds = Model.toggleWidgetId(selectedIds, widgetId)
    // The inspector keeps showing whatever you just clicked, tucked or not —
    // it is a description of the widget, not a drawer that opens and shuts.
    selectedPolicyId = String(widgetId || "")
  }

  function clearSelection() {
    selectedIds = []
    selectedPolicyId = ""
  }

  // Point the inspector at a widget without changing whether it is tucked.
  function editPolicy(widgetId) {
    selectedPolicyId = String(widgetId || "")
  }

  function showPolicy(widgetId) {
    selectedPolicyId = String(widgetId || "")
  }

  function setPolicyMode(mode) {
    if (!selectedPolicyId) return
    widgetPolicies = Model.updateWidgetPolicy(widgetPolicies, selectedPolicyId, { mode: mode })
  }

  function cyclePolicyMode() {
    if (!selectedPolicyId) return
    var modes = Model.widgetPolicyModes
    setPolicyMode(modes[(modes.indexOf(selectedPolicy.mode) + 1) % modes.length])
  }

  function adjustPolicyDuration(delta) {
    if (!selectedPolicyId) return
    var current = selectedPolicy.revealSeconds > 0 ? selectedPolicy.revealSeconds : revealSeconds
    widgetPolicies = Model.updateWidgetPolicy(widgetPolicies, selectedPolicyId, {
      revealSeconds: Math.max(1, Math.min(300, current + delta))
    })
  }

  function resetPolicyDuration() {
    if (!selectedPolicyId) return
    widgetPolicies = Model.updateWidgetPolicy(widgetPolicies, selectedPolicyId, { revealSeconds: 0 })
  }

  function setRevealSeconds(value) {
    revealSeconds = Model.boundedInteger(value, revealSeconds, 1, 300)
  }

  function setInteractionMode(mode) {
    if (Model.interactionModes.indexOf(String(mode)) !== -1) interactionMode = String(mode)
  }

  function optionLabel(widgetId) {
    var option = optionFor(widgetId)
    return option ? option.label : widgetId
  }

  function refreshDiagnostics() {
    diagnosticRows = service && service.changeEvents ? service.changeEvents.slice(0, 20) : []
  }

  function latestChange(widgetId) {
    for (var i = 0; i < diagnosticRows.length; i++)
      if (String(diagnosticRows[i].id || "") === String(widgetId || "")) return diagnosticRows[i]
    return null
  }

  function diagnosticText(row) {
    if (!row) return ""
    return optionLabel(String(row.id || "")) + " — " + String(row.reason || "status changed")
  }

  function visibleNow(widgetId) {
    void liveRevision
    if (!service || typeof service.slotsFor !== "function") return false
    var slots = service.slotsFor(widgetId)
    return slots.length > 0 && slots[0].visible === true
  }

  function rowCaption(option) {
    var id = option.value
    if (option.duplicate) {
      return isSelected(id)
        ? option.duplicateCount + " instances · deselect to leave them unmanaged"
        : option.duplicateCount + " instances · multiple instances are not supported"
    }
    if (!isSelected(id)) {
      if (option.missing) return "Not on the bar right now"
      return option.sectionLabel ? option.sectionLabel + " section" : "On the bar"
    }
    var change = latestChange(id)
    if (change && Number(change.timestamp || 0) > Date.now() - 120000)
      return "Revealed " + Model.relativeTime(change.timestamp, Date.now()) + " · " + String(change.reason || "status changed")
    var policy = Model.widgetPolicy(widgetPolicies, id)
    var parts = [policyModeLabel(policy.mode)]
    parts.push(policy.revealSeconds > 0 ? policy.revealSeconds + "s" : revealSeconds + "s")
    parts.push(option.missing ? "not on the bar" : (option.local ? "beside Omatender" : "in place"))
    return parts.join(" · ")
  }

  function toggleLiveReveal() {
    if (service) service.toggleManualReveal()
  }

  // ---- cursor ------------------------------------------------------------
  //
  // One cursor drives both surfaces. It walks the bar in projected order, so
  // j/k travels the map left to right; landing on a pocketed widget also
  // highlights its row below, and hovering a row lights up its tile. That
  // pairing is the whole point of the map, so the two must never disagree.
  readonly property var cursorItems: barMap && barMap.items ? barMap.items : []
  readonly property string cursorId: {
    var item = cursorActive && cursorIndex >= 0 && cursorIndex < cursorItems.length
      ? cursorItems[cursorIndex] : null
    return item ? String(item.id || "") : ""
  }

  function cursorOption() {
    return cursorId !== "" ? optionFor(cursorId) : null
  }

  function indexOfCursorId(widgetId) {
    var id = String(widgetId || "")
    for (var i = 0; i < cursorItems.length; i++)
      if (String(cursorItems[i].id || "") === id) return i
    return -1
  }

  function moveCursor(delta) {
    if (cursorItems.length === 0) return
    if (!cursorActive) {
      cursorActive = true
      cursorIndex = delta > 0 ? 0 : cursorItems.length - 1
    } else {
      cursorIndex = Math.max(0, Math.min(cursorItems.length - 1, cursorIndex + delta))
    }
  }

  function setCursor(index) {
    cursorActive = true
    cursorIndex = index
  }

  function setCursorForId(widgetId) {
    var index = indexOfCursorId(widgetId)
    if (index === -1) return
    cursorActive = true
    cursorIndex = index
  }

  function clearCursorForId(widgetId) {
    if (cursorId === String(widgetId || "")) cursorActive = false
  }

  function activateCursor() {
    if (cursorId !== "") toggleWidget(cursorId)
  }

  function openCursorPolicy() {
    if (cursorId === "") return
    showPolicy(cursorId)
  }

  // ---- persistence -------------------------------------------------------
  function saveSelection() {
    if (!controlShell || typeof controlShell.mutateShellConfig !== "function") {
      saveError = "Could not reach Omarchy's bar settings"
      return false
    }
    var result = null
    var policies = widgetPolicies
    var seconds = revealSeconds
    var mode = interactionMode
    // A structural layout update rebuilds bar slots, so dismiss the popup
    // before committing instead of leaving its anchor in a dying positioner.
    controller.hide()
    controlShell.mutateShellConfig(function(config) {
      result = Model.applySelectionLayout(config, selectedIds, moduleName)
      if (result && !result.error)
        result = Model.setControllerSettings(config, {
          widgetPolicies: policies,
          revealSeconds: seconds,
          interactionMode: mode
        }, moduleName)
    })
    if (!result || result.error) {
      saveError = result ? String(result.error) : "Could not arrange the bar"
      return false
    }
    return true
  }

  function apply() {
    if (!dirty) { close(); return true }
    return saveSelection()
  }

  function arrangeCurrentSelection() {
    beginEditing()
    return saveSelection()
  }

  function arrangeSelection(widgetIds) {
    selectedIds = Model.parseWidgetIds(widgetIds)
    loadSettingsDraft()
    return saveSelection()
  }

  function rebaseLayout() {
    beginEditing()
    return saveSelection()
  }

  function restoreAndDisable() {
    if (!disableArmed) {
      disableArmed = true
      confirmDialog.selectedIndex = 0
      return false
    }
    if (!controlShell || typeof controlShell.mutateShellConfig !== "function") {
      saveError = "Could not reach Omarchy's bar settings"
      return false
    }
    var result = null
    controller.hide()
    controlShell.mutateShellConfig(function(config) {
      result = Model.restoreAndRemove(config, moduleName)
    })
    if (result && !result.error && typeof controlShell.useDefaultBar === "function")
      controlShell.useDefaultBar()
    return result && !result.error
  }

  function open() {
    beginEditing()
    controller.show()
  }

  function close() {
    saveError = ""
    disableArmed = false
    controller.hide()
  }

  function toggle() { opened ? close() : open() }

  function switchPanel(direction) {
    if (bar && typeof bar.switchPanelFrom === "function")
      return bar.switchPanelFrom(barIdentity, direction)
    return false
  }

  // ---- keyboard ----------------------------------------------------------
  function handleMove(dx, dy) {
    if (disableArmed) {
      if (dx !== 0) confirmDialog.selectedIndex = confirmDialog.selectedIndex === 0 ? 1 : 0
      return
    }
    // Up and down cross a whole row of tiles; left and right step one.
    if (dy !== 0) { moveCursor(dy * gridColumns); return }
    if (dx !== 0) moveCursor(dx)
  }

  function handleActivate() {
    if (disableArmed) {
      if (confirmDialog.selectedIndex === 0) disableArmed = false
      else restoreAndDisable()
      return
    }
    if (cursorActive) activateCursor()
  }

  function handleReturn() {
    if (disableArmed || cursorActive) return
    apply()
  }

  function handleEscape() {
    if (disableArmed) { disableArmed = false; return }
    if (cursorActive) { cursorActive = false; return }
    close()
  }

  function handleTextKey(text) {
    if (disableArmed) return
    if (text === "r" || text === "R") { toggleLiveReveal(); return }
    if (text === "a" || text === "A") { apply(); return }
    if (!inspectTucked) return
    if (text === "m" || text === "M") cyclePolicyMode()
    else if (text === "+" || text === "=") adjustPolicyDuration(1)
    else if (text === "-" || text === "_") adjustPolicyDuration(-1)
    else if (text === "0") resetPolicyDuration()
  }

  KeyboardPanel {
    id: pickerPanel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: pickerPanel.fittedContentWidth(Style.space(400))
    contentHeight: pickerPanel.fittedContentHeight(pickerColumn.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.handleMove(dx, dy) }
      onActivateRequested: root.handleActivate()
      onReturnRequested: root.handleReturn()
      onCloseRequested: root.handleEscape()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) { root.handleTextKey(t) }

      Column {
        id: pickerColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(10)

        // ---------- Hero: the same mark you right-clicked, magnified ------
        //
        // No detail pill: PanelHero pins `detail` to the far edge of the label
        // column, which left it floating between the title and the reveal
        // button, tied to neither. The state it carried belongs in the meta
        // line, which is already the place a reader looks for it.
        PanelHero {
          title: "Omatender"
          meta: root.heroSummary
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconComponent: Item {
            implicitWidth: Style.font.display
            implicitHeight: Style.font.display

            Row {
              anchors.centerIn: parent
              spacing: Style.space(4)
              // Stacked, like the mark on the bar — the hero has to be
              // recognisable as the thing the user is looking at up there.
              rotation: 90
              opacity: root.liveRevealing ? 0 : (root.liveManaged > 0 ? 1 : 0.4)
              visible: opacity > 0

              Behavior on opacity { NumberAnimation { duration: 160 } }

              Repeater {
                model: 3

                delegate: Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(5)
                  height: width
                  radius: width / 2
                  color: root.foreground
                }
              }
            }

            Text {
              anchors.centerIn: parent
              text: "\uf053\uf053"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.letterSpacing: -Style.spaceReal(3)
              rotation: 180
              opacity: root.liveRevealing ? 1 : 0
              visible: opacity > 0

              Behavior on opacity { NumberAnimation { duration: 160 } }
            }
          }
          trailingControl: Button {
            id: revealButton
            visible: root.liveManaged > 0
            text: root.liveRevealing ? "Hide all" : "Reveal all"
            iconText: root.liveRevealing ? "\u{F0209}" : "\u{F0208}"
            tooltipText: root.liveRevealing
              ? "Hide all managed widgets again (r)"
              : "Temporarily reveal all managed widgets (r)"
            selected: root.liveRevealing
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            horizontalPadding: Style.space(8)
            verticalPadding: Style.space(3)
            onClicked: root.toggleLiveReveal()
          }
        }

        // ---------- Every bar widget as a tile; fill means tucked away ------
        WidgetGrid {
          id: widgetGrid
          width: parent.width
          items: root.gridItems
          foreground: root.foreground
          accent: Commons.Color.accent
          dim: root.dim
          faint: root.faint
          surface: root.surface
          fontFamily: root.fontFamily
          cursorId: root.cursorId
          inspectId: root.inspectId
          liveIds: root.liveIds
          onTileClicked: function(widgetId) { root.toggleWidget(widgetId) }
          onTileEntered: function(widgetId) { root.setCursorForId(widgetId) }
        }

        // ---------- Inspector: fixed height, so nothing above ever reflows --
        //
        // It follows the cursor, but freezes while the pointer is inside it —
        // otherwise reaching for a control would swap the widget out from under
        // the hand that was reaching.
        Rectangle {
          id: inspector
          width: parent.width
          implicitHeight: inspectorColumn.implicitHeight + Style.space(13)
          height: implicitHeight

          Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
          color: Style.normalFillFor(root.foreground, Commons.Color.accent)
          border.width: 0
          radius: Style.cornerRadius

          HoverHandler {
            id: inspectorHover
            onHoveredChanged: root.inspectorHeld = hovered
          }

          Column {
            id: inspectorColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            spacing: Style.space(6)

            Item {
              width: parent.width
              implicitHeight: Math.max(inspectName.implicitHeight, inspectState.implicitHeight)

              Text {
                id: inspectName
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - inspectState.implicitWidth - Style.space(10))
                text: root.inspectLabel
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.bold: root.inspectTucked
                elide: Text.ElideRight
              }

              Text {
                id: inspectState
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.inspectState
                color: root.inspectLive ? Commons.Color.accent : root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            // Collapsed rather than merely hidden for a widget that is not
            // tucked away, because there is no policy to show. Reserving the
            // row left a hole in the middle of the strip for every loose
            // widget, which is worse than the thing reserving it avoided:
            // the strip sits *below* the grid, so its height changing cannot
            // move a tile under the pointer. Only the controls beneath it
            // shift, and they shift smoothly.
            Item {
              width: parent.width
              implicitHeight: policyGroup.implicitHeight
              visible: root.inspectTucked

              ButtonGroup {
                id: policyGroup
                anchors.left: parent.left
                anchors.right: durationRow.left
                anchors.rightMargin: Style.space(8)
                options: root.policyOptions
                value: root.inspectPolicy.mode
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                focusable: false
                onChanged: function(value) { root.setPolicyMode(value) }
              }

              Row {
                id: durationRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(3)

                Button {
                  text: "−"
                  tooltipText: "One second less"
                  bordered: true
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  horizontalPadding: Style.space(7)
                  verticalPadding: Style.space(2)
                  onClicked: root.adjustPolicyDuration(-1)
                }
                Button {
                  text: root.inspectDurationLabel
                  tooltipText: root.inspectPolicy.revealSeconds > 0
                    ? "Click to use the default of " + root.revealSeconds + "s"
                    : "Using the default"
                  foreground: root.inspectPolicy.revealSeconds > 0 ? root.foreground : root.dim
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  horizontalPadding: Style.space(7)
                  verticalPadding: Style.space(2)
                  onClicked: root.resetPolicyDuration()
                }
                Button {
                  text: "+"
                  tooltipText: "One second more"
                  bordered: true
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  horizontalPadding: Style.space(7)
                  verticalPadding: Style.space(2)
                  onClicked: root.adjustPolicyDuration(1)
                }
              }
            }

            Text {
              width: parent.width
              // Two lines are always reserved so the strip keeps one height.
              height: Math.ceil(Style.font.caption * 2.7)
              text: root.inspectHint
              color: root.faint
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              maximumLineCount: 2
              elide: Text.ElideRight
              verticalAlignment: Text.AlignTop
            }
          }
        }

        PanelSeparator { foreground: root.foreground }

        // ---------- Reveal behavior ----------
        //
        // Both settings are label-plus-control on one line. A section header
        // above a full-width button row cost a line of type and a gap to say
        // what the row already says, and the panel is long enough without it.
        Column {
          width: parent.width
          spacing: Style.space(7)

          Item {
            width: parent.width
            implicitHeight: Math.max(revealLabel.implicitHeight, interactionGroup.implicitHeight)

            Text {
              id: revealLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: "Reveal on"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            ButtonGroup {
              id: interactionGroup
              anchors.right: parent.right
              anchors.left: revealLabel.right
              anchors.leftMargin: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              options: root.interactionOptions
              value: root.interactionMode
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              focusable: false
              onChanged: function(value) { root.setInteractionMode(value) }
            }
          }

          Item {
            width: parent.width
            implicitHeight: durationSlider.implicitHeight

            Text {
              id: durationLabel
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: "Stays visible for"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            PanelSlider {
              id: durationSlider
              anchors.left: durationLabel.right
              anchors.leftMargin: Style.space(12)
              anchors.right: durationValue.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              bar: root.bar
              minimum: 1
              maximum: Math.max(60, root.revealSeconds)
              step: 1
              integer: true
              value: root.revealSeconds
              onMoved: function(value) { root.setRevealSeconds(value) }
              onReleased: function(value) { root.setRevealSeconds(value) }
            }

            Text {
              id: durationValue
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(32)
              horizontalAlignment: Text.AlignRight
              text: root.revealSeconds + "s"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }
        }

        // ---------- Footer ----------
        Text {
          visible: root.saveError !== ""
          width: parent.width
          text: root.saveError
          color: root.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.Wrap
        }

        Item {
          width: parent.width
          implicitHeight: Math.max(maintenanceRow.implicitHeight, actionRow.implicitHeight)

          // Both are real bordered controls. Rendered as bare text they read as
          // stray labels rather than things you could press, and one of them
          // dismantles the whole setup. They stay quieter than Apply through
          // size and a dimmed label, not by dropping their affordance.
          Row {
            id: maintenanceRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Button {
              id: rebaseButton
              text: "Re-learn layout"
              iconText: "\u{F0450}"
              tooltipText: "Re-read where every widget sits now. Omatender already does "
                + "this by itself on startup and whenever the bar changes; this is the manual nudge."
              bordered: true
              foreground: hot ? root.foreground : root.dim
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              horizontalPadding: Style.space(8)
              verticalPadding: Style.space(3)
              onClicked: root.rebaseLayout()
            }

            // Destructive, but rare — so it wears the urgent color on hover
            // rather than shouting in red from the corner of every panel.
            Button {
              id: removeButton
              text: "Restore & remove"
              iconText: "\u{F0A79}"
              tooltipText: "Put every tucked widget back where it came from, then take "
                + "Omatender off the bar. Asks once more first."
              bordered: true
              foreground: hot ? root.urgent : root.dim
              accent: root.urgent
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              horizontalPadding: Style.space(8)
              verticalPadding: Style.space(3)
              onClicked: root.restoreAndDisable()
            }
          }

          Row {
            id: actionRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(8)

            Button {
              id: cancelButton
              visible: root.dirty
              text: "Cancel"
              foreground: root.foreground
              fontFamily: root.fontFamily
              focusable: true
              onClicked: root.close()
            }

            Button {
              id: doneButton
              text: root.dirty ? "Apply" : "Done"
              iconText: root.dirty ? "\u{F012C}" : ""
              foreground: root.foreground
              fontFamily: root.fontFamily
              accent: Commons.Color.accent
              selected: root.dirty
              bordered: true
              focusable: true
              onClicked: root.apply()
            }
          }
        }
      }

      ConfirmDialog {
        id: confirmDialog
        anchors.fill: parent
        opened: root.disableArmed
        message: "Restore every hidden widget and remove Omatender from the bar?"
        confirmText: "Restore & disable"
        foreground: root.foreground
        fontFamily: root.fontFamily
        onCanceled: root.disableArmed = false
        onConfirmed: root.restoreAndDisable()
      }
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: root.opened
    onTriggered: root.refreshDiagnostics()
  }
}
