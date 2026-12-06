import QtQuick
import Quickshell
import qs.plugins.bar as Stock
import "Omatender.js" as Model

// Own the bar whose visual slots we manage. The packaged component remains
// untouched and follows Omarchy updates; shell is its scoped full-bar API.
Stock.Bar {
  id: root

  readonly property var controller: controllerService
  property var hostWidgetRegistry: null

  // Omarchy 4.6 registers the selected bar option but doesn't compile a
  // widget with the same id. Supply our own marker and forward other widgets.
  QtObject {
    id: widgetRegistry
    readonly property var widgets: {
      var hostWidgets = root.hostWidgetRegistry ? root.hostWidgetRegistry.widgets : ({})
      var widgets = Object.assign({}, hostWidgets)
      var marker = hostWidgets[Model.controllerId]
      widgets[Model.controllerId] = {
        component: markerComponent,
        metadata: marker ? marker.metadata : ({ displayName: "Omatender", firstParty: false })
      }
      return widgets
    }
    function metadataFor(id) {
      var widget = widgets[id]
      return widget ? widget.metadata : null
    }
  }

  onBarWidgetRegistryChanged: {
    if (barWidgetRegistry === widgetRegistry) return
    hostWidgetRegistry = barWidgetRegistry
    barWidgetRegistry = widgetRegistry
  }

  Component {
    id: markerComponent
    BarWidget {
      controllerService: root.controller
      controllerBar: root
    }
  }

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
}
