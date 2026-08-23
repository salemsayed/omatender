import QtQuick
import Quickshell
import "Omatender.js" as Model

ShellRoot {
  property string before: ""

  Item {
    id: widget
    property bool attention: false

    Text {
      id: label
      visible: true
      text: "Ready"
    }

    Item {
      visible: false
      Text { text: "Panel-only text" }
    }
  }

  Component.onCompleted: {
    before = Model.statusSnapshot(widget, "third.party.widget", {})
    label.text = "Changed"
  }

  Timer {
    interval: 50
    running: true
    onTriggered: {
      var after = Model.statusSnapshot(widget, "third.party.widget", {})
      Qt.exit(before !== "" && before !== after ? 0 : 1)
    }
  }
}
