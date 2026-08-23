import QtQuick
import Quickshell

ShellRoot {
  QtObject {
    id: fakeBar
    property var moduleSlots: [traySlot]
    property var activePopout: null
  }

  QtObject {
    id: fakeShell
    property var bar: fakeBar
    property var shellConfig: ({
      bar: {
        layout: {
          left: [],
          center: [],
          right: [{ id: "omarchy.tray" }, {
            id: "io.github.salemsayed.omatender",
            animations: false,
            interactionMode: "Click only",
            hiddenWidgets: "omarchy.tray"
          }]
        }
      }
    })
  }

  Item {
    id: traySlot
    property string moduleName: "omarchy.tray"
    property var activeItem: trayContent
    property bool hovered: false

    Item {
      id: trayContent
      property bool expanded: false
      property int drawerCount: 1
      property var pinnedItems: []
      property var drawerItems: ["fixture"]
    }
  }

  Service {
    id: controller
    startupGraceMs: 0
    shell: fakeShell
  }

  function fail(message) {
    console.error("TRAY INTEGRATION FAIL", message)
    Qt.exit(1)
  }

  Timer {
    property int step: 0
    interval: 180
    repeat: true
    running: true
    onTriggered: {
      if (step === 0) {
        controller.tick()
        if (controller.hiddenCount !== 1 || trayContent.expanded)
          root.fail("tray did not start collapsed")
        controller.setManualReveal(true)
        if (controller.revealedCount !== 1 || !trayContent.expanded)
          root.fail("outer reveal did not open the nested tray drawer")
      } else if (step === 1) {
        controller.setManualReveal(false)
        if (controller.hiddenCount !== 1 || trayContent.expanded)
          root.fail("conceal did not collapse the nested tray drawer")
        fakeBar.activePopout = trayContent
        controller.tick()
        if (controller.revealedCount !== 1 || !trayContent.expanded)
          root.fail("open tray popup did not retain its anchor")
      } else if (step === 2) {
        fakeBar.activePopout = null
        controller.tick()
        if (controller.hiddenCount !== 1 || trayContent.expanded)
          root.fail("tray did not collapse after its popup closed")
        Qt.exit(0)
      }
      step++
    }
  }
}
