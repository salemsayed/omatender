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
    property var shellConfig: ({ bar: { layout: {
      left: [], center: [], right: [
        { id: "stress.widget" },
        {
          id: "io.github.salemsayed.omatender",
          hiddenWidgets: "stress.widget",
          revealSeconds: 1,
          animations: true,
          interactionMode: "Hover + click"
        }
      ]
    } } })
  }

  Item {
    width: 100
    height: 30

    Row {
      id: positioner
      move: Transition {
        id: originalMove
        NumberAnimation { properties: "x,y"; duration: 1 }
      }

      Item {
        id: managedSlot
        property string moduleName: "stress.widget"
        property var activeItem: managedContent
        property bool hovered: false
        width: 24
        height: 24
        Item { id: managedContent; property string summary: "ready" }
      }
    }
  }

  Component {
    id: serviceComponent
    Service { shell: fakeShell; startupGraceMs: 0 }
  }

  Loader {
    id: serviceLoader
    active: true
    sourceComponent: serviceComponent
  }

  function fail(message) {
    console.error("LIFECYCLE STRESS FAIL cycle", cycleTimer.cycle, message)
    Qt.exit(1)
  }

  Timer {
    id: cycleTimer
    property int cycle: 0
    property int phase: 0
    interval: 220
    repeat: true
    running: true
    onTriggered: {
      if (phase === 0) {
        if (!serviceLoader.item) fail("service did not load")
        // Reverse a running animation repeatedly; the final target is hidden.
        for (var i = 0; i < 24; i++)
          serviceLoader.item.setSlotShown(managedSlot, i % 2 === 0, 0, false)
        serviceLoader.item.setSlotShown(managedSlot, false, 0, false)
        phase = 1
      } else if (phase === 1) {
        if (managedSlot.opacity !== 1 || managedSlot.scale !== 1
            || serviceLoader.item.hiddenCount !== 1)
          fail("animation did not settle hidden")
        if (positioner.move === originalMove) fail("stress transition was not installed")
        serviceLoader.active = false
        phase = 2
      } else {
        // A windowless ShellRoot makes Item.visible report effective false;
        // opacity/scale and transition ownership remain directly observable.
        // Loader destruction is deferred, so verify it on the following turn.
        if (managedSlot.opacity !== 1 || managedSlot.scale !== 1)
          fail("slot was not restored on destruction: opacity=" + managedSlot.opacity
               + " scale=" + managedSlot.scale)
        if (positioner.move !== originalMove) fail("original move transition was not restored")
        cycle++
        if (cycle >= 12) {
          Qt.exit(0)
          return
        }
        serviceLoader.active = true
        phase = 0
      }
    }
  }
}
