#!/usr/bin/env python3
"""Load the real packaged bar through OmaTender's scoped full-bar adapter."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
QS = shutil.which("qs")
SHELL = Path("/usr/share/omarchy/shell")
HARNESS = '''
import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
  QtObject {
    id: facade
    property var barConfig: ({ position: "top", layout: { left: [], center: [], right: [
      { id: "test.counter" }, { id: "io.github.salemsayed.omatender", hiddenWidgets: "test.counter",
        animations: false, revealSeconds: 1, interactionMode: "Click only" }] } })
    function mutateShellConfig(mutator) {
      var config = { bar: JSON.parse(JSON.stringify(barConfig)) }
      mutator(config)
      barConfig = config.bar
      return true
    }
    function pluginShellForBarEntry(owner, id) { return null }
  }
  QtObject {
    id: registry
    property int revision: 0
    property var widgets: ({
      "test.counter": { component: counterComponent, metadata: { displayName: "Counter", firstParty: false } },
      "io.github.salemsayed.omatender": { component: markerComponent, metadata: { displayName: "Omatender", firstParty: false } }
    })
    function metadataFor(id) { return widgets[id] ? widgets[id].metadata : null }
  }
  Component {
    id: counterComponent
    Item {
      property var bar: null
      property string moduleName: "test.counter"
      property var settings: ({})
      property int omatenderStatus: 0
      implicitWidth: 28; implicitHeight: 26
    }
  }
  Component { id: markerComponent; BarWidget {} }
  Bar { id: tender; barWidgetRegistry: registry; barConfig: facade.barConfig; shell: facade }
  IpcHandler {
    target: "fixture"
    function status(): string {
      var debug = tender.controller.debugState()
      debug.hosts = tender.controller.panelHosts.length
      debug.position = tender.position
      debug.config = facade.barConfig
      return JSON.stringify(debug)
    }
    function settle(): string {
      tender.controller.startupGraceMs = 0
      tender.controller.rebuildGraceUntil = 0
      return "ok"
    }
    function show(): string { tender.controller.setManualReveal(true); return "ok" }
    function hide(): string { tender.controller.setManualReveal(false); return "ok" }
    function change(): string {
      var slots = tender.controller.slotsFor("test.counter")
      for (var i = 0; i < slots.length; i++) slots[i].activeItem.omatenderStatus++
      return "ok"
    }
    function choose(ids: string): string { return tender.controller.hostAction("chooseSelection", ids) ? "ok" : "failed" }
    function position(value: string): string {
      facade.mutateShellConfig(function(config) { config.bar.position = value })
      return "ok"
    }
    function drop(action: string): string {
      tender.controller.queueWidgetDrop("test.counter", action, tender.controller.captureDragOrigin())
      return "ok"
    }
  }
}
'''

@unittest.skipUnless(QS and SHELL.exists() and os.environ.get("WAYLAND_DISPLAY"), "Omarchy and Wayland required")
class FullBarTests(unittest.TestCase):
    def test_scoped_bar_hiding_status_reveal_selection_drag_and_orientation(self):
        with tempfile.TemporaryDirectory(prefix="omatender-fullbar-test-") as temporary:
            base = Path(temporary)
            config = base / "qml"
            config.mkdir()
            for name in ("Bar.qml", "BarWidget.qml", "Service.qml", "Panel.qml", "WidgetGrid.qml", "Omatender.js"):
                shutil.copy2(ROOT / name, config / name)
            for directory in SHELL.iterdir():
                if directory.is_dir(): (config / directory.name).symlink_to(directory, target_is_directory=True)
            (config / "shell.qml").write_text(HARNESS)
            runtime = base / "runtime"; runtime.mkdir(mode=0o700)
            toggles = base / ".local/state/omarchy/toggles"; toggles.mkdir(parents=True)
            (toggles / "bar-off").touch()  # Invisible fixture; no live desktop layout changes.
            display = Path(os.environ["WAYLAND_DISPLAY"])
            if not display.is_absolute(): display = Path(os.environ["XDG_RUNTIME_DIR"]) / display
            env = dict(os.environ, HOME=str(base), XDG_RUNTIME_DIR=str(runtime), WAYLAND_DISPLAY=str(display), QT_QPA_PLATFORM="wayland")
            log_path = base / "qml.log"
            with log_path.open("w") as log:
                process = subprocess.Popen([QS, "-p", str(config)], env=env, stdout=log, stderr=subprocess.STDOUT)
                def call(method, *args):
                    return subprocess.run([QS, "ipc", "-p", str(config), "call", "--", "fixture", method, *args], env=env,
                                          text=True, capture_output=True, timeout=3).stdout.strip()
                def wait_for(predicate, timeout=6):
                    deadline = time.monotonic() + timeout; status = {}
                    while time.monotonic() < deadline:
                        try: status = json.loads(call("status"))
                        except ValueError: pass
                        if predicate(status): return status
                        if process.poll() is not None: break
                        time.sleep(.05)
                    self.fail(f"State: {status}\n{log_path.read_text()}")
                try:
                    wait_for(lambda s: s.get("hosts", 0) > 0 and s.get("hiddenCount") == 1)
                    call("show")
                    wait_for(lambda s: s.get("revealedCount") == 1)
                    call("hide")
                    wait_for(lambda s: s.get("hiddenCount") == 1)
                    wait_for(lambda s: s.get("graceRemainingMs") == 0, timeout=12)
                    time.sleep(.6); call("change")
                    wait_for(lambda s: s.get("revealedCount") == 1)
                    wait_for(lambda s: s.get("hiddenCount") == 1)
                    self.assertEqual(call("choose", ""), "ok")
                    wait_for(lambda s: s.get("selectedIds") == [])
                    self.assertEqual(call("drop", "manage"), "ok")
                    wait_for(lambda s: s.get("selectedIds") == ["test.counter"])
                    self.assertEqual(call("drop", "unmanage"), "ok")
                    wait_for(lambda s: s.get("selectedIds") == [])
                    self.assertEqual(call("choose", "test.counter"), "ok")
                    wait_for(lambda s: s.get("selectedIds") == ["test.counter"])
                    call("position", "left")
                    wait_for(lambda s: s.get("position") == "left" and s.get("hiddenCount") == 1)
                    call("show")
                    wait_for(lambda s: s.get("revealedCount") == 1)
                finally:
                    process.terminate()
                    try: process.wait(timeout=3)
                    except subprocess.TimeoutExpired: process.kill(); process.wait(timeout=3)
            text = log_path.read_text()
            for error in ("ReferenceError", "TypeError", "Failed to load configuration", "Binding loop"):
                self.assertNotIn(error, text)

if __name__ == "__main__": unittest.main(verbosity=2)
