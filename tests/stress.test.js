const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const model = { console, isFinite, JSON, Math, Object, Array, String, Number, Boolean, RegExp }
vm.createContext(model)
vm.runInContext(fs.readFileSync(path.join(__dirname, "..", "Omatender.js"), "utf8"), model)

const controllerId = model.controllerId
const sections = ["left", "center", "right"]

function clone(value) {
  return JSON.parse(JSON.stringify(value))
}

function layoutJson(config) {
  return JSON.stringify(config.bar.layout)
}

function entryId(entry) {
  return typeof entry === "string" ? entry : entry.id
}

function allIds(layout) {
  return sections.flatMap(section => layout[section].map(entryId))
}

const requestedSeed = Number(process.env.OMATENDER_STRESS_SEED)
const initialSeed = Number.isFinite(requestedSeed) && requestedSeed >= 0
  ? requestedSeed >>> 0
  : 0x5eed1234
let seed = initialSeed
function random() {
  seed = (seed * 1664525 + 1013904223) >>> 0
  return seed / 2 ** 32
}

function randomInt(maximum) {
  return Math.floor(random() * maximum)
}

function makeUniqueLayout(iteration) {
  const layout = { left: [], center: [], right: [] }
  const widgetIds = []
  const widgetCount = 1 + randomInt(30)
  for (let index = 0; index < widgetCount; index++) {
    const id = `stress.${iteration}.${index}`
    widgetIds.push(id)
    const entry = random() < 0.35 ? id : {
      id,
      token: `entry-${iteration}-${index}`,
      settings: { index, enabled: index % 2 === 0, label: `Widget ${index}` }
    }
    layout[sections[randomInt(sections.length)]].push(entry)
  }

  const controllerSection = sections[randomInt(sections.length)]
  const controllerIndex = randomInt(layout[controllerSection].length + 1)
  layout[controllerSection].splice(controllerIndex, 0, {
    id: controllerId,
    hiddenWidgets: "",
    widgetPolicies: "{}",
    revealSeconds: 8,
    interactionMode: "Hover + click"
  })
  return { config: { bar: { layout } }, widgetIds }
}

// Property-style layout test: arbitrary unique layouts and arbitrary selection
// transitions must be idempotent and must round-trip every entry and setting.
const layoutStarted = Date.now()
for (let iteration = 0; iteration < 5000; iteration++) {
  const { config, widgetIds } = makeUniqueLayout(iteration)
  const original = layoutJson(config)
  const firstSelection = widgetIds.filter(() => random() < 0.45)
  const secondSelection = widgetIds.filter(() => random() < 0.35)

  let result = model.applySelectionLayout(config, firstSelection, controllerId)
  assert.equal(result.error, "", `first apply failed at iteration ${iteration}`)
  assert.equal(new Set(allIds(config.bar.layout)).size, widgetIds.length + 1)

  const once = layoutJson(config)
  result = model.applySelectionLayout(config, firstSelection, controllerId)
  assert.equal(result.error, "", `repeat apply failed at iteration ${iteration}`)
  assert.equal(layoutJson(config), once, `layout was not idempotent at iteration ${iteration}`)

  result = model.applySelectionLayout(config, secondSelection, controllerId)
  assert.equal(result.error, "", `second apply failed at iteration ${iteration}`)
  result = model.applySelectionLayout(config, [], controllerId)
  assert.equal(result.error, "", `restore failed at iteration ${iteration}`)
  assert.equal(layoutJson(config), original, `layout did not round-trip at iteration ${iteration}`)
}
const layoutElapsed = Date.now() - layoutStarted

