import QtQuick
import Quickshell

ShellRoot {
  id: root

  QtObject {
    id: fakeBar
    property var moduleSlots: [managedSlot]
  }

  QtObject {
    id: fakeShell
    property var bar: fakeBar
    property var shellConfig: ({
      bar: { layout: {
        left: [], center: [], right: [
          { id: "managed.widget" },
          { id: "io.github.salemsayed.omatender", animations: true }
        ]
      } }
    })
  }

  Item {
    id: stage
    width: 400
    height: 30

    Row {
      id: rightPositioner
      anchors.right: parent.right

      Item {
        id: managedSlot
        property string moduleName: "managed.widget"
        property string region: "right"
        property var activeItem: managedContent
        property bool hovered: false
        width: visible ? 80 : 0
        height: 24
        Item { id: managedContent; property string summary: "ready" }
      }

      Item { id: controllerSlot; width: 24; height: 24 }
      Item { id: fixedNeighbor; width: 52; height: 24 }
    }
  }

  Service {
    id: controller
    startupGraceMs: 0
    shell: fakeShell
    visible: false
  }

  function neighborX() {
    return fixedNeighbor.mapToItem(stage, 0, 0).x
  }

  function fail(message) {
    console.error("RIGHT ANCHOR FAIL", message,
      "neighborX=" + neighborX(), "rowX=" + rightPositioner.x,
      "neighborLocalX=" + fixedNeighbor.x)
    Qt.exit(1)
  }

  Timer {
    property int step: 0
    property real collapsedX: 0
    interval: 240
    repeat: true
    running: true
    onTriggered: {
      if (step === 0) {
        controller.setSlotShown(managedSlot, false, 0, false)
      } else if (step === 1) {
        if (managedSlot.visible) root.fail("managed slot did not collapse")
        collapsedX = root.neighborX()
        controller.setSlotShown(managedSlot, true, 0, false)
      } else if (step === 2) {
        if (Math.abs(root.neighborX() - collapsedX) > 0.01)
          root.fail("a later sibling moved during reveal")
        if (rightPositioner.move)
          root.fail("right-anchored positioner received a move transition")
      } else if (step === 3) {
        if (Math.abs(root.neighborX() - collapsedX) > 0.01)
          root.fail("a later sibling did not remain pinned")
        Qt.exit(0)
      }
      step++
    }
  }
}
