const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const context = { console, isFinite, JSON, Math, Object, Array, String, Number, Boolean, RegExp }
vm.createContext(context)
vm.runInContext(fs.readFileSync(path.join(__dirname, "..", "Omatender.js"), "utf8"), context)

assert.deepEqual(
  Array.from(context.parseWidgetIds(" omarchy.audio,omarchy.audio\nomarchy.bluetooth,")),
  ["omarchy.audio", "omarchy.bluetooth"]
)
assert.deepEqual(
  Array.from(context.parseWidgetIds("io.github.salemsayed.omatender,omarchy.power")),
  ["omarchy.power"]
)

const pickerOptions = context.barWidgetOptions({
  bar: {
    layout: {
      left: [{ id: "omarchy.workspaces" }],
      center: ["omarchy.clock"],
      right: [
        { id: "omarchy.audio" },
        { id: "io.github.salemsayed.omatender" }
      ]
    }
  }
}, {
  "omarchy.workspaces": { name: "Workspaces", barWidget: { displayName: "Workspaces" } },
  "omarchy.clock": { name: "Clock" },
  "omarchy.audio": { name: "Audio" },
  "missing.widget": { name: "Missing Widget" }
}, ["omarchy.audio", "missing.widget"])
assert.deepEqual(Array.from(pickerOptions, option => option.value), [
  "omarchy.workspaces", "omarchy.clock", "omarchy.audio", "missing.widget"
])
assert.equal(pickerOptions[0].label, "Workspaces")
assert.equal(pickerOptions[0].description, "Reveals in place — Left · omarchy.workspaces")
assert.equal(pickerOptions[0].sectionLabel, "Left")
assert.equal(pickerOptions[0].local, false)
assert.equal(pickerOptions[2].description, "Groups beside Omatender · omarchy.audio")
assert.equal(pickerOptions[2].local, true)
assert.equal(pickerOptions[2].category, "")
assert.equal(pickerOptions[2].icon, context.categoryIcon(""))
assert.equal(pickerOptions[3].missing, true)
assert.deepEqual(Array.from(context.toggleWidgetId(["omarchy.audio"], "omarchy.clock")), [
  "omarchy.audio", "omarchy.clock"
])
assert.deepEqual(Array.from(context.toggleWidgetId(["omarchy.audio"], "omarchy.audio")), [])

function ids(entries) {
  return Array.from(entries, entry => typeof entry === "string" ? entry : entry.id)
}

const packedConfig = {
  bar: {
    layout: {
      left: [{ id: "left.a", setting: 1 }, { id: "left.hidden", setting: 2 }],
      center: [{ id: "center.a" }],
      right: [
        { id: "right.a" },
        { id: "right.hidden.1", setting: "one" },
        { id: "right.hidden.2", setting: "two" },
        { id: "right.b" },
        { id: "io.github.salemsayed.omatender", hiddenWidgets: "" }
      ]
    }
  }
}
let arrangement = context.applySelectionLayout(packedConfig, [
  "left.hidden", "right.hidden.1", "right.hidden.2"
], "io.github.salemsayed.omatender")
assert.equal(arrangement.error, "")
assert.deepEqual(ids(packedConfig.bar.layout.left), ["left.a", "left.hidden"])
assert.deepEqual(ids(packedConfig.bar.layout.right), [
  "right.a", "right.b", "right.hidden.1", "right.hidden.2",
  "io.github.salemsayed.omatender"
])
assert.equal(packedConfig.bar.layout.left[1].setting, 2)
assert.ok(packedConfig.bar.layout.right[4].omatenderLayoutOrigin)
assert.deepEqual(
  JSON.parse(JSON.stringify(context.selectionPlacements(
    packedConfig, ["left.hidden", "right.hidden.1"], "io.github.salemsayed.omatender"
  ))),
  {
    "left.hidden": { section: "left", local: false, behavior: "in-place" },
    "right.hidden.1": { section: "right", local: true, behavior: "grouped" }
  }
)

// Deselect out of order: each item returns to its original section and the
// final sequence converges exactly, while live entry settings survive moves.
arrangement = context.applySelectionLayout(packedConfig, [
  "left.hidden", "right.hidden.2"
], "io.github.salemsayed.omatender")
assert.equal(arrangement.error, "")
assert.deepEqual(ids(packedConfig.bar.layout.right), [
  "right.a", "right.hidden.1", "right.b", "right.hidden.2",
  "io.github.salemsayed.omatender"
])
assert.equal(packedConfig.bar.layout.right[1].setting, "one")

