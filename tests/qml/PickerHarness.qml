import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons

ShellRoot {
  QtObject {
    id: fakeRegistry
    property var installedPlugins: ({
      "omarchy.workspaces": { name: "Workspaces", barWidget: { displayName: "Workspaces" } },
      "omarchy.clock": { name: "Clock" },
      "omarchy.audio": { name: "Audio" }
    })

  }

  QtObject {
    id: fakeShell
    property var pluginRegistry: fakeRegistry
    property var shellConfig: ({
      bar: {
        layout: {
          left: [{ id: "omarchy.workspaces" }],
          center: [{ id: "omarchy.clock" }],
          right: [
            { id: "omarchy.audio" },
            { id: "io.github.salemsayed.omatender", hiddenWidgets: "omarchy.audio" }
          ]
        }
      }
    })
    function mutateShellConfig(mutator) { mutator(shellConfig) }
  }

  QtObject {
    id: fakeBar
    property var shell: fakeShell
    property color foreground: Commons.Color.foreground
    property color barForeground: Commons.Color.foreground
    property color background: Commons.Color.background
    property color urgent: Commons.Color.urgent
    property string fontFamily: "monospace"
    property string position: "top"
    property int barSize: 26
    property var activePopout: null
    function requestPopout(owner) { activePopout = owner }
    function releasePopout(owner) { if (activePopout === owner) activePopout = null }
    function switchPanelFrom(owner, direction) { return false }
  }

  Item { id: fakeAnchor; width: 24; height: 24 }

  Loader {
    id: pickerLoader
    source: Qt.resolvedUrl("Panel.qml")
    onLoaded: {
      item.bar = fakeBar
      item.anchorItem = fakeAnchor
      item.settings = ({ hiddenWidgets: "omarchy.audio" })
    }
    onStatusChanged: if (status === Loader.Error) Qt.exit(1)
  }

  Timer {
    interval: 250
    running: true
    onTriggered: {
      var picker = pickerLoader.item
      if (!picker) { Qt.exit(1); return }
      picker.beginEditing()
      if (picker.availableWidgets.length !== 3) { Qt.exit(1); return }
      if (!picker.isSelected("omarchy.audio")) { Qt.exit(1); return }
      picker.toggleWidget("omarchy.clock")
      if (!picker.isSelected("omarchy.clock")) { Qt.exit(1); return }
      picker.editPolicy("omarchy.clock")
      picker.cyclePolicyMode()
      picker.adjustPolicyDuration(1)
      if (picker.restoreAndDisable() || !picker.disableArmed) { Qt.exit(1); return }
      picker.disableArmed = false
      if (!picker.saveSelection()) { Qt.exit(1); return }
      var center = fakeShell.shellConfig.bar.layout.center
      var right = fakeShell.shellConfig.bar.layout.right
      if (center.length !== 1
          || center[0].id !== "omarchy.clock"
          || right.length !== 2
          || right[0].id !== "omarchy.audio"
          || right[1].id !== "io.github.salemsayed.omatender"
          || right[1].hiddenWidgets !== "omarchy.audio,omarchy.clock"
          || !right[1].omatenderLayoutOrigin
          || JSON.parse(right[1].widgetPolicies)["omarchy.clock"].mode !== "manual"
          || JSON.parse(right[1].widgetPolicies)["omarchy.clock"].revealSeconds !== 9) {
        Qt.exit(1)
        return
      }
      Qt.exit(0)
    }
  }
}
