import QtQuick
import Quickshell
import qs.plugins.bar as Stock
import "Omatender.js" as Model

// Own the bar whose visual slots we manage. The packaged component remains
// untouched and follows Omarchy updates; shell is its scoped full-bar API.
Stock.Bar {
  id: root

  readonly property var controller: controllerService
  readonly property var widgetManifests: {
    var out = ({})
    var widgets = barWidgetRegistry ? barWidgetRegistry.widgets : ({})
    for (var id in widgets) {
      var meta = widgets[id].metadata || ({})
      out[id] = { id: id, name: meta.displayName || id, kinds: ["bar-widget"], barWidget: meta }
    }
    return out
  }

  // Adapter for our own controller only, never injected into other plugins.
  // shellConfig is a local bar-only snapshot, not the host configuration.
  QtObject {
    id: controllerApi
    readonly property var bar: root
    readonly property var shellConfig: ({ bar: root.barConfig })
    readonly property var pluginRegistry: registrySnapshot
    function serviceFor(id) { return id === Model.controllerId ? controllerService : null }
    function mutateShellConfig(mutator) {
      return root.shell && typeof root.shell.mutateShellConfig === "function"
        ? root.shell.mutateShellConfig(mutator) : false
    }
    function useDefaultBar() {
      Quickshell.execDetached(["omarchy", "bar", "use", "omarchy.bar"])
    }
  }
  QtObject {
    id: registrySnapshot
    readonly property var installedPlugins: root.widgetManifests
  }
  Service { id: controllerService; shell: controllerApi }

  function attachController() {
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || slot.moduleName !== Model.controllerId || !slot.activeItem) continue
      var widget = slot.activeItem
      widget.controllerService = controllerService
      widget.controllerBar = root
    }
  }

  // Slots finish their asynchronous component loads after registration.
  // This only attaches our own marker; it never reads another service object.
  Timer { interval: 100; running: true; repeat: true; onTriggered: root.attachController() }
}