// Property-style drag lifecycle test: native reorder -> manage -> native
// reorder -> unmanage must preserve every entry and the user's final drop.
const dragStarted = Date.now()
for (let iteration = 0; iteration < 1000; iteration++) {
  const { config, widgetIds } = makeUniqueLayout(10000 + iteration)
  const draggedId = widgetIds[randomInt(widgetIds.length)]
  const preDragOrigin = model.captureLayoutOrigin(config.bar.layout)
  let source = model.currentLocation(config.bar.layout, draggedId)
  const entry = config.bar.layout[source.section].splice(source.index, 1)[0]
  let controller = model.currentLocation(config.bar.layout, controllerId)
  config.bar.layout[controller.section].splice(controller.index, 0, entry)

  let result = model.manageDroppedWidget(config, draggedId, preDragOrigin, controllerId)
  assert.equal(result.error, "", `drag manage failed at iteration ${iteration}`)
  assert.ok(model.parseWidgetIds(
    config.bar.layout[model.currentLocation(config.bar.layout, controllerId).section]
      [model.currentLocation(config.bar.layout, controllerId).index].hiddenWidgets
  ).includes(draggedId))

  source = model.currentLocation(config.bar.layout, draggedId)
  const released = config.bar.layout[source.section].splice(source.index, 1)[0]
  const targetSection = sections[randomInt(sections.length)]
  const targetIndex = randomInt(config.bar.layout[targetSection].length + 1)
  config.bar.layout[targetSection].splice(targetIndex, 0, released)
  const wantedIds = JSON.stringify(Object.fromEntries(
    sections.map(section => [section, config.bar.layout[section].map(entryId)])
  ))

  result = model.unmanageDroppedWidget(config, draggedId, controllerId)
  assert.equal(result.error, "", `drag unmanage failed at iteration ${iteration}`)
  assert.equal(JSON.stringify(Object.fromEntries(
    sections.map(section => [section, config.bar.layout[section].map(entryId)])
  )), wantedIds, `drag-away position changed at iteration ${iteration}`)
  assert.equal(new Set(allIds(config.bar.layout)).size, widgetIds.length + 1)
}
const dragElapsed = Date.now() - dragStarted

// Repeat the drag lifecycle while an arbitrary managed group already exists.
// This exercises origin reconciliation, packed neighbours, and later restore.
const groupedDragStarted = Date.now()
for (let iteration = 0; iteration < 500; iteration++) {
  const { config, widgetIds } = makeUniqueLayout(20000 + iteration)
  const draggedId = widgetIds[randomInt(widgetIds.length)]
  const releaseAnchors = widgetIds.filter(id => id !== draggedId)
  if (releaseAnchors.length === 0) continue
  // The UI treats a drop onto another selected widget as an in-group gesture,
  // so exercise release against an ordinary native slot here.
  const anchorId = releaseAnchors[randomInt(releaseAnchors.length)]
  const alreadyManaged = widgetIds.filter(id =>
    id !== draggedId && id !== anchorId && random() < 0.35
  )
  let result = model.applySelectionLayout(config, alreadyManaged, controllerId)
  assert.equal(result.error, "", `group setup failed at iteration ${iteration}`)

  const preDragOrigin = model.captureLayoutOrigin(config.bar.layout)
  let source = model.currentLocation(config.bar.layout, draggedId)
  const entry = config.bar.layout[source.section].splice(source.index, 1)[0]
  let controller = model.currentLocation(config.bar.layout, controllerId)
  config.bar.layout[controller.section].splice(controller.index, 0, entry)
  result = model.manageDroppedWidget(config, draggedId, preDragOrigin, controllerId)
  assert.equal(result.error, "", `grouped manage failed at iteration ${iteration}`)

  source = model.currentLocation(config.bar.layout, draggedId)
  const released = config.bar.layout[source.section].splice(source.index, 1)[0]
  const target = model.currentLocation(config.bar.layout, anchorId)
  config.bar.layout[target.section].splice(target.index, 0, released)
  const wantedIds = JSON.stringify(Object.fromEntries(
    sections.map(section => [section, config.bar.layout[section].map(entryId)])
  ))
  result = model.unmanageDroppedWidget(config, draggedId, controllerId)
  assert.equal(result.error, "", `grouped unmanage failed at iteration ${iteration}`)
  assert.equal(JSON.stringify(Object.fromEntries(
    sections.map(section => [section, config.bar.layout[section].map(entryId)])
  )), wantedIds, `grouped drag-away position changed at iteration ${iteration}`)

  controller = model.currentLocation(config.bar.layout, controllerId)
  const controllerEntry = config.bar.layout[controller.section][controller.index]
  assert.deepEqual(
    new Set(model.parseWidgetIds(controllerEntry.hiddenWidgets)),
    new Set(alreadyManaged),
    `grouped selection changed at iteration ${iteration}`
  )
  result = model.applySelectionLayout(config, [], controllerId)
  assert.equal(result.error, "", `grouped restore failed at iteration ${iteration}`)
  assert.equal(new Set(allIds(config.bar.layout)).size, widgetIds.length + 1)
}
const groupedDragElapsed = Date.now() - groupedDragStarted

