import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "Omatender.js" as Model

// The service reconciles the remembered layout on startup and on every shell
// config change, but only writes when something actually differs. That
// decision pulls in two directions:
//
//   write too little — a widget moved by any other route leaves the remembered
//   positions pointing at neighbours that are no longer there, and releasing a
//   managed widget later puts it back in the wrong place;
//
//   write too much — every write re-enters through onShellConfigChanged and
//   the service never settles.
//
// One comparison covers both because `omatenderLayoutOrigin` is stored on
// Omatender's own bar entry, inside bar.layout: stringifying the layout
// compares the packed arrangement and the remembered positions together. That
// is load-bearing and easy to break — move the origin anywhere else and moving
// an unmanaged widget would silently stop being noticed, because the packed
// result is byte-identical. This harness is what would catch that.
ShellRoot {
  id: harness

  property int failures: 0
  property int writes: 0

  function check(condition, message) {
    if (condition) return true
    console.log("FAIL " + message)
    failures++
    return false
  }

  function freshLayout() {
    return {
      left: [{ id: "keep.a" }, { id: "move.me" }, { id: "keep.b" }],
      center: [{ id: "keep.c" }],
      right: [
        { id: "packed.one" },
        { id: "packed.two" },
        { id: "loose.one" },
        { id: "io.github.salemsayed.omatender", hiddenWidgets: "packed.one,packed.two" }
      ]
    }
  }

  QtObject {
    id: fakeRegistry
    property var installedPlugins: ({})
  }

  QtObject {
    id: fakeShell
    property var pluginRegistry: fakeRegistry
    property var bar: null
    property var shellConfig: ({ bar: { layout: harness.freshLayout() } })
    function mutateShellConfig(mutator) {
      harness.writes++
      mutator(shellConfig)
      shellConfigChanged()
    }
  }

  QtObject {
    id: fakeBar
    property var shell: fakeShell
    property color foreground: Commons.Color.foreground
    property string fontFamily: "monospace"
    property bool vertical: false
  }

  Loader {
    id: serviceLoader
    source: Qt.resolvedUrl("Service.qml")
    onLoaded: {
      item.shell = fakeShell
      if ("bar" in item) item.bar = fakeBar
    }
    onStatusChanged: if (status === Loader.Error) { console.log("FAIL service failed to load"); Qt.exit(1) }
  }

  function storedOrigin() {
    var entry = Model.controllerEntryFor(fakeShell.shellConfig, Model.controllerId)
    return JSON.stringify(entry ? Model.parseLayoutOrigin(entry.omatenderLayoutOrigin) : null)
  }

  function packedIds() {
    var out = []
    var right = fakeShell.shellConfig.bar.layout.right
    for (var i = 0; i < right.length; i++) out.push(right[i].id)
    return out.join(",")
  }

  Timer {
    interval: 400
    running: true
    onTriggered: {
      var service = serviceLoader.item
      if (!check(service !== null, "service did not load")) { Qt.exit(1); return }

      // Settle from a cold start.
      service.reconcilingLayout = false
      service.maybeReconcileLayout()
      var settledOrigin = harness.storedOrigin()
      var settledPacked = harness.packedIds()
      check(settledOrigin !== "null", "a cold start should record an origin")

      // Already settled: reconciling again must not write.
      var writesBefore = harness.writes
      service.reconcilingLayout = false
      service.maybeReconcileLayout()
      check(harness.writes === writesBefore,
        "a settled config must not be rewritten (" + (harness.writes - writesBefore) + " extra writes)")
      check(harness.storedOrigin() === settledOrigin, "a settled origin must not drift")

      // Someone moves an UNMANAGED widget by another route. The packed section
      // is unaffected, so a layout-only comparison would skip this entirely.
      var layout = fakeShell.shellConfig.bar.layout
      var moved = layout.left.splice(1, 1)[0]
      layout.center.push(moved)

      service.reconcilingLayout = false
      service.maybeReconcileLayout()

      check(harness.packedIds() === settledPacked,
        "an unrelated move must not disturb the packed group")
      var afterOrigin = harness.storedOrigin()
      check(afterOrigin !== settledOrigin,
        "the remembered layout must follow a widget that moved sections")
      var parsed = JSON.parse(afterOrigin)
      check(parsed.sections.center.indexOf("move.me") !== -1,
        "the origin should record the new section")
      check(parsed.sections.left.indexOf("move.me") === -1,
        "the origin should forget the old section")

      // And it must settle again rather than writing on every tick.
      service.reconcilingLayout = false
      service.maybeReconcileLayout()
      var quiet = harness.writes
      for (var i = 0; i < 8; i++) {
        service.reconcilingLayout = false
        service.maybeReconcileLayout()
      }
      check(harness.writes === quiet,
        "reconciliation must converge, got " + (harness.writes - quiet) + " writes after settling")

      // Nothing managed: there is no layout to remember, so nothing to write.
      fakeShell.shellConfig = ({ bar: { layout: harness.freshLayout() } })
      fakeShell.shellConfig.bar.layout.right[3].hiddenWidgets = ""
      service.loadSettings()
      var idleWrites = harness.writes
      service.reconcilingLayout = false
      service.maybeReconcileLayout()
      check(harness.writes === idleWrites, "an unmanaged bar must not be rewritten")

      if (harness.failures > 0) {
        console.log("QML reconcile harness FAILED with " + harness.failures + " problem(s)")
        Qt.exit(1)
      } else {
        console.log("QML reconcile harness passed: stale origins caught, no write loop")
        Qt.exit(0)
      }
    }
  }
}
