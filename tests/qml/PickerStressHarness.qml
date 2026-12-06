import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons

ShellRoot {
  property var originalOrders: ({})

  QtObject {
    id: fakeRegistry
    property var installedPlugins: ({})
  }

  QtObject {
    id: fakeShell
    property var pluginRegistry: fakeRegistry
    property var shellConfig: ({})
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
    active: false
    source: Qt.resolvedUrl("Panel.qml")
    onLoaded: {
      item.bar = fakeBar
      item.anchorItem = fakeAnchor
      item.settings = ({ hiddenWidgets: "" })
    }
    onStatusChanged: if (status === Loader.Error) Qt.exit(1)
  }

  function entryId(entry) { return typeof entry === "string" ? entry : entry.id }

  function buildFixture() {
    var manifests = {}
    var layout = { left: [], center: [], right: [] }
    var sections = ["left", "center", "right"]
    for (var i = 0; i < 90; i++) {
      var id = "picker.widget." + i
      manifests[id] = {
        name: "Picker Widget " + i,
        category: i % 3 === 0 ? "network" : (i % 3 === 1 ? "audio" : "system")
      }
      var entry = i % 4 === 0 ? id : { id: id, token: "token-" + i, value: i }
      layout[sections[i % 3]].push(entry)
    }
    manifests["duplicate.widget"] = { name: "Duplicate Widget", category: "status" }
    layout.left.splice(3, 0, { id: "duplicate.widget", instance: 1 })
    layout.right.splice(7, 0, { id: "duplicate.widget", instance: 2 })
    layout.right.push({
      id: "io.github.salemsayed.omatender",
      hiddenWidgets: "",
      revealSeconds: 8,
      interactionMode: "Hover + click",
      widgetPolicies: "{}"
    })
    fakeRegistry.installedPlugins = manifests
    fakeShell.shellConfig = { bar: { layout: layout } }
    originalOrders = {
      left: layout.left.map(entryId),
      center: layout.center.map(entryId),
      right: layout.right.map(entryId)
    }
  }

  function fail(message) {
    console.error("PICKER STRESS FAIL", message)
    Qt.exit(1)
  }

  Component.onCompleted: {
    buildFixture()
    pickerLoader.active = true
  }

  Timer {
    interval: 500
    running: true
    onTriggered: {
      var picker = pickerLoader.item
      if (!picker) { fail("picker did not load"); return }
      picker.beginEditing()
      if (picker.availableWidgets.length !== 91) fail("option count " + picker.availableWidgets.length)

      var duplicate = picker.optionFor("duplicate.widget")
      if (!duplicate || !duplicate.duplicate || duplicate.duplicateCount !== 2)
        fail("duplicate metadata")
      picker.toggleWidget("duplicate.widget")
      if (picker.isSelected("duplicate.widget")) fail("duplicate became selected")

      var expected = []
      for (var i = 0; i < 90; i += 4) {
        var id = "picker.widget." + i
        picker.toggleWidget(id)
        expected.push(id)
      }
      picker.setRevealSeconds(9999)
      if (picker.revealSeconds !== 300) fail("duration upper bound")
      picker.setRevealSeconds(-9999)
      if (picker.revealSeconds !== 1) fail("duration lower bound")
      picker.setInteractionMode("invalid")
      if (picker.interactionMode !== "Hover + click") fail("invalid interaction changed state")
      picker.setInteractionMode("Click only")
      picker.editPolicy(expected[expected.length - 1])
      picker.setPolicyMode("manual")
      for (var move = 0; move < 400; move++) picker.moveCursor(move % 2 === 0 ? 1 : -1)

      if (!picker.saveSelection()) fail("save failed: " + picker.saveError)
      var controllerEntry = fakeShell.shellConfig.bar.layout.right[
        fakeShell.shellConfig.bar.layout.right.length - 1
      ]
      if (controllerEntry.id !== "io.github.salemsayed.omatender") fail("controller moved")
      if (controllerEntry.hiddenWidgets.split(",").length !== expected.length) fail("selection count")
      if (controllerEntry.revealSeconds !== 1 || controllerEntry.interactionMode !== "Click only")
        fail("global settings persistence")
      if (JSON.parse(controllerEntry.widgetPolicies)[expected[expected.length - 1]].mode !== "manual")
        fail("policy persistence")

      picker.settings = controllerEntry
      picker.beginEditing()
      picker.clearSelection()
      if (!picker.saveSelection()) fail("restore failed: " + picker.saveError)
      var layout = fakeShell.shellConfig.bar.layout
      if (JSON.stringify(layout.left.map(entryId)) !== JSON.stringify(originalOrders.left)
          || JSON.stringify(layout.center.map(entryId)) !== JSON.stringify(originalOrders.center)
          || JSON.stringify(layout.right.map(entryId)) !== JSON.stringify(originalOrders.right))
        fail("layout did not restore")
      Qt.exit(0)
    }
  }
}
