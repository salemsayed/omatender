import QtQuick
import Quickshell
import "Omatender.js" as Model

ShellRoot {
  QtObject {
    id: fakeBar
    property var moduleSlots: []
  }

  QtObject {
    id: fakeShell
    property var bar: fakeBar
    property var shellConfig: ({
      bar: { layout: {
        left: [
          { id: "left.anchor" },
          { id: "drag.widget", token: "settings-survive" },
          { id: "left.tail" }
        ],
        center: [{ id: "center.anchor" }],
        right: [{ id: "right.anchor" }, {
          id: "io.github.salemsayed.omatender",
          hiddenWidgets: "",
          animations: false
        }]
      } }
    })

    function mutateShellConfig(mutator) {
      var next = JSON.parse(JSON.stringify(shellConfig))
      mutator(next)
      shellConfig = next
    }
  }

  Service { id: controller; shell: fakeShell; startupGraceMs: 0 }

  function ids(section) {
    return fakeShell.shellConfig.bar.layout[section].map(function(entry) {
      return typeof entry === "string" ? entry : entry.id
    }).join(",")
  }

  function fail(message) {
    console.error("DRAG HARNESS FAIL", message)
    Qt.exit(1)
  }

  Timer {
    property int step: 0
    interval: 180
    repeat: true
    running: true
    onTriggered: {
      if (step === 0) {
        var origin = controller.captureDragOrigin()
        var next = JSON.parse(JSON.stringify(fakeShell.shellConfig))
        var dragged = next.bar.layout.left.splice(1, 1)[0]
        next.bar.layout.right.splice(1, 0, dragged)
        fakeShell.shellConfig = next
        if (!controller.queueWidgetDrop("drag.widget", "manage", origin))
          fail("manage was not queued")
      } else if (step === 1) {
        if (controller.lastDropError) fail(controller.lastDropError)
        if (controller.lastDropAction !== "manage") fail("missing manage diagnostic")
        if (ids("left") !== "left.anchor,drag.widget,left.tail")
          fail("pre-drag home was not preserved: " + ids("left"))
        var controllerLocation = Model.currentLocation(
          fakeShell.shellConfig.bar.layout, "io.github.salemsayed.omatender"
        )
        var controllerEntry = fakeShell.shellConfig.bar.layout[controllerLocation.section][controllerLocation.index]
        if (controllerEntry.hiddenWidgets !== "drag.widget") fail("selection was not saved")
        if (fakeShell.shellConfig.bar.layout.left[1].token !== "settings-survive")
          fail("entry settings were lost")

        var next = JSON.parse(JSON.stringify(fakeShell.shellConfig))
        var source = Model.currentLocation(next.bar.layout, "drag.widget")
        var released = next.bar.layout[source.section].splice(source.index, 1)[0]
        next.bar.layout.center.splice(0, 0, released)
        fakeShell.shellConfig = next
        if (!controller.queueWidgetDrop("drag.widget", "unmanage", null))
          fail("unmanage was not queued")
      } else if (step === 2) {
        if (controller.lastDropError) fail(controller.lastDropError)
        if (controller.lastDropAction !== "unmanage") fail("missing unmanage diagnostic")
        if (ids("left") !== "left.anchor,left.tail") fail("left layout after release")
        if (ids("center") !== "drag.widget,center.anchor")
          fail("final drop was not preserved: " + ids("center"))
        if (fakeShell.shellConfig.bar.layout.center[0].token !== "settings-survive")
          fail("released settings were lost")
        var location = Model.currentLocation(
          fakeShell.shellConfig.bar.layout, "io.github.salemsayed.omatender"
        )
        var entry = fakeShell.shellConfig.bar.layout[location.section][location.index]
        if (entry.hiddenWidgets !== "" || entry.omatenderLayoutOrigin !== undefined)
          fail("drag release did not clear controller state")
        Qt.exit(0)
      }
      step++
    }
  }
}
