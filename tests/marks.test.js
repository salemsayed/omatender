// Every tile the picker draws must be visually distinct, for any set of
// plugins anyone might install. This is the property that keeps an icon grid
// readable, and it cannot be checked by looking at one widget at a time, so
// these tests hammer the whole-set resolution pass with generated manifests.

const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const context = { console, isFinite, JSON, Math, Object, Array, String, Number, Boolean, RegExp }
vm.createContext(context)
vm.runInContext(fs.readFileSync(path.join(__dirname, "..", "Omatender.js"), "utf8"), context)

const controllerId = "io.github.salemsayed.omatender"

// ---- deterministic RNG so a failure is reproducible from the printed seed --
let seed = Number(process.env.MARKS_SEED || (Date.now() % 2147483647))
function rnd() {
  seed = (seed * 48271) % 2147483647
  return (seed - 1) / 2147483646
}
function pick(list) { return list[Math.floor(rnd() * list.length) % list.length] }
function range(n) { return Math.floor(rnd() * n) }

// ---- the invariant --------------------------------------------------------
function assertDistinct(entries, what) {
  const marks = new Map()
  for (const entry of entries) {
    const glyph = String(entry.icon || "")
    const mono = String(entry.monogram || "")
    assert.ok(glyph !== "" || mono !== "",
      `${what}: ${entry.label || entry.value} got neither a glyph nor a mark`)
    assert.ok(!(glyph !== "" && mono !== ""),
      `${what}: ${entry.label || entry.value} got both a glyph and a mark`)
    const key = glyph !== "" ? "g:" + glyph : "m:" + mono
    if (marks.has(key))
      assert.fail(`${what}: "${entry.label}" and "${marks.get(key)}" both render ${key} (seed ${seed})`)
    marks.set(key, entry.label)
  }
}

// ---- 1. the pathological cases, stated explicitly --------------------------
function marksFor(labels, categories, icons) {
  const entries = labels.map((label, i) => ({
    label: label,
    icon: (icons && icons[i])
      ? context.manifestIcon({}, { icon: icons[i] })
      : context.categoryIcon(categories ? categories[i] : "")
  }))
  context.resolveWidgetMarks(entries)
  return entries
}

// Same category everywhere: no glyph survives, every mark must still differ.
assertDistinct(marksFor(
  ["Multi-WAN", "Tailscale", "Network", "Mullvad", "NetBird", "Nebula", "netmaker"],
  new Array(7).fill("Network")), "same category")

// Names that collide on their natural initials.
assertDistinct(marksFor(
  ["OmaWarden", "OmaOneDrive", "OmaPrayers", "Omaherd", "Omarchy updates", "Omatron", "Omni"],
  new Array(7).fill("")), "colliding initials")

// Names that are identical apart from a suffix.
assertDistinct(marksFor(
  ["Clock", "Clock 2", "Clock II", "Clock (alt)", "Clock"],
  new Array(5).fill("Time")), "near-identical names")

// Degenerate labels: empty, punctuation, digits, non-Latin, very long.
assertDistinct(marksFor(
  ["", " ", "...", "1", "12", "日本語", "日本語", "ω", "x".repeat(400), "x".repeat(400)],
  new Array(10).fill("")), "degenerate labels")

// Every widget shipping the SAME explicit icon: the manifest preference loses
// to readability, and all of them fall back to distinct marks.
assertDistinct(marksFor(
  ["Alpha", "Beta", "Gamma"], null, ["U+F0493", "U+F0493", "U+F0493"]), "duplicate explicit icons")

// A single widget in a shared-glyph category keeps its glyph.
{
  const one = marksFor(["Multi-WAN"], ["Network"])
  assert.equal(one[0].icon, context.categoryIcon("Network"))
  assert.equal(one[0].monogram, "")
}

// An explicit icon beats the category table — and by taking Alpha out of the
// Network glyph, it leaves that glyph unambiguous for Beta, which keeps it.
// One author opting in therefore rescues the other plugin's icon too.
{
  const two = marksFor(["Alpha", "Beta"], ["Network", "Network"], ["U+F0493", null])
  assert.equal(two[0].icon, String.fromCodePoint(0xF0493), "explicit icon should win")
  assert.equal(two[1].icon, context.categoryIcon("Network"), "Beta's glyph is now unique")
  assertDistinct(two, "explicit icon rescues a shared category")
}

// Malformed icon metadata must never crash or leak through as a label.
for (const bad of [null, undefined, 0, false, [], {}, "folder", "U+ZZZZ", "0x0", "U+10FFFFF", "ab", "  "]) {
  const value = context.manifestIcon({}, { icon: bad })
  assert.equal(typeof value, "string")
  assert.ok(Array.from(value).length <= 1, `manifestIcon(${JSON.stringify(bad)}) leaked ${JSON.stringify(value)}`)
}