// Duplicate plugin instances cannot be represented safely by the id-based
// public setting. Reject new duplicate selections without touching layout, but
// allow a manually entered legacy selection to be removed harmlessly.
const duplicateConfig = { bar: { layout: {
  left: [{ id: "duplicate.widget", instance: 1 }, { id: "left.anchor" }],
  center: [{ id: "duplicate.widget", instance: 2 }],
  right: [{ id: "right.anchor" }, {
    id: controllerId,
    hiddenWidgets: "",
    widgetPolicies: "{}"
  }]
} } }
const duplicateOriginal = layoutJson(duplicateConfig)
let duplicateResult = model.applySelectionLayout(duplicateConfig, ["duplicate.widget"], controllerId)
assert.match(duplicateResult.error, /multiple instances/i)
assert.equal(layoutJson(duplicateConfig), duplicateOriginal)

const duplicateOptions = model.barWidgetOptions(duplicateConfig, {}, [])
const duplicateOption = duplicateOptions.find(option => option.value === "duplicate.widget")
assert.equal(duplicateOption.duplicate, true)
assert.equal(duplicateOption.duplicateCount, 2)

duplicateConfig.bar.layout.right[1].hiddenWidgets = "duplicate.widget"
duplicateResult = model.applySelectionLayout(duplicateConfig, [], controllerId)
assert.equal(duplicateResult.error, "")
assert.deepEqual(
  Array.from(duplicateConfig.bar.layout.left, entryId),
  ["duplicate.widget", "left.anchor"]
)
assert.deepEqual(Array.from(duplicateConfig.bar.layout.center, entryId), ["duplicate.widget"])
assert.equal(duplicateConfig.bar.layout.right[1].hiddenWidgets, "")

// Missing widgets stay selectable/editable without inventing a layout entry.
const missingConfig = { bar: { layout: {
  left: [], center: [], right: [{ id: controllerId, hiddenWidgets: "" }]
} } }
let missingResult = model.applySelectionLayout(missingConfig, ["missing.widget"], controllerId)
assert.equal(missingResult.error, "")
assert.equal(missingConfig.bar.layout.right[0].hiddenWidgets, "missing.widget")
assert.equal(allIds(missingConfig.bar.layout).includes("missing.widget"), false)
missingResult = model.applySelectionLayout(missingConfig, [], controllerId)
assert.equal(missingResult.error, "")

// Malformed structures return errors instead of throwing or partially writing.
const malformedConfigs = [
  null,
  {},
  { bar: null },
  { bar: {} },
  { bar: { layout: null } },
  { bar: { layout: { left: [], center: [], right: [] } } },
  { bar: { layout: { left: [], center: [], right: [controllerId] } } },
  { bar: { layout: { left: {}, center: [], right: [] } } }
]
for (const config of malformedConfigs) {
  assert.doesNotThrow(() => model.applySelectionLayout(config, ["widget"], controllerId))
  assert.notEqual(model.applySelectionLayout(config, ["widget"], controllerId).error, "")
}

// Settings parsing and clamping accept hostile persisted values safely.
const hostileValues = [
  undefined, null, "", "garbage", -Infinity, Infinity, NaN,
  -100000, -1, 0, 1, 299.5, 300, 301, 100000, {}, [], true, false
]
for (const value of hostileValues) {
  const bounded = model.boundedInteger(value, 8, 1, 300)
  assert.ok(Number.isInteger(bounded) && bounded >= 1 && bounded <= 300)
  const policy = model.widgetPolicy({ widget: { mode: value, revealSeconds: value } }, "widget")
  assert.ok(model.widgetPolicyModes.includes(policy.mode))
  assert.ok(Number.isInteger(policy.revealSeconds))
  assert.ok(policy.revealSeconds >= 0 && policy.revealSeconds <= 300)
}

