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
    property var shellConfig: ({
      bar: {
        layout: {
          left: [],
          center: [],
          right: [{ id: "test.widget" }, {
            id: "io.github.salemsayed.omatender",
            interactionMode: "Hover + click",
            revealSeconds: 1,
            hiddenWidgets: "test.widget"
          }]
        }
      }
    })
  }

  QtObject { id: hoverSource }

  Item {
    id: managedSlot
    property string moduleName: "test.widget"
    property var activeItem: managedContent
    property bool hovered: false
    width: 24
    height: 24
    Item { id: managedContent; property string state: "ready" }
  }

  Service {
    id: controller
    startupGraceMs: 0
    shell: fakeShell
  }

  Timer {
    property int step: 0
    interval: 300
    repeat: true
    running: true
    onTriggered: {
      if (step === 0) {
        controller.revealTemporarily(false)
      } else if (step === 1) {
        if (!controller.peeking) Qt.exit(1)
      } else if (step === 2) {
        controller.revealTemporarily(false)
      } else if (step === 4) {
        if (!controller.peeking) Qt.exit(1)
      } else if (step === 6) {
        if (controller.peeking) Qt.exit(1)
        controller.setHoverReveal(hoverSource, true)
        if (!controller.peeking) Qt.exit(1)
        controller.setHoverReveal(hoverSource, false)
        if (!controller.peeking) Qt.exit(1)
      } else if (step === 7) {
        Qt.exit(controller.peeking ? 1 : 0)
      }
      step++
    }
  }
}
