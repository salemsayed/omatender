import QtQuick
import Quickshell

ShellRoot {
  QtObject {
    id: fakeHost
    property bool opened: false
    property string chosen: ""
    function open() { opened = true }
    function chooseSelection(value) { chosen = value; return true }
  }

  Loader {
    id: serviceLoader
    source: Qt.resolvedUrl("Service.qml")
    onStatusChanged: if (status === Loader.Error) Qt.exit(1)
  }

  Timer {
    interval: 250
    running: true
    onTriggered: {
      if (serviceLoader.status !== Loader.Ready || !serviceLoader.item) {
        Qt.exit(1)
        return
      }
      var service = serviceLoader.item
      service.registerPanelHost(fakeHost)
      service.registerPanelHost(fakeHost)
      if (service.panelHosts.length !== 1) { Qt.exit(1); return }
      service.hostAction("open")
      if (!service.pickerOpen()) { Qt.exit(1); return }
      if (!service.hostAction("chooseSelection", "a,b") || fakeHost.chosen !== "a,b") {
        Qt.exit(1)
        return
      }
      service.unregisterPanelHost(fakeHost)
      Qt.exit(service.panelHosts.length === 0 ? 0 : 1)
    }
  }
}