arrangement = context.applySelectionLayout(
  packedConfig, [], "io.github.salemsayed.omatender"
)
assert.equal(arrangement.error, "")
assert.deepEqual(ids(packedConfig.bar.layout.left), ["left.a", "left.hidden"])
assert.deepEqual(ids(packedConfig.bar.layout.center), ["center.a"])
assert.deepEqual(ids(packedConfig.bar.layout.right), [
  "right.a", "right.hidden.1", "right.hidden.2", "right.b",
  "io.github.salemsayed.omatender"
])
assert.equal(packedConfig.bar.layout.left[1].setting, 2)
assert.equal(packedConfig.bar.layout.right[1].setting, "one")
assert.equal(packedConfig.bar.layout.right[2].setting, "two")
assert.equal(packedConfig.bar.layout.right[4].hiddenWidgets, "")
assert.equal("omatenderLayoutOrigin" in packedConfig.bar.layout.right[4], false)

const settingsResult = context.setControllerSettings(packedConfig, {
  widgetPolicies: { "right.hidden.1": { mode: "manual", revealSeconds: 12 } },
  revealSeconds: 500,
  interactionMode: "Hover only"
}, "io.github.salemsayed.omatender")
assert.equal(settingsResult.error, "")
assert.equal(packedConfig.bar.layout.right[4].revealSeconds, 300)
assert.equal(packedConfig.bar.layout.right[4].interactionMode, "Hover only")
assert.deepEqual(JSON.parse(packedConfig.bar.layout.right[4].widgetPolicies), {
  "right.hidden.1": { mode: "manual", revealSeconds: 12 }
})

const policies = context.updateWidgetPolicy({}, "right.hidden.1", {
  mode: "manual", revealSeconds: 12
})
assert.deepEqual(JSON.parse(JSON.stringify(context.widgetPolicy(policies, "right.hidden.1"))), {
  mode: "manual", revealSeconds: 12
})
assert.deepEqual(JSON.parse(context.serializeWidgetPolicies(policies)), {
  "right.hidden.1": { mode: "manual", revealSeconds: 12 }
})
assert.deepEqual(JSON.parse(JSON.stringify(context.widgetPolicy({}, "unknown"))), {
  mode: "automatic", revealSeconds: 0
})

const rebaseConfig = {
  bar: { layout: {
    left: [{ id: "left.a" }], center: [], right: [
      { id: "right.a" }, { id: "right.hidden" }, { id: "right.b" },
      { id: "io.github.salemsayed.omatender", hiddenWidgets: "" }
    ]
  } }
}
context.applySelectionLayout(rebaseConfig, ["right.hidden"], "io.github.salemsayed.omatender")
// Simulate an external bar reorder while the managed widget is packed.
rebaseConfig.bar.layout.right.splice(0, 0, rebaseConfig.bar.layout.right.splice(1, 1)[0])
context.applySelectionLayout(rebaseConfig, ["right.hidden"], "io.github.salemsayed.omatender")
context.applySelectionLayout(rebaseConfig, [], "io.github.salemsayed.omatender")
assert.deepEqual(ids(rebaseConfig.bar.layout.right), [
  "right.b", "right.a", "right.hidden", "io.github.salemsayed.omatender"
])

const removeConfig = JSON.parse(JSON.stringify(rebaseConfig))
context.applySelectionLayout(removeConfig, ["right.hidden"], "io.github.salemsayed.omatender")
const removed = context.restoreAndRemove(removeConfig, "io.github.salemsayed.omatender")
assert.equal(removed.error, "")
assert.deepEqual(ids(removeConfig.bar.layout.right), ["right.b", "right.a", "right.hidden"])

const rules = context.parseWatchRules("my.widget=state|service.count;broken;other.widget=online")
assert.deepEqual(Array.from(rules["my.widget"]), ["state", "service.count"])
assert.deepEqual(Array.from(rules["other.widget"]), ["online"])

const widget = {
  active: true,
  attentionCount: 2,
  width: 48,
  countdown: 100,
  animationPhase: 0.2,
  service: { count: 3 },
  children: [
    { visible: true, text: "Ready", children: [] },
    { visible: false, children: [{ visible: true, text: "Hidden panel", children: [] }] }
  ]
}
const first = context.statusSnapshot(widget, "my.widget", rules)
widget.width = 72
widget.countdown = 99
widget.animationPhase = 0.8
assert.equal(context.statusSnapshot(widget, "my.widget", rules), first)
widget.service.count = 4
assert.notEqual(context.statusSnapshot(widget, "my.widget", rules), first)

const visualBefore = context.statusSnapshot(widget, "another.widget", {})
widget.children[0].text = "Needs attention"
assert.notEqual(context.statusSnapshot(widget, "another.widget", {}), visualBefore)
const hiddenBranch = context.statusSnapshot(widget, "another.widget", {})
widget.children[1].children[0].text = "Panel-only churn"
assert.notEqual(context.statusSnapshot(widget, "another.widget", {}), hiddenBranch)

const exact = { active: true, omatenderStatus: { z: 1, a: false } }
const exactSnapshot = context.statusSnapshot(exact, "x", {})
exact.active = false
assert.equal(context.statusSnapshot(exact, "x", {}), exactSnapshot)
exact.omatenderStatus.z = 2
assert.notEqual(context.statusSnapshot(exact, "x", {}), exactSnapshot)