// ---- 2. generated sets ----------------------------------------------------
const CATEGORIES = ["Network", "Time", "System", "Info", "AI", "Files", "Media", "Audio",
  "Status", "Layout", "Security", "Home", "Productivity", "Wellness", "Compositor",
  "", "unknown", "NETWORK", "  time  ", "Sützelnetz"]
const WORDS = ["Oma", "Omarchy", "Net", "Sky", "Clock", "Drive", "Warden", "Herd", "Blink",
  "Tail", "Scale", "Multi", "WAN", "Cam", "Todo", "Prayer", "Agent", "Tray", "日本", "Ω", "X", "a"]

function randomLabel() {
  const style = range(6)
  if (style === 0) return ""
  if (style === 1) return pick(WORDS)
  if (style === 2) return pick(WORDS) + pick(WORDS)                       // CamelCase-ish
  if (style === 3) return pick(WORDS) + " " + pick(WORDS)
  if (style === 4) return pick(WORDS) + "-" + pick(WORDS) + " " + pick(WORDS)
  return pick(WORDS).repeat(1 + range(30))
}

let generated = 0
for (let round = 0; round < 4000; round++) {
  const count = 1 + range(60)
  const entries = []
  for (let i = 0; i < count; i++) {
    const wantsExplicit = rnd() < 0.15
    entries.push({
      label: randomLabel(),
      icon: wantsExplicit
        ? context.manifestIcon({}, { icon: pick(["U+F0493", "U+F05A9", "nonsense", "", "🎉"]) })
        : context.categoryIcon(pick(CATEGORIES))
    })
  }
  context.resolveWidgetMarks(entries)
  assertDistinct(entries, `generated round ${round}`)
  generated += count
}

// ---- 3. through the real picker entry points ------------------------------
function buildConfig(ids) {
  const sections = { left: [], center: [], right: [] }
  ids.forEach((id, i) => sections[["left", "center", "right"][i % 3]].push({ id }))
  sections.right.push({ id: controllerId, hiddenWidgets: "" })
  return { bar: { layout: sections } }
}

for (let round = 0; round < 600; round++) {
  const count = 1 + range(40)
  const ids = []
  const manifests = {}
  for (let i = 0; i < count; i++) {
    const id = "gen.plugin" + i
    ids.push(id)
    manifests[id] = {
      name: randomLabel(),
      barWidget: {
        displayName: rnd() < 0.8 ? randomLabel() : undefined,
        category: pick(CATEGORIES),
        icon: rnd() < 0.15 ? pick(["U+F0493", "bogus", "🎉", ""]) : undefined
      }
    }
  }
  const config = buildConfig(ids)
  const selected = ids.filter(() => rnd() < 0.4).join(",")

  const options = context.barWidgetOptions(config, manifests, selected)
  assertDistinct(options, `barWidgetOptions round ${round}`)

  const map = context.barMapModel(config, manifests, selected, controllerId)
  assert.ok(map.ok, "barMapModel should project a valid layout")
  assertDistinct(map.items, `barMapModel round ${round}`)

  // The map must never mutate the config it was handed.
  const before = JSON.stringify(config)
  context.barMapModel(config, manifests, selected, controllerId)
  assert.equal(JSON.stringify(config), before, "barMapModel mutated the live config")

  // Section entries and the flat list are the same objects, so marks resolved
  // on one must be visible through the other.
  for (const section of map.sections) {
    for (const item of section.items) {
      if (item.controller) continue
      const twin = map.items.find(entry => entry.id === item.id)
      assert.ok(twin, "every section tile should appear in items")
      assert.equal(twin.icon, item.icon)
      assert.equal(twin.monogram, item.monogram)
    }
  }
}

// ---- 4. degenerate layouts ------------------------------------------------
assert.equal(context.barMapModel(null, {}, "", controllerId).ok, false)
assert.equal(context.barMapModel({}, {}, "", controllerId).ok, false)
assert.equal(context.barMapModel({ bar: {} }, {}, "", controllerId).ok, false)
assert.equal(context.barMapModel({ bar: { layout: { left: [] } } }, {}, "", controllerId).ok, false)

// A bar with no controller still projects: the picker has to draw something.
{
  const orphan = { bar: { layout: { left: [{ id: "a" }], center: [], right: [] } } }
  const map = context.barMapModel(orphan, { a: { name: "A" } }, "", controllerId)
  assert.ok(map.ok)
  assert.equal(map.controllerSection, "")
  assertDistinct(map.items, "controller-less bar")
}

console.log(`mark tests passed: seed=${seed} ${generated} generated tiles`
  + `; 4000 synthetic sets; 600 picker rounds`)

