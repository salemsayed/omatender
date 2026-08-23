import QtQuick
import Quickshell

ShellRoot {
  Loader {
    id: widgetLoader
    source: Qt.resolvedUrl("BarWidget.qml")
    onStatusChanged: if (status === Loader.Error) Qt.exit(1)
  }

  Timer {
    interval: 250
    running: true
    onTriggered: Qt.exit(widgetLoader.status === Loader.Ready ? 0 : 1)
  }
}
