import QtQuick
import Quickshell

ShellRoot {
  QtObject {
    id: fakeBar
    property var moduleSlots: [managedSlot]
  }

  QtObject {
    id: fakeShell
    property var bar: fakeBar
    property var shellConfig: makeConfig("Hover + click", "test.widget")
  }

  QtObject { id: hoverSource }

  Item {
    id: managedSlot
    property string moduleName: "test.widget"
    property var activeItem: managedContent
    property bool hovered: false
    width: 24
    height: 24
    Item { id: managedContent; property string summary: "ready" }
  }

  Service { id: controller; shell: fakeShell; startupGraceMs: 0 }

  function makeConfig(mode, hiddenWidgets) {
    return { bar: { layout: { left: [], center: [], right: [
      { id: "test.widget" },
      {
        id: "io.github.salemsayed.omatender",
        interactionMode: mode,
        revealOnHover: false,
        revealSeconds: 1,
        animations: false,
        hiddenWidgets: hiddenWidgets
      }
    ] } } }
  }

  function configure(mode, hiddenWidgets) {
    fakeShell.shellConfig = makeConfig(mode, hiddenWidgets === undefined ? "test.widget" : hiddenWidgets)
    controller.loadSettings()
    controller.concealTemporaryReveal()
    controller.tick()
  }

  function fail(message) {
    console.error("INTERACTION MODES FAIL", message, JSON.stringify(controller.debugState()))
    Qt.exit(1)
  }

  Timer {
    property int step: 0
    interval: 120
    repeat: true
    running: true
    onTriggered: {
      if (step === 0) {
        configure("Hover only")
        controller.revealTemporarily(false)
        if (controller.revealedCount !== 0 || controller.manualReveal) fail("hover-only accepted click")
        controller.setHoverReveal(hoverSource, true)
        if (controller.revealedCount !== 1 || !controller.peeking) fail("hover-only rejected hover")
      } else if (step === 1) {
        controller.setHoverReveal(hoverSource, false)
        configure("Click only")
        controller.setHoverReveal(hoverSource, true)
        if (controller.revealedCount !== 0 || controller.peeking) fail("click-only accepted hover")
        controller.revealTemporarily(false)
        if (controller.revealedCount !== 1 || !controller.manualReveal) fail("click-only rejected click")
      } else if (step === 2) {
        configure("Disabled")
        controller.revealTemporarily(false)
        controller.setHoverReveal(hoverSource, true)
        if (controller.revealedCount !== 0 || controller.peeking) fail("disabled accepted interaction")
        controller.setManualReveal(true)
        if (controller.revealedCount !== 1 || !controller.manualReveal) fail("forced reveal failed")
        controller.setManualReveal(false)
      } else if (step === 3) {
        configure("invalid mode")
        if (controller.interactionMode !== "Click only") fail("legacy fallback")
        configure("Hover + click", "")
        controller.setManualReveal(true)
        if (controller.manualReveal || controller.hiddenCount !== 0 || controller.revealedCount !== 0)
          fail("empty selection reveal state")
        Qt.exit(0)
      }
      step++
    }
  }
}