// ---- 5. the remembered layout must not go stale silently ------------------
//
// Moving a widget Omatender does NOT manage leaves the packed result
// byte-identical while still invalidating the positions it would restore to.
// The service notices anyway, because the remembered origin is stored on
// Omatender's own bar entry and therefore travels inside bar.layout. These
// assertions pin that the origin actually tracks such a move.
{
  const layout = {
    left: [{ id: "keep.a" }, { id: "move.me" }, { id: "keep.b" }],
    center: [],
    right: [{ id: "packed.one" }, { id: controllerId, hiddenWidgets: "" }]
  }
  const config = { bar: { layout } }
  const selected = "packed.one"

  // Settle once, the way the service does on startup.
  context.applySelectionLayout(config, selected, controllerId)
  const entry = context.controllerEntryFor(config, controllerId)
  assert.ok(entry.omatenderLayoutOrigin, "an origin should be recorded")
  const originBefore = JSON.stringify(context.parseLayoutOrigin(entry.omatenderLayoutOrigin))
  const layoutBefore = JSON.stringify(config.bar.layout)

  // Someone moves an UNMANAGED widget by another route entirely.
  const moved = config.bar.layout.left.splice(1, 1)[0]
  config.bar.layout.center.push(moved)

  const dryRun = JSON.parse(JSON.stringify(config))
  const result = context.applySelectionLayout(dryRun, selected, controllerId)
  assert.equal(result.error, "")

  const originAfter = JSON.stringify(result.origin)
  assert.notEqual(originAfter, originBefore,
    "the origin must notice a widget that moved sections")
  assert.ok(originAfter.indexOf("move.me") !== -1, "the moved widget should still be remembered")
  assert.equal(JSON.parse(originAfter).sections.center.indexOf("move.me") !== -1, true,
    "the origin should record its new section")
  assert.equal(JSON.parse(originAfter).sections.left.indexOf("move.me"), -1,
    "the origin should forget its old section")

  // The packed layout is unchanged by that move, which is exactly why an
  // layout-only comparison would have skipped the write.
  const packedBefore = JSON.parse(layoutBefore)
  const packedAfter = dryRun.bar.layout
  // Compared as JSON: the VM context has its own Array prototype, so a
  // deepEqual across the realm boundary fails on identical contents.
  assert.equal(
    JSON.stringify(Array.from(packedAfter.right).map(e => e.id)),
    JSON.stringify(packedBefore.right.map(e => e.id)),
    "the packed section should be untouched by an unrelated move")

  // Reconciling again must change nothing, or the service would write forever.
  context.applySelectionLayout(config, selected, controllerId)
  const settled = JSON.stringify(config)
  context.applySelectionLayout(config, selected, controllerId)
  assert.equal(JSON.stringify(config), settled, "reconciliation must be idempotent")
}

// Idempotence again, over the generated bars, since a write loop would be a
// far worse bug than a stale position.
for (let round = 0; round < 300; round++) {
  const count = 1 + range(20)
  const ids = []
  for (let i = 0; i < count; i++) ids.push("loop.plugin" + i)
  const config = buildConfig(ids)
  const selected = ids.filter(() => rnd() < 0.5).join(",")
  context.applySelectionLayout(config, selected, controllerId)
  const once = JSON.stringify(config)
  context.applySelectionLayout(config, selected, controllerId)
  assert.equal(JSON.stringify(config), once, `reconciliation looped on round ${round} (seed ${seed})`)
}

console.log("layout reconciliation tests passed")

// ---- 6. dropping "pinned" must not break configs that still carry it ------
//
// Pinned was removed because its only observable difference from not managing
// a widget at all was that it stayed packed beside the mark. Anyone upgrading
// with a pinned widget in shell.json must land somewhere sensible rather than
// on an undefined mode.
{
  assert.deepEqual(Array.from(context.widgetPolicyModes), ["automatic", "manual"])

  const legacy = '{"a.widget":{"mode":"pinned","revealSeconds":20},'
    + '"b.widget":{"mode":"manual","revealSeconds":5},'
    + '"c.widget":{"mode":"nonsense","revealSeconds":9}}'

  const parsed = context.parseWidgetPolicies(legacy)
  assert.equal(parsed["a.widget"].mode, "automatic", "a pinned widget should fall back to automatic")
  assert.equal(parsed["a.widget"].revealSeconds, 20, "its duration override must survive")
  assert.equal(parsed["b.widget"].mode, "manual", "manual is untouched")
  assert.equal(parsed["c.widget"].mode, "automatic", "any unknown mode falls back")

  assert.equal(context.widgetPolicy(legacy, "a.widget").mode, "automatic")
  assert.equal(context.widgetPolicy(legacy, "a.widget").revealSeconds, 20)

  // Re-serializing drops the dead mode rather than writing it back out.
  const round = context.serializeWidgetPolicies(parsed)
  assert.ok(String(round).indexOf("pinned") === -1, "pinned must not survive a round trip")
}

console.log("policy migration tests passed")
