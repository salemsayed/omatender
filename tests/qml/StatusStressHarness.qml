import QtQuick
import Quickshell
import "Omatender.js" as Model

ShellRoot {
  property var nodes: []

  Item { id: visualRoot }

  Component {
    id: textComponent
    Text {
      property int attentionCount: 0
      text: "status"
    }
  }

  function fail(message) {
    console.error("STATUS STRESS FAIL", message)
    Qt.exit(1)
  }

  Component.onCompleted: {
    var created = []
    for (var i = 0; i < 300; i++) {
      var item = textComponent.createObject(visualRoot, {
        text: "status-" + i,
        attentionCount: i % 5
      })
      if (!item) { fail("could not create node " + i); return }
      created.push(item)
    }
    nodes = created
    Qt.callLater(runStress)
  }

  function runStress() {
    var before = Model.statusSnapshot(visualRoot, "qml.stress.widget", {})
    var parsed = JSON.parse(before)
    if (parsed.visual.length > 256) { fail("node budget exceeded"); return }
    visualRoot.width = 9999
    if (Model.statusSnapshot(visualRoot, "qml.stress.widget", {}) !== before) {
      fail("geometry churn changed snapshot"); return
    }
    nodes[10].text = "changed"
    if (Model.statusSnapshot(visualRoot, "qml.stress.widget", {}) === before) {
      fail("visual change was missed"); return
    }
    var started = Date.now()
    for (var iteration = 0; iteration < 80; iteration++)
      Model.statusSnapshot(visualRoot, "qml.stress.widget", {})
    var elapsed = Date.now() - started
    if (elapsed > 5000) { fail("80 snapshots took " + elapsed + "ms"); return }
    console.log("QML status stress passed in", elapsed, "ms")
    for (var i = 0; i < nodes.length; i++) nodes[i].destroy()
    Qt.exit(0)
  }
}
