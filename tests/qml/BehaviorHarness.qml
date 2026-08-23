import QtQuick
import Quickshell

ShellRoot {
  QtObject {
    id: fakeBar
    property var moduleSlots: [remoteSlot, localSlot, pinnedSlot]
  }

  QtObject {
    id: fakeShell
    property var bar: fakeBar
    property var shellConfig: ({
      bar: { layout: {
        left: [{ id: "remote.widget" }],
        center: [{ id: "pinned.widget" }],
        right: [
          { id: "local.widget" },
          {
            id: "io.github.salemsayed.omatender",
            hiddenWidgets: "remote.widget,local.widget,pinned.widget",
            revealSeconds: 1,
            interactionMode: "Hover + click",
            animations: false,
            widgetPolicies: "{\"local.widget\":{\"mode\":\"manual\",\"revealSeconds\":0}}"
          }
        ]
      } }
    })
  }

  QtObject { id: controllerHover }

  Item {
    id: stage
    width: 100; height: 30
    Row {
      Item {
        id: remoteSlot
        property string moduleName: "remote.widget"
        property var activeItem: remoteContent
        property bool hovered: false
        width: 24; height: 24
        Item { id: remoteContent; property string summary: "ready" }
      }
      Item {
        id: localSlot
        property string moduleName: "local.widget"
        property var activeItem: localContent
        property bool hovered: false
        width: 24; height: 24
        Item { id: localContent; property string summary: "ready" }
      }
      Item {
        id: pinnedSlot
        property string moduleName: "pinned.widget"
        property var activeItem: pinnedContent
        property bool hovered: false
        width: 24; height: 24
        Item { id: pinnedContent; property string summary: "ready" }
      }
    }
  }

  Service { id: controller; shell: fakeShell; startupGraceMs: 0 }

  Timer {
    property int step: 0
    interval: 360
    repeat: true
    running: true
    function fail(message) { console.error("BEHAVIOR FAIL step", step, message); Qt.exit(1) }
    onTriggered: {
      if (step === 0) {
        if (remoteSlot.visible || localSlot.visible || pinnedSlot.visible) fail("initial visibility")
        if (controller.hiddenCount !== 3) fail("initial hidden count " + controller.hiddenCount)
        controller.setHoverReveal(controllerHover, true)
      } else if (step === 1) {
        controller.tick()
        if (!localSlot.visible || remoteSlot.visible !== false)
          fail("scoped controller hover local=" + localSlot.visible + " remote=" + remoteSlot.visible
            + " debug=" + JSON.stringify(controller.debugState()))
        controller.setHoverReveal(controllerHover, false)
        localSlot.hovered = true
        controller.tick()
      } else if (step === 2) {
        if (!localSlot.visible) fail("slot hover envelope")
        localSlot.hovered = false
        controller.tick()
      } else if (step === 3) {
        if (localSlot.visible) fail("hover grace did not close")
        controller.revealTemporarily(false)
      } else if (step === 4) {
        if (!remoteSlot.visible || !localSlot.visible || !pinnedSlot.visible) fail("click scope")
        controller.concealTemporaryReveal()
      } else if (step === 5) {
        // Every managed widget conceals now that no mode opts out of hiding.
        if (remoteSlot.visible || localSlot.visible || pinnedSlot.visible) fail("conceal")
        remoteContent.summary = "changed"
      } else if (step === 8) {
        if (!remoteSlot.visible || controller.changeEvents.length < 1) fail("automatic status reveal")
        if (controller.changeEvents[0].id !== "remote.widget") fail("diagnostic id")
        var next = controller.states
        next["local.widget"].revealUntil = Date.now() + 5000
        controller.states = next
        controller.tick()
        if (localSlot.visible) fail("manual-only status suppression")
        Qt.exit(0)
      }
      step++
    }
  }
}
