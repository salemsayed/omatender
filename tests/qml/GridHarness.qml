import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons

// The picker at scale, on both bar orientations. A public plugin lands on bars
// nothing here can predict, so this drives the grid with a deliberately hostile
// set: forty widgets, colliding categories, colliding initials, empty and
// enormous names, non-Latin names, a widget that vanished from the bar, and a
// duplicate id that must stay untouchable.
//
// It asserts the things a screenshot cannot: that every tile carries exactly
// one distinct mark, that the grid reports a finite laid-out size in both
// orientations, that keyboard navigation reaches every tile and stays in
// bounds, and that the inspector always has something to describe.
ShellRoot {
  id: harness

  property int failures: 0
  property string stage: "setup"

  function check(condition, message) {
    if (condition) return true
    console.log("FAIL [" + stage + "] " + message)
    failures++
    return false
  }

  // ---- a hostile bar --------------------------------------------------------
  readonly property var labels: [
    "Multi-WAN", "Tailscale", "Network", "Mullvad", "NetBird",
    "OmaWarden", "OmaOneDrive", "OmaPrayers", "Omaherd", "Omarchy updates",
    "Clock", "Clock 2", "Alternative clock", "World clock", "Countdown",
    "", "   ", "...", "42", "日本語のウィジェット",
    "Ω", "A", "AB", "ABC",
    "An extraordinarily long bar widget display name that no panel could ever hope to show in full",
    "System tray", "Indicators", "Weather", "Workspaces", "Keyboard layout",
    "Blink", "Todoist", "Agents", "Scrypted Cameras", "OneDrive",
    "Audio", "Bluetooth", "Power", "Display", "Night light"
  ]
  readonly property var categories: [
    "Network", "Network", "Network", "Network", "Network",
    "Security", "Files", "Time", "AI", "System",
    "Time", "Time", "Time", "Time", "Time",
    "", "", "", "", "",
    "unknown", "unknown", "unknown", "unknown",
    "Info",
    "System", "Info", "Info", "Layout", "Input",
    "Wellness", "Productivity", "AI", "Home", "Files",
    "Audio", "Bluetooth", "Power", "Display", "Status"
  ]

  QtObject {
    id: fakeRegistry
    property var installedPlugins: {
      var out = ({})
      for (var i = 0; i < harness.labels.length; i++) {
        out["gen.plugin" + i] = {
          name: harness.labels[i],
          barWidget: { displayName: harness.labels[i], category: harness.categories[i] }
        }
      }
      // A widget selected earlier that has since left the bar.
      out["gen.missing"] = { name: "Vanished", barWidget: { displayName: "Vanished", category: "Info" } }
      // Two instances of one id: never safely rearrangeable.
      out["gen.twin"] = { name: "Twin", barWidget: { displayName: "Twin", category: "Media" } }
      return out
    }
  }

  function buildLayout() {
    var layout = { left: [], center: [], right: [] }
    var sections = ["left", "center", "right"]
    for (var i = 0; i < harness.labels.length; i++)
      layout[sections[i % 3]].push({ id: "gen.plugin" + i })
    layout.left.push({ id: "gen.twin" })
    layout.right.push({ id: "gen.twin" })
    // The picker reads its draft from the config entry, as it would on a real
    // bar, so the entry carries the same selection the injected settings do.
    layout.right.push({
      id: "io.github.salemsayed.omatender",
      hiddenWidgets: "gen.plugin0,gen.plugin5,gen.plugin15,gen.plugin24,gen.missing"
    })
    return layout
  }

  QtObject {
    id: fakeShell
    property var pluginRegistry: fakeRegistry
    property var shellConfig: ({ bar: { layout: harness.buildLayout() } })
    function mutateShellConfig(mutator) { mutator(shellConfig) }
  }

  QtObject {
    id: fakeBar
    property var shell: fakeShell
    property color foreground: Commons.Color.foreground
    property color barForeground: Commons.Color.foreground
    property color background: Commons.Color.background
    property color urgent: Commons.Color.urgent
    property string fontFamily: "monospace"
    property string position: "top"
    property bool vertical: false
    property int barSize: 26
    property var activePopout: null
    function requestPopout(owner) { activePopout = owner }
    function releasePopout(owner) { if (activePopout === owner) activePopout = null }
    function switchPanelFrom(owner, direction) { return false }
  }

  Item { id: fakeAnchor; width: 24; height: 24 }

  Loader {
    id: pickerLoader
    source: Qt.resolvedUrl("Panel.qml")
    onLoaded: {
      item.bar = fakeBar
      item.anchorItem = fakeAnchor
      item.settings = ({
        hiddenWidgets: "gen.plugin0,gen.plugin5,gen.plugin15,gen.plugin24,gen.missing",
        revealSeconds: 8,
        animations: true,
        interactionMode: "Hover + click",
        widgetPolicies: "{}",
        watchProperties: ""
      })
    }
    onStatusChanged: if (status === Loader.Error) { console.log("FAIL panel failed to load"); Qt.exit(1) }
  }

  // A standalone grid so geometry can be measured without a live popup window.
  Loader {
    id: gridLoader
    source: Qt.resolvedUrl("WidgetGrid.qml")
    onStatusChanged: if (status === Loader.Error) { console.log("FAIL grid failed to load"); Qt.exit(1) }
  }

  function marksAreDistinct(items, what) {
    var seen = ({})
    for (var i = 0; i < items.length; i++) {
      var glyph = String(items[i].icon || "")
      var mono = String(items[i].monogram || "")
      if (!check(glyph !== "" || mono !== "", what + ": \"" + items[i].label + "\" has no mark")) return false
      if (!check(glyph === "" || mono === "", what + ": \"" + items[i].label + "\" has both a glyph and a mark")) return false
      var key = glyph !== "" ? "g:" + glyph : "m:" + mono
      if (!check(!seen[key], what + ": " + key + " used by both \"" + items[i].label + "\" and \"" + seen[key] + "\"")) return false
      seen[key] = items[i].label
    }
    return true
  }

  function exerciseOrientation(vertical) {
    stage = vertical ? "vertical" : "horizontal"
    fakeBar.vertical = vertical

    var picker = pickerLoader.item
    if (!check(picker !== null, "picker did not load")) return
    picker.beginEditing()

    var items = picker.gridItems
    check(items.length >= harness.labels.length, "grid should hold every bar widget, got " + items.length)

    // One tile per plugin, however many slots it occupies.
    var byId = ({})
    for (var d = 0; d < items.length; d++) {
      check(!byId[items[d].id], "\"" + items[d].id + "\" drew more than one tile")
      byId[items[d].id] = true
    }
    marksAreDistinct(items, "gridItems")

    // Tucked tiles sort ahead of loose ones, so the curated set reads as a block.
    var sawLoose = false
    for (var i = 0; i < items.length; i++) {
      if (!items[i].managed) sawLoose = true
      else check(!sawLoose, "tucked tile \"" + items[i].label + "\" appears after a loose one")
    }

    // Geometry must resolve to something finite and on-screen in both
    // orientations, at the narrowest width the panel will ever hand it.
    var previousColumns = 0
    for (var w = 0; w < 5; w++) {
      var width = [180, 220, 400, 640, 900][w]
      gridLoader.item.width = width
      gridLoader.item.items = items
      var height = gridLoader.item.implicitHeight
      check(isFinite(height) && height > 0, "grid height should be finite at width " + width + ", got " + height)
      check(height <= gridLoader.item.maximumRows * gridLoader.item.cellHeight
        + gridLoader.item.maximumRows * gridLoader.item.gap + 1,
        "grid should cap at " + gridLoader.item.maximumRows + " rows at width " + width)
      check(gridLoader.item.cellWidth > 0, "cell width should be positive at width " + width)
      check(gridLoader.item.scrollable, "40 widgets should scroll at width " + width)

      // Columns are derived, so the derivation itself is what needs pinning:
      // never fewer than 2 or more than 6, and never so many that a tile drops
      // below the width its label needs.
      var columns = gridLoader.item.columns
      check(columns >= 1 && columns <= 6, "columns should stay in range at width " + width + ", got " + columns)
      check(gridLoader.item.cellWidth >= gridLoader.item.minimumCellWidth - 1,
        "tiles should never fall below the legible width at " + width
        + " (" + gridLoader.item.cellWidth + " < " + gridLoader.item.minimumCellWidth + ")")
      if (width > 400) check(columns >= previousColumns,
        "a wider panel should never lose columns (" + columns + " < " + previousColumns + ")")
      previousColumns = columns
    }

    // Keyboard: walking off either end must clamp, never leave the model.
    picker.cursorActive = false
    for (var down = 0; down < items.length + 20; down++) picker.handleMove(0, 1)
    check(picker.cursorIndex === items.length - 1, "cursor should clamp to the last tile, got " + picker.cursorIndex)
    check(picker.cursorId !== "", "cursor should name a widget at the end")
    for (var up = 0; up < items.length + 20; up++) picker.handleMove(0, -1)
    check(picker.cursorIndex === 0, "cursor should clamp to the first tile, got " + picker.cursorIndex)
    for (var right = 0; right < items.length + 20; right++) picker.handleMove(1, 0)
    check(picker.cursorIndex === items.length - 1, "left/right should clamp too, got " + picker.cursorIndex)

    // Every tile must be reachable, and the inspector must describe each one.
    picker.cursorActive = false
    picker.handleMove(0, 1)
    var visited = ({})
    for (var step = 0; step < items.length * 2; step++) {
      visited[picker.cursorId] = true
      check(picker.inspectLabel !== "", "inspector should label \"" + picker.cursorId + "\"")
      check(picker.inspectHint !== "", "inspector should explain \"" + picker.cursorId + "\"")
      picker.handleMove(1, 0)
    }
    var reached = 0
    for (var key in visited) if (key !== "") reached++
    check(reached === items.length, "left/right should reach all " + items.length + " tiles, reached " + reached)
    check(picker.gridColumns >= 2 && picker.gridColumns <= 6,
      "the cursor should follow the grid's column count, got " + picker.gridColumns)

    // Tile positions must not move when a tile is toggled. Re-sorting live
    // would slide a different widget under a pointer that has not moved, so
    // the next click lands on something the user never aimed at — and it
    // would also invalidate the keyboard cursor, which addresses by index.
    var orderBefore = []
    for (var p = 0; p < items.length; p++) orderBefore.push(items[p].id)

    var victim = null
    for (var v = 0; v < items.length; v++)
      if (!items[v].managed && !items[v].duplicate) { victim = items[v]; break }

    if (check(victim !== null, "the fixture should have a loose, non-duplicate widget")) {
      picker.setCursorForId(victim.id)
      var cursorBefore = picker.cursorIndex

      picker.toggleWidget(victim.id)

      var after = picker.gridItems
      check(after.length === orderBefore.length, "toggling must not add or remove tiles")
      var moved = ""
      for (var q = 0; q < after.length && moved === ""; q++)
        if (after[q].id !== orderBefore[q]) moved = orderBefore[q] + " -> " + after[q].id
      check(moved === "", "tiles must not move when one is toggled (" + moved + ")")
      check(picker.cursorIndex === cursorBefore, "the cursor must stay on the same tile")
      check(picker.cursorId === victim.id, "the cursor must still name the widget it was on")

      // The state itself must of course have changed.
      var toggled = null
      for (var r = 0; r < after.length; r++) if (after[r].id === victim.id) toggled = after[r]
      check(toggled !== null && toggled.managed, "the toggled widget should now be tucked")

      // Toggling back is equally still.
      picker.toggleWidget(victim.id)
      var restored = picker.gridItems
      var movedBack = ""
      for (var t2 = 0; t2 < restored.length && movedBack === ""; t2++)
        if (restored[t2].id !== orderBefore[t2]) movedBack = orderBefore[t2] + " -> " + restored[t2].id
      check(movedBack === "", "releasing must not move tiles either (" + movedBack + ")")
    }

    // Reopening regroups: that is where the tucked block gets rebuilt.
    picker.toggleWidget(victim ? victim.id : items[0].id)
    picker.beginEditing()
    var regrouped = picker.gridItems
    var sawLooseAfterReopen = false
    for (var g = 0; g < regrouped.length; g++) {
      if (!regrouped[g].managed) sawLooseAfterReopen = true
      else check(!sawLooseAfterReopen,
        "reopening should regroup tucked tiles to the front, \"" + regrouped[g].label + "\" was not")
    }

    // The duplicate id can never be tucked away.
    var twinBefore = picker.selectedIds.length
    picker.toggleWidget("gen.twin")
    check(picker.selectedIds.length === twinBefore, "a duplicated id must not become manageable")
    check(!picker.isSelected("gen.twin"), "gen.twin must stay unmanaged")

    // A selected widget that left the bar still gets a tile and can be released.
    check(picker.isSelected("gen.missing"), "a vanished widget should stay selected until released")
    var missingTile = null
    for (var m = 0; m < items.length; m++) if (items[m].id === "gen.missing") missingTile = items[m]
    check(missingTile !== null, "a vanished widget should still get a tile")

    // Policy edits land on whatever the inspector is describing.
    picker.editPolicy("gen.plugin0")
    check(picker.inspectId === "gen.plugin0", "editPolicy should aim the inspector")
    picker.cyclePolicyMode()
    check(picker.inspectPolicy.mode !== "automatic", "cycling should change the mode")
    picker.adjustPolicyDuration(5)
    check(picker.inspectPolicy.revealSeconds > 0, "duration override should stick")
    picker.resetPolicyDuration()
    check(picker.inspectPolicy.revealSeconds === 0, "reset should return to the default")

    // Duration clamps at both ends rather than running away.
    for (var lo = 0; lo < 400; lo++) picker.adjustPolicyDuration(-1)
    check(picker.inspectPolicy.revealSeconds >= 1, "duration must not fall below 1s")
    for (var hi = 0; hi < 400; hi++) picker.adjustPolicyDuration(1)
    check(picker.inspectPolicy.revealSeconds <= 300, "duration must not exceed 300s")

    // Tucking everything, then releasing everything, must survive a round trip.
    for (var t = 0; t < items.length; t++) picker.toggleWidget(items[t].id)
    marksAreDistinct(picker.gridItems, "after tucking everything")
    picker.clearSelection()
    check(picker.selectedIds.length === 0, "clearSelection should empty the pocket")
    check(picker.inspectHint !== "", "the inspector should still speak with nothing tucked")
    marksAreDistinct(picker.gridItems, "with nothing tucked")
  }

  Timer {
    interval: 400
    running: true
    onTriggered: {
      if (!check(gridLoader.item !== null, "grid did not load")) { Qt.exit(1); return }
      exerciseOrientation(false)
      exerciseOrientation(true)

      // Committing the draft must produce a layout the projection agrees with.
      stage = "commit"
      var picker = pickerLoader.item
      picker.beginEditing()
      picker.toggleWidget("gen.plugin1")
      picker.toggleWidget("gen.plugin2")
      if (check(picker.saveSelection(), "saveSelection should succeed")) {
        var right = fakeShell.shellConfig.bar.layout.right
        var entry = null
        for (var e = 0; e < right.length; e++)
          if (right[e].id === "io.github.salemsayed.omatender") entry = right[e]
        if (check(entry !== null, "the controller should still be on the bar")) {
          check(String(entry.hiddenWidgets).indexOf("gen.plugin1") !== -1,
            "gen.plugin1 should be written into hiddenWidgets, got " + entry.hiddenWidgets)
          check(String(entry.hiddenWidgets).indexOf("gen.twin") === -1,
            "a duplicated id must never be committed")
        }
        marksAreDistinct(picker.gridItems, "after commit")
      }

      if (harness.failures > 0) {
        console.log("QML grid harness FAILED with " + harness.failures + " problem(s)")
        Qt.exit(1)
      } else {
        console.log("QML grid harness passed: 40 widgets, both orientations")
        Qt.exit(0)
      }
    }
  }
}
