import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root

  moduleName: "io.github.salemsayed.omatender-fixture"
  property int statusIndex: 0
  readonly property var labels: ["READY", "SYNCING", "ATTENTION"]
  readonly property var glyphs: ["\uf00c", "\uf021", "\uf071"]
  readonly property string currentLabel: labels[statusIndex % labels.length]
  readonly property string currentGlyph: glyphs[statusIndex % glyphs.length]

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  IpcHandler {
    target: root.moduleName
    function advance(): string {
      root.statusIndex = (root.statusIndex + 1) % root.labels.length
      return root.currentLabel
    }
    function reset(): string {
      root.statusIndex = 0
      return root.currentLabel
    }
    function status(): string { return root.currentLabel }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.currentGlyph + "  " + root.currentLabel
    fontSize: Style.font.caption
    active: root.statusIndex === 2
    activeColor: root.bar ? root.bar.urgent : Commons.Color.urgent
    tooltipText: "Omatender generic visual-state test: " + root.currentLabel
    interactive: false
  }
}