assert.deepEqual(Array.from(model.parseWidgetIds([
  " widget ", null, undefined, "widget", controllerId, "other"
])), ["widget", "other"])
assert.deepEqual(JSON.parse(JSON.stringify(model.parseWidgetPolicies("not-json"))), {})
assert.deepEqual(JSON.parse(JSON.stringify(model.parseWidgetPolicies([]))), {})
assert.deepEqual(JSON.parse(JSON.stringify(model.parseWatchRules(
  "good.widget=a|b;bad;also.good=nested.value|nested.value"
))), {
  "good.widget": ["a", "b"],
  "also.good": ["nested.value"]
})

// Status scanning is bounded, deterministic, cycle-tolerant, and excludes
// geometry/animation-only churn while still observing visual state.
function makeVisualTree(depth, breadth, prefix) {
  const node = { text: prefix, active: false, width: depth * 10, children: [] }
  if (depth <= 0) return node
  for (let index = 0; index < breadth; index++)
    node.children.push(makeVisualTree(depth - 1, breadth, `${prefix}.${index}`))
  return node
}

const largeTree = makeVisualTree(6, 4, "root")
const snapshot = model.statusSnapshot(largeTree, "stress.widget", {})
const parsedSnapshot = JSON.parse(snapshot)
assert.ok(parsedSnapshot.visual.length <= 256)
assert.equal(model.statusSnapshot(largeTree, "stress.widget", {}), snapshot)
largeTree.width = 9999
assert.equal(model.statusSnapshot(largeTree, "stress.widget", {}), snapshot)
largeTree.children[0].children[0].text = "changed"
assert.notEqual(model.statusSnapshot(largeTree, "stress.widget", {}), snapshot)

const cyclicTree = { text: "cycle", children: [] }
cyclicTree.children.push(cyclicTree)
assert.doesNotThrow(() => model.statusSnapshot(cyclicTree, "cyclic.widget", {}))

const cyclicContract = { value: 1 }
cyclicContract.self = cyclicContract
assert.doesNotThrow(() => model.statusSnapshot({ omatenderStatus: cyclicContract }, "exact.widget", {}))

const hostileWidget = { children: [] }
Object.defineProperty(hostileWidget, "attention", {
  enumerable: true,
  get() { throw new Error("hostile getter") }
})
assert.doesNotThrow(() => model.statusSnapshot(hostileWidget, "hostile.widget", {}))

const snapshotStarted = Date.now()
for (let iteration = 0; iteration < 300; iteration++)
  model.statusSnapshot(largeTree, "stress.widget", {})
const snapshotElapsed = Date.now() - snapshotStarted
assert.ok(snapshotElapsed < 8000, `status snapshot stress took ${snapshotElapsed}ms`)

// Observation state remains monotonic under noisy, repeating, and empty input.
let observation = null
let previousSerial = 0
let now = 0
for (let iteration = 0; iteration < 20000; iteration++) {
  now += randomInt(25)
  const observed = random() < 0.05 ? "" : `state-${randomInt(12)}`
  observation = model.advanceObservation(observation, observed, now, 40, 500)
  assert.ok(observation.changeSerial >= previousSerial)
  assert.ok(observation.revealUntil >= 0)
  previousSerial = observation.changeSerial
}

for (const pair of [
  ["", ""], ["bad", "json"], ["{}", "[]"],
  ['{"a":1}', '{"a":2}'], ['{"a":[1,2]}', '{"a":[1,3]}']
]) {
  assert.doesNotThrow(() => model.describeStatusChange(pair[0], pair[1]))
  assert.equal(typeof model.describeStatusChange(pair[0], pair[1]), "string")
}

console.log(`stress tests passed: seed=${initialSeed} 5000 layouts in ${layoutElapsed}ms; 1000 drag cycles in ${dragElapsed}ms; 500 grouped drag cycles in ${groupedDragElapsed}ms; 300 large snapshots in ${snapshotElapsed}ms`)
