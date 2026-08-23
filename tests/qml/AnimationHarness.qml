import QtQuick
import Quickshell

ShellRoot {
  QtObject {
    id: fakeBar
    property var moduleSlots: [slot]
  }

  QtObject {
    id: fakeShell
    property var bar: fakeBar
    property var shellConfig: ({
      bar: {
        layout: {
          left: [],
          center: [],
          right: [{ id: "io.github.salemsayed.omatender", animations: true }]
        }
      }
    })
  }

  Item {
    Row {
      Item {
        id: slot
        property string moduleName: "third.party.widget"
        property var activeItem: content
        implicitWidth: 24
        implicitHeight: 24
        width: implicitWidth
        height: implicitHeight

        Item { id: content }
      }
    }
  }

  Service {
    id: controller
    startupGraceMs: 0
    shell: fakeShell
    visible: false
  }

  Timer {
    property int step: 0
    interval: 300
    repeat: true
    running: true
    onTriggered: {
      if (step === 0) {
        controller.setSlotShown(slot, false, 0, false)
      } else if (step === 1) {
        if (slot.visible || slot.opacity !== 1 || slot.scale !== 1) Qt.exit(1)
        controller.setSlotShown(slot, true, 0, false)
      } else {
        Qt.exit(slot.visible && slot.opacity > 0.999 && slot.scale > 0.999 ? 0 : 1)
      }
      step++
    }
  }
}