assert.equal(
  context.describeStatusChange('{"status":{"workingCount":1}}', '{"status":{"workingCount":2}}'),
  "workingCount changed"
)

assert.equal(context.boundedInteger("12", 8, 1, 300), 12)
assert.equal(context.boundedInteger("bad", 8, 1, 300), 8)
assert.equal(context.boolValue("false", true), false)
assert.equal(context.relativeTime(10_000, 12_000), "just now")
assert.equal(context.relativeTime(10_000, 42_000), "32s ago")
assert.equal(context.relativeTime(10_000, 190_000), "3m ago")

let observation = context.advanceObservation(null, "a", 0, 400, 8000)
assert.equal(observation.snapshot, "a")
observation = context.advanceObservation(observation, "b", 100, 400, 8000)
assert.equal(observation.revealUntil, 0)
observation = context.advanceObservation(observation, "b", 501, 400, 8000)
assert.equal(observation.snapshot, "b")
assert.equal(observation.revealUntil, 8501)
assert.equal(observation.changeSerial, 1)

assert.equal(context.barDropAction(false, true, true, false), "manage")
assert.equal(context.barDropAction(true, false, true, false), "unmanage")
assert.equal(context.barDropAction(true, false, true, true), "")
assert.equal(context.barDropAction(true, true, true, false), "")
assert.equal(context.barDropAction(true, false, false, false), "")
assert.equal(context.pointInsideRect(9, 9, 10, 10, 20, 20, 2), true)
assert.equal(context.pointInsideRect(7, 9, 10, 10, 20, 20, 2), false)
assert.equal(context.pointInsideRect(NaN, 9, 10, 10, 20, 20, 2), false)

// A native drop first moves the widget beside Omatender. Enrollment must use
// the pre-drag snapshot as its remembered home, including for remote sections.
const droppedConfig = { bar: { layout: {
  left: [{ id: "left.a" }, { id: "drag.widget", token: 42 }, { id: "left.b" }],
  center: [],
  right: [{ id: "right.a" }, {
    id: "io.github.salemsayed.omatender",
    hiddenWidgets: "",
    animations: false
  }]
} } }
const dragOrigin = context.captureLayoutOrigin(droppedConfig.bar.layout)
const draggedEntry = droppedConfig.bar.layout.left.splice(1, 1)[0]
droppedConfig.bar.layout.right.splice(1, 0, draggedEntry)
let dropResult = context.manageDroppedWidget(
  droppedConfig, "drag.widget", dragOrigin, "io.github.salemsayed.omatender"
)
assert.equal(dropResult.error, "")
assert.equal(dropResult.changed, true)
assert.deepEqual(ids(droppedConfig.bar.layout.left), ["left.a", "drag.widget", "left.b"])
assert.equal(droppedConfig.bar.layout.left[1].token, 42)
assert.deepEqual(ids(droppedConfig.bar.layout.right), [
  "right.a", "io.github.salemsayed.omatender"
])
assert.equal(droppedConfig.bar.layout.right[1].hiddenWidgets, "drag.widget")

// Drag-away writes a new home before deselection, so the ordinary restoration
// path preserves the new native drop instead of snapping back to the old one.
const releasedEntry = droppedConfig.bar.layout.left.splice(1, 1)[0]
droppedConfig.bar.layout.center.push(releasedEntry)
dropResult = context.unmanageDroppedWidget(
  droppedConfig, "drag.widget", "io.github.salemsayed.omatender"
)
assert.equal(dropResult.error, "")
assert.equal(dropResult.changed, true)
assert.deepEqual(ids(droppedConfig.bar.layout.left), ["left.a", "left.b"])
assert.deepEqual(ids(droppedConfig.bar.layout.center), ["drag.widget"])
assert.equal(droppedConfig.bar.layout.center[0].token, 42)
assert.equal(droppedConfig.bar.layout.right[1].hiddenWidgets, "")
assert.equal("omatenderLayoutOrigin" in droppedConfig.bar.layout.right[1], false)

const duplicateDropConfig = { bar: { layout: {
  left: [{ id: "duplicate.drop" }, { id: "duplicate.drop" }],
  center: [],
  right: [{ id: "io.github.salemsayed.omatender", hiddenWidgets: "" }]
} } }
const duplicateDropBefore = JSON.stringify(duplicateDropConfig)
dropResult = context.manageDroppedWidget(
  duplicateDropConfig, "duplicate.drop",
  context.captureLayoutOrigin(duplicateDropConfig.bar.layout),
  "io.github.salemsayed.omatender"
)
assert.match(dropResult.error, /multiple instances/i)
assert.equal(JSON.stringify(duplicateDropConfig), duplicateDropBefore)

console.log("model tests passed")
