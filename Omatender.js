// Pure helpers kept outside the QML object so the parsing and snapshot logic
// can be exercised without starting a second desktop shell.

var controllerId = "io.github.salemsayed.omatender"

function uniqueStrings(values) {
  var out = []
  var seen = {}
  for (var i = 0; i < values.length; i++) {
    var value = String(values[i] === undefined || values[i] === null ? "" : values[i]).trim()
    if (!value || value === controllerId || seen[value]) continue
    seen[value] = true
    out.push(value)
  }
  return out
}

function parseWidgetIds(raw) {
  if (Array.isArray(raw)) return uniqueStrings(raw)
  return uniqueStrings(String(raw || "").split(/[\n,]+/))
}

function barEntryId(entry) {
  if (typeof entry === "string") return String(entry)
  return entry && entry.id !== undefined ? String(entry.id) : ""
}

function barWidgetOptions(shellConfig, manifests, selectedIds) {
  var result = []
  var seen = {}
  var config = shellConfig || {}
  var bar = config.bar || {}
  var layout = bar.layout || {}
  var registry = manifests || {}
  var selected = parseWidgetIds(selectedIds)
  var sections = ["left", "center", "right"]
  var occurrenceCounts = {}
  for (var countSectionIndex = 0; countSectionIndex < sections.length; countSectionIndex++) {
    var countEntries = Array.isArray(layout[sections[countSectionIndex]])
      ? layout[sections[countSectionIndex]] : []
    for (var countIndex = 0; countIndex < countEntries.length; countIndex++) {
      var countId = barEntryId(countEntries[countIndex])
      if (countId) occurrenceCounts[countId] = Number(occurrenceCounts[countId] || 0) + 1
    }
  }
  var controller = null
  for (var controllerSectionIndex = 0; controllerSectionIndex < sections.length; controllerSectionIndex++) {
    var controllerSection = sections[controllerSectionIndex]
    var controllerEntries = Array.isArray(layout[controllerSection]) ? layout[controllerSection] : []
    for (var controllerIndex = 0; controllerIndex < controllerEntries.length; controllerIndex++) {
      if (barEntryId(controllerEntries[controllerIndex]) === controllerId) {
        controller = {
          section: controllerSection,
          entry: controllerEntries[controllerIndex]
        }
        break
      }
    }
    if (controller) break
  }
  var origin = controller ? parseLayoutOrigin(controller.entry.omatenderLayoutOrigin) : null

  function add(id, section, missing) {
    id = String(id || "")
    if (!id || id === controllerId || seen[id]) return
    seen[id] = true
    var manifest = registry[id] || {}
    var widget = manifest.barWidget || {}
    var label = String(widget.displayName || manifest.name || id)
    var original = origin ? originLocation(origin, id) : null
    var homeSection = original ? original.section : section
    var sectionLabel = homeSection ? homeSection.charAt(0).toUpperCase() + homeSection.slice(1) : ""
    var duplicateCount = Number(occurrenceCounts[id] || 0)
    var duplicate = duplicateCount > 1
    var behavior = duplicate
      ? "Multiple instances are not supported"
      : (controller && homeSection === controller.section
        ? "Groups beside Omatender"
        : (homeSection ? "Reveals in place — " + sectionLabel : "Not currently on the bar"))
    var category = String(widget.category || manifest.category || "")
    result.push({
      value: id,
      label: label,
      description: missing ? "Not currently on the bar" : behavior + " · " + id,
      section: homeSection,
      sectionLabel: sectionLabel,
      behavior: behavior,
      local: !!controller && homeSection === controller.section,
      category: category,
      icon: manifestIcon(manifest, widget) || categoryIcon(category),
      monogram: "",
      duplicate: duplicate,
      duplicateCount: duplicateCount,
      missing: missing === true
    })
  }

  for (var s = 0; s < sections.length; s++) {
    var section = sections[s]
    var entries = Array.isArray(layout[section]) ? layout[section] : []
    for (var i = 0; i < entries.length; i++) add(barEntryId(entries[i]), section, false)
  }
  // Keep an already selected widget editable even if it was temporarily
  // removed from the bar after Omatender was configured.
  for (var j = 0; j < selected.length; j++) add(selected[j], "", true)
  return resolveWidgetMarks(result)
}

// A plugin may name its own mark in the manifest; that always beats the
// category table, and is the only way an author can guarantee a distinct tile
// once several plugins share a category. Accepts a single glyph or codepoint.
function manifestIcon(manifest, widget) {
  var raw = (widget && widget.icon) || (manifest && manifest.icon) || ""
  var value = String(raw).trim()
  if (!value) return ""
  var codepoint = value.match(/^(?:U\+|0x|\\u\{?)([0-9A-Fa-f]{2,6})\}?$/)
  if (codepoint) {
    var number = parseInt(codepoint[1], 16)
    if (isFinite(number) && number > 0x20 && number <= 0x10FFFF)
      return String.fromCodePoint(number)
    return ""
  }
  // A label, a word, or an emoji sequence is not a bar glyph — take one char.
  return Array.from(value).length === 1 ? value : ""
}

// Nerd Font (Material Design) glyph for a manifest category, so the picker can
// give every bar widget a recognizable mark without per-plugin icon metadata.
// Returns "" for a category with no distinct glyph — callers fall back to a
// monogram, because four widgets sharing one generic box is worse than four
// widgets showing S, T, B and W.
function categoryIcon(category) {
  switch (String(category || "").toLowerCase()) {
    case "network": return "\u{F05A9}"
    case "audio": return "\u{F057E}"
    case "media": return "\u{F075A}"
    case "time": return "\u{F0954}"
    case "system": return "\u{F0493}"
    case "status": return "\u{F02FC}"
    case "info": return "\u{F02FD}"
    case "ai": return "\u{F06A9}"
    case "files": return "\u{F024B}"
    case "layout": return "\u{F0570}"
    case "compositor": return "\u{F05AF}"
    case "productivity": return "\u{F0139}"
    case "security": return "\u{F033E}"
    case "home": return "\u{F02DC}"
    case "power": return "\u{F0425}"
    case "display": return "\u{F0379}"
    case "bluetooth": return "\u{F00AF}"
    case "weather": return "\u{F0590}"
    case "input": return "\u{F030C}"
    default: return ""
  }
}

// Split a display name the way a reader would: on spaces, punctuation, and
// camelCase humps, so "OmaOneDrive" yields Oma/One/Drive rather than one blob.
function labelWords(label) {
  var spaced = String(label || "")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/([A-Z]+)([A-Z][a-z])/g, "$1 $2")
    .replace(/[^A-Za-z0-9]+/g, " ")
  var words = spaced.split(/\s+/)
  var out = []
  for (var i = 0; i < words.length; i++) if (words[i]) out.push(words[i])
  return out
}

// Two-letter marks a widget could wear, best first. Anything that reaches this
// has no usable glyph, so the marks carry the whole burden of telling two
// widgets apart — hence a ranked list rather than one answer, so a collision
// can be resolved by moving down it instead of by giving up.
function monogramCandidates(label) {
  var words = labelWords(label)
  var out = []
  var seen = {}

  function offer(value) {
    var mark = String(value || "").toUpperCase()
    if (mark.length < 1 || seen[mark]) return
    seen[mark] = true
    out.push(mark)
  }

  if (words.length >= 2) {
    offer(words[0].charAt(0) + words[1].charAt(0))
    offer(words[0].charAt(0) + words[words.length - 1].charAt(0))
    for (var w = 2; w < words.length; w++) offer(words[0].charAt(0) + words[w].charAt(0))
  }
  var first = words.length > 0 ? words[0] : String(label || "")
  for (var i = 1; i < first.length && out.length < 12; i++)
    offer(first.charAt(0) + first.charAt(i))
  offer(first.charAt(0))
  offer("?")
  return out
}

function widgetMonogram(label) {
  var candidates = monogramCandidates(label)
  return candidates.length > 0 ? candidates[0] : "?"
}

// Decide the final mark for every widget in one pass, because uniqueness is a
// property of the set and not of any single widget.
//
// A category glyph is only worth showing while it is unambiguous: install two
// Network plugins and both would draw the same antenna, which is precisely the
// state that makes an icon grid unreadable. So any glyph claimed by more than
// one widget is withdrawn from all of them, and those widgets fall back to
// initials — which are then themselves deduplicated, since "OmaWarden" and
// "OmaOneDrive" would otherwise both land on "O".
//
// Entries are mutated in place and must expose `label`, `icon` (a preferred
// glyph, may be empty) and get back `icon` plus `monogram`.
function resolveWidgetMarks(entries) {
  var list = entries || []
  var glyphUse = {}
  var i

  for (i = 0; i < list.length; i++) {
    var glyph = String(list[i].icon || "")
    if (glyph) glyphUse[glyph] = Number(glyphUse[glyph] || 0) + 1
  }

  var takenMarks = {}
  var needsMark = []
  for (i = 0; i < list.length; i++) {
    var entry = list[i]
    var wanted = String(entry.icon || "")
    if (wanted && Number(glyphUse[wanted] || 0) === 1) {
      entry.monogram = ""
      continue
    }
    entry.icon = ""
    needsMark.push(entry)
  }

  for (i = 0; i < needsMark.length; i++) {
    var candidates = monogramCandidates(needsMark[i].label)
    var chosen = ""
    for (var c = 0; c < candidates.length; c++) {
      if (takenMarks[candidates[c]]) continue
      chosen = candidates[c]
      break
    }
    // Every candidate taken: append digits until something is free, so the
    // function still terminates with distinct marks on a pathological bar.
    if (!chosen) {
      var base = candidates.length > 0 ? candidates[0].charAt(0) : "?"
      for (var n = 2; n < 100; n++) {
        if (takenMarks[base + n]) continue
        chosen = base + n
        break
      }
    }
    if (!chosen) chosen = "?"
    takenMarks[chosen] = true
    needsMark[i].monogram = chosen
  }
  return list
}

// Human-friendly "12s ago" / "3m ago" label for picker diagnostics.
function relativeTime(timestamp, now) {
  var delta = Math.max(0, Math.round((Number(now || 0) - Number(timestamp || 0)) / 1000))
  if (delta < 5) return "just now"
  if (delta < 60) return delta + "s ago"
  if (delta < 3600) return Math.round(delta / 60) + "m ago"
  return Math.round(delta / 3600) + "h ago"
}

function toggleWidgetId(values, widgetId) {
  var current = parseWidgetIds(values)
  var id = String(widgetId || "")
  if (!id || id === controllerId) return current
  var index = current.indexOf(id)
  if (index === -1) current.push(id)
  else current.splice(index, 1)
  return current
}

function layoutSections(config) {
  var bar = config && config.bar ? config.bar : null
  var layout = bar && bar.layout ? bar.layout : null
  if (!layout) return null
  var sections = ["left", "center", "right"]
  for (var i = 0; i < sections.length; i++)
    if (!Array.isArray(layout[sections[i]])) return null
  return layout
}

function layoutEntryCounts(layout) {
  var counts = {}
  var sections = ["left", "center", "right"]
  for (var s = 0; s < sections.length; s++) {
    var entries = layout && Array.isArray(layout[sections[s]]) ? layout[sections[s]] : []
    for (var i = 0; i < entries.length; i++) {
      var id = barEntryId(entries[i])
      if (id) counts[id] = Number(counts[id] || 0) + 1
    }
  }
  return counts
}

function captureLayoutOrigin(layout) {
  var origin = { version: 1, sections: { left: [], center: [], right: [] } }
  var sections = ["left", "center", "right"]
  for (var s = 0; s < sections.length; s++) {
    var section = sections[s]
    for (var i = 0; i < layout[section].length; i++) {
      var id = barEntryId(layout[section][i])
      if (id) origin.sections[section].push(id)
    }
  }
  return origin
}

function parseLayoutOrigin(raw) {
  var value = raw
  if (typeof value === "string" && value.trim() !== "") {
    try { value = JSON.parse(value) } catch (error) { return null }
  }
  if (!value || typeof value !== "object" || !value.sections) return null
  var sections = ["left", "center", "right"]
  var normalized = { version: 1, sections: { left: [], center: [], right: [] } }
  for (var s = 0; s < sections.length; s++) {
    var section = sections[s]
    if (!Array.isArray(value.sections[section])) return null
    for (var i = 0; i < value.sections[section].length; i++) {
      var id = String(value.sections[section][i] || "")
      if (id) normalized.sections[section].push(id)
    }
  }
  return normalized
}

function originLocation(origin, widgetId) {
  var sections = ["left", "center", "right"]
  for (var s = 0; s < sections.length; s++) {
    var order = origin.sections[sections[s]]
    var index = order.indexOf(widgetId)
    if (index !== -1) return { section: sections[s], index: index }
  }
  return null
}

function currentLocation(layout, widgetId) {
  var sections = ["left", "center", "right"]
  for (var s = 0; s < sections.length; s++) {
    var entries = layout[sections[s]]
    for (var i = 0; i < entries.length; i++)
      if (barEntryId(entries[i]) === widgetId) return { section: sections[s], index: i }
  }
  return null
}

function insertNewOriginId(origin, layout, widgetId) {
  if (originLocation(origin, widgetId)) return
  var location = currentLocation(layout, widgetId)
  if (!location) return
  var section = location.section
  var current = layout[section]
  var order = origin.sections[section]

  for (var after = location.index + 1; after < current.length; after++) {
    var successor = barEntryId(current[after])
    var successorIndex = order.indexOf(successor)
    if (successorIndex !== -1) {
      order.splice(successorIndex, 0, widgetId)
      return
    }
  }
  for (var before = location.index - 1; before >= 0; before--) {
    var predecessor = barEntryId(current[before])
    var predecessorIndex = order.indexOf(predecessor)
    if (predecessorIndex !== -1) {
      order.splice(predecessorIndex + 1, 0, widgetId)
      return
    }
  }
  order.push(widgetId)
}

function indexOfEntry(entries, widgetId) {
  for (var i = 0; i < entries.length; i++)
    if (barEntryId(entries[i]) === widgetId) return i
  return -1
}

function insertRestoredEntries(layout, origin, widgetId, entries, stillSelected) {
  var location = originLocation(origin, widgetId)
  if (!location || !entries || entries.length === 0) return
  var target = layout[location.section]
  var order = origin.sections[location.section]
  var insertAt = -1

  // Prefer the nearest surviving successor from the original order. Managed
  // successors are currently packed beside Omatender, so skip them until they
  // too are deselected. This makes arbitrary deselection order converge back
  // to the exact original sequence.
  for (var next = location.index + 1; next < order.length; next++) {
    var successor = order[next]
    if (stillSelected[successor]) continue
    var successorIndex = indexOfEntry(target, successor)
    if (successorIndex !== -1) { insertAt = successorIndex; break }
  }
  if (insertAt === -1) {
    for (var previous = location.index - 1; previous >= 0; previous--) {
      var predecessor = order[previous]
      if (stillSelected[predecessor]) continue
      var predecessorIndex = indexOfEntry(target, predecessor)
      if (predecessorIndex !== -1) { insertAt = predecessorIndex + 1; break }
    }
  }
  if (insertAt === -1) insertAt = Math.min(location.index, target.length)
  for (var i = 0; i < entries.length; i++) target.splice(insertAt + i, 0, entries[i])
}

function insertOriginIdByReference(order, oldOrder, widgetId) {
  var oldIndex = oldOrder.indexOf(widgetId)
  if (oldIndex === -1) { order.push(widgetId); return }
  var successorIndex = -1
  var successorDistance = 1000000
  for (var next = oldIndex + 1; next < oldOrder.length; next++) {
    successorIndex = order.indexOf(oldOrder[next])
    if (successorIndex !== -1) {
      successorDistance = next - oldIndex
      break
    }
  }
  var predecessorIndex = -1
  var predecessorDistance = 1000000
  for (var previous = oldIndex - 1; previous >= 0; previous--) {
    predecessorIndex = order.indexOf(oldOrder[previous])
    if (predecessorIndex !== -1) {
      predecessorDistance = oldIndex - previous
      break
    }
  }
  if (successorIndex !== -1 && successorDistance < predecessorDistance)
    order.splice(successorIndex, 0, widgetId)
  else if (predecessorIndex !== -1)
    order.splice(predecessorIndex + 1, 0, widgetId)
  else order.push(widgetId)
}

// Refresh the remembered positions of ordinary and remote widgets from the
// live layout while preserving the original anchors of locally packed widgets.
// This makes bar reordering safe while Omatender is active.
function reconcileLayoutOrigin(origin, layout, packedIds) {
  var sections = ["left", "center", "right"]
  var packed = packedIds || {}
  var next = { version: 1, sections: { left: [], center: [], right: [] } }
  for (var s = 0; s < sections.length; s++) {
    var section = sections[s]
    var entries = layout[section]
    for (var i = 0; i < entries.length; i++) {
      var id = barEntryId(entries[i])
      if (id && !packed[id]) next.sections[section].push(id)
    }
  }
  for (var oldSectionIndex = 0; oldSectionIndex < sections.length; oldSectionIndex++) {
    var oldSection = sections[oldSectionIndex]
    var oldOrder = origin.sections[oldSection]
    for (var oldIndex = 0; oldIndex < oldOrder.length; oldIndex++) {
      var oldId = oldOrder[oldIndex]
      if (packed[oldId])
        insertOriginIdByReference(next.sections[oldSection], oldOrder, oldId)
    }
  }
  return next
}

function selectionPlacements(config, selectedIds, pluginId) {
  var id = String(pluginId || controllerId)
  var selected = parseWidgetIds(selectedIds)
  var layout = layoutSections(config)
  var result = {}
  if (!layout) return result
  var controller = currentLocation(layout, id)
  if (!controller) return result
  var controllerEntry = layout[controller.section][controller.index]
  var origin = parseLayoutOrigin(controllerEntry && controllerEntry.omatenderLayoutOrigin)
  for (var i = 0; i < selected.length; i++) {
    var location = origin ? originLocation(origin, selected[i]) : currentLocation(layout, selected[i])
    var section = location ? location.section : ""
    result[selected[i]] = {
      section: section,
      local: section === controller.section,
      behavior: section === controller.section ? "grouped" : "in-place"
    }
  }
  return result
}

// The picker's bar map draws the bar the way it will look once the current
// draft is applied, so the map has to agree with applySelectionLayout exactly.
// Rather than reimplement the packing rules and let the two drift, run the
// real arrangement against a throwaway copy of the config and read the result.
// The bar is a dozen entries, so the clone costs nothing.
function barMapModel(shellConfig, manifests, selectedIds, pluginId) {
  var id = String(pluginId || controllerId)
  var selected = parseWidgetIds(selectedIds)
  var registry = manifests || {}
  var sections = ["left", "center", "right"]
  var empty = {
    ok: false, controllerSection: "", pocketCount: 0, looseCount: 0,
    remoteCount: 0, sections: [], items: []
  }

  var clone = null
  try { clone = JSON.parse(JSON.stringify(shellConfig || {})) }
  catch (error) { return empty }
  if (!layoutSections(clone)) return empty

  // A failed projection (controller off the bar, duplicate ids) still draws a
  // useful map — it just shows the live layout instead of the projected one.
  applySelectionLayout(clone, selected, id)
  var layout = clone.bar.layout

  var selectedSet = {}
  for (var s = 0; s < selected.length; s++) selectedSet[selected[s]] = true

  var controllerSection = ""
  for (var c = 0; c < sections.length; c++)
    if (indexOfEntry(layout[sections[c]], id) !== -1) controllerSection = sections[c]

  var result = []
  var flat = []
  var seenFlat = {}
  var pocketCount = 0
  var looseCount = 0
  var remoteCount = 0

  for (var sectionIndex = 0; sectionIndex < sections.length; sectionIndex++) {
    var section = sections[sectionIndex]
    var entries = layout[section]
    var items = []
    for (var entryIndex = 0; entryIndex < entries.length; entryIndex++) {
      var entryId = barEntryId(entries[entryIndex])
      if (!entryId) continue
      var isController = entryId === id
      var manifest = registry[entryId] || {}
      var widget = manifest.barWidget || {}
      var managed = selectedSet[entryId] === true
      // Packing only ever moves widgets that started in the controller's own
      // section; a managed widget from elsewhere stays where it is and reveals
      // in place, so the map must draw it there rather than in the pocket.
      var pocketed = managed && section === controllerSection
      var item = {
        id: entryId,
        label: isController ? "Omatender" : String(widget.displayName || manifest.name || entryId),
        icon: isController
          ? ""
          : (manifestIcon(manifest, widget)
            || categoryIcon(String(widget.category || manifest.category || ""))),
        monogram: "",
        section: section,
        managed: managed,
        pocketed: pocketed,
        remote: managed && !pocketed,
        controller: isController,
        missing: false
      }
      if (isController) { /* the mark is not a tile */ }
      else if (pocketed) pocketCount++
      else if (managed) remoteCount++
      else looseCount++
      items.push(item)
      // A duplicated id occupies two slots but is one plugin, and Omatender
      // refuses to manage it either way. The picker therefore draws it once,
      // marked unavailable — two tiles bearing the same name and different
      // marks would suggest they could be handled separately.
      if (!isController && !seenFlat[entryId]) {
        seenFlat[entryId] = true
        flat.push(item)
      }
    }
    result.push({
      key: section,
      label: section.charAt(0).toUpperCase() + section.slice(1),
      items: items
    })
  }

  // Selected ids that are no longer on the bar have nowhere to sit on the map,
  // but they still need a row in the pocket list so they can be released.
  for (var missingIndex = 0; missingIndex < selected.length; missingIndex++) {
    var missingId = selected[missingIndex]
    var found = false
    for (var f = 0; f < flat.length; f++) if (flat[f].id === missingId) found = true
    if (found) continue
    var missingManifest = registry[missingId] || {}
    var missingWidget = missingManifest.barWidget || {}
    flat.push({
      id: missingId,
      label: String(missingWidget.displayName || missingManifest.name || missingId),
      icon: manifestIcon(missingManifest, missingWidget)
        || categoryIcon(String(missingWidget.category || missingManifest.category || "")),
      monogram: "",
      section: "", managed: true, pocketed: false, remote: false,
      controller: false, missing: true
    })
  }

  // One resolution pass over every tile the picker will draw. Section entries
  // and `flat` hold the same objects, so this settles both.
  resolveWidgetMarks(flat)

  return {
    ok: true,
    controllerSection: controllerSection,
    pocketCount: pocketCount,
    looseCount: looseCount,
    remoteCount: remoteCount,
    sections: result,
    items: flat
  }
}

// Two reveal policies, because those are the only two things a *reveal* policy
// can say: react to the widget's own status, or wait to be asked. "Pinned"
// used to live here and meant "never hide" — which is not a reveal policy at
// all, it is opting out of the feature. Its only observable difference from
// simply not managing the widget was that it stayed packed beside the mark,
// and you can get that by parking the widget next to Omatender and leaving it
// alone. A mode nobody could distinguish from "don't manage it" was worse than
// no mode. Unknown values in old configs fall back to automatic.
var widgetPolicyModes = ["automatic", "manual"]
var interactionModes = ["Hover + click", "Hover only", "Click only", "Disabled"]

function parseWidgetPolicies(raw) {
  var value = raw
  if (typeof value === "string") {
    if (!value.trim()) return {}
    try { value = JSON.parse(value) } catch (error) { return {} }
  }
  if (!value || typeof value !== "object" || Array.isArray(value)) return {}
  var result = {}
  for (var id in value) {
    if (!id || id === controllerId || !value[id] || typeof value[id] !== "object") continue
    var mode = String(value[id].mode || "automatic")
    if (widgetPolicyModes.indexOf(mode) === -1) mode = "automatic"
    result[id] = {
      mode: mode,
      revealSeconds: boundedInteger(value[id].revealSeconds, 0, 0, 300)
    }
  }
  return result
}

function widgetPolicy(policies, widgetId) {
  var parsed = parseWidgetPolicies(policies)
  var policy = parsed[String(widgetId || "")] || {}
  return {
    mode: widgetPolicyModes.indexOf(String(policy.mode || "")) !== -1
      ? String(policy.mode) : "automatic",
    revealSeconds: boundedInteger(policy.revealSeconds, 0, 0, 300)
  }
}

function updateWidgetPolicy(policies, widgetId, changes) {
  var next = parseWidgetPolicies(policies)
  var id = String(widgetId || "")
  if (!id || id === controllerId) return next
  var current = widgetPolicy(next, id)
  var update = changes || {}
  if (update.mode !== undefined) current.mode = String(update.mode)
  if (widgetPolicyModes.indexOf(current.mode) === -1) current.mode = "automatic"
  if (update.revealSeconds !== undefined)
    current.revealSeconds = boundedInteger(update.revealSeconds, 0, 0, 300)
  next[id] = current
  return next
}

function serializeWidgetPolicies(policies) {
  return JSON.stringify(parseWidgetPolicies(policies))
}

// Classify a completed native bar drag. The source slot clears the bar's drag
// state before it writes the native reorder, so BarWidget captures these plain
// values and asks the service to perform the semantic change on the next event
// turn. Dropping an unmanaged widget on Omatender enrolls it; moving a managed
// widget to any other valid bar target releases it at the new position.
function barDropAction(wasSelected, overController, hasBarTarget, targetSelected) {
  if (overController && !wasSelected) return "manage"
  // A drop onto another managed widget stays within the managed group. This
  // avoids treating an in-group reorder gesture as a request to release it.
  if (!overController && wasSelected && hasBarTarget && !targetSelected) return "unmanage"
  return ""
}

function pointInsideRect(x, y, left, top, width, height, padding) {
  var pad = Math.max(0, Number(padding || 0))
  var px = Number(x)
  var py = Number(y)
  var rx = Number(left)
  var ry = Number(top)
  var rw = Math.max(0, Number(width))
  var rh = Math.max(0, Number(height))
  if (!isFinite(px) || !isFinite(py) || !isFinite(rx) || !isFinite(ry)
      || !isFinite(rw) || !isFinite(rh)) return false
  return px >= rx - pad && px <= rx + rw + pad
    && py >= ry - pad && py <= ry + rh + pad
}

function controllerEntryFor(config, pluginId) {
  var layout = layoutSections(config)
  var id = String(pluginId || controllerId)
  var location = layout ? currentLocation(layout, id) : null
  if (!location) return null
  var entry = layout[location.section][location.index]
  return entry && typeof entry === "object" ? entry : null
}

// Put the native-dragged entry back at the location captured before the bar
// performed its own adjacent-slot reorder. applySelectionLayout can then pack
// it beside Omatender while retaining the true home used on later deselection.
function restoreDraggedLocation(layout, widgetId, capturedOrigin) {
  var origin = parseLayoutOrigin(capturedOrigin)
  var id = String(widgetId || "")
  if (!layout || !origin || !originLocation(origin, id)) return false
  var location = currentLocation(layout, id)
  if (!location) return false
  var entries = layout[location.section].splice(location.index, 1)
  insertRestoredEntries(layout, origin, id, entries, {})
  return true
}

// Rebase one id in the remembered layout to its live post-drag position. This
// is the key to drag-away: normal deselection restores an old home, whereas a
// deliberate bar drop establishes a new home and must remain exactly there.
function originWithCurrentLocation(originValue, layout, widgetId) {
  var origin = parseLayoutOrigin(originValue)
  if (!origin) origin = captureLayoutOrigin(layout)
  var id = String(widgetId || "")
  var sections = ["left", "center", "right"]
  for (var s = 0; s < sections.length; s++) {
    var order = origin.sections[sections[s]]
    var filtered = []
    for (var i = 0; i < order.length; i++) if (order[i] !== id) filtered.push(order[i])
    origin.sections[sections[s]] = filtered
  }
  insertNewOriginId(origin, layout, id)
  return origin
}

function manageDroppedWidget(config, widgetId, capturedOrigin, pluginId) {
  var id = String(widgetId || "")
  var controller = String(pluginId || controllerId)
  var layout = layoutSections(config)
  var controllerEntry = controllerEntryFor(config, controller)
  if (!layout) return { error: "Bar layout is unavailable", changed: false }
  if (!controllerEntry) return { error: "Omatender settings are unavailable", changed: false }
  if (!id || id === controller) return { error: "That widget cannot be managed", changed: false }
  var selected = parseWidgetIds(controllerEntry.hiddenWidgets)
  if (selected.indexOf(id) !== -1) return { error: "", changed: false, action: "manage" }
  if (!currentLocation(layout, id)) return { error: "The dropped widget is no longer on the bar", changed: false }
  if (Number(layoutEntryCounts(layout)[id] || 0) > 1)
    return { error: "Cannot manage multiple instances of " + id, changed: false }

  restoreDraggedLocation(layout, id, capturedOrigin)
  selected.push(id)
  var result = applySelectionLayout(config, selected, controller)
  result.changed = !result.error
  result.action = "manage"
  result.widgetId = id
  return result
}

function unmanageDroppedWidget(config, widgetId, pluginId) {
  var id = String(widgetId || "")
  var controller = String(pluginId || controllerId)
  var layout = layoutSections(config)
  var controllerEntry = controllerEntryFor(config, controller)
  if (!layout) return { error: "Bar layout is unavailable", changed: false }
  if (!controllerEntry) return { error: "Omatender settings are unavailable", changed: false }
  var selected = parseWidgetIds(controllerEntry.hiddenWidgets)
  if (selected.indexOf(id) === -1) return { error: "", changed: false, action: "unmanage" }
  if (!currentLocation(layout, id))
    return { error: "The dragged widget is no longer on the bar", changed: false }

  controllerEntry.omatenderLayoutOrigin = originWithCurrentLocation(
    controllerEntry.omatenderLayoutOrigin, layout, id
  )
  var next = []
  for (var i = 0; i < selected.length; i++) if (selected[i] !== id) next.push(selected[i])
  var result = applySelectionLayout(config, next, controller)
  result.changed = !result.error
  result.action = "unmanage"
  result.widgetId = id
  return result
}

// Mutates one cloned shell config in a single persistence transaction.
// Selected widgets in Omatender's own section are real bar slots grouped
// immediately before it, so their actions and anchored panels keep working.
// Selected widgets from other sections remain in their original section and
// reveal in place. `omatenderLayoutOrigin` records only ordering, while the
// live entry objects retain every setting.
function applySelectionLayout(config, newSelection, pluginId) {
  var id = String(pluginId || controllerId)
  var layout = layoutSections(config)
  if (!layout) return { error: "Bar layout is unavailable" }
  var controller = currentLocation(layout, id)
  if (!controller) return { error: "Omatender is not on the bar" }
  var controllerEntry = layout[controller.section][controller.index]
  if (!controllerEntry || typeof controllerEntry !== "object")
    return { error: "Omatender's bar entry cannot store settings" }

  var oldSelection = parseWidgetIds(controllerEntry.hiddenWidgets)
  var selected = parseWidgetIds(newSelection)
  var occurrenceCounts = layoutEntryCounts(layout)
  for (var duplicateIndex = 0; duplicateIndex < selected.length; duplicateIndex++) {
    if (Number(occurrenceCounts[selected[duplicateIndex]] || 0) > 1) {
      return {
        error: "Cannot manage multiple instances of " + selected[duplicateIndex]
          + "; keep this widget unmanaged or leave only one instance on the bar"
      }
    }
  }
  var origin = parseLayoutOrigin(controllerEntry.omatenderLayoutOrigin)
  if (!origin && selected.length > 0) origin = captureLayoutOrigin(layout)
  if (!origin) origin = captureLayoutOrigin(layout)

  var previouslyPacked = {}
  for (var oldPackedIndex = 0; oldPackedIndex < oldSelection.length; oldPackedIndex++) {
    var oldPackedLocation = originLocation(origin, oldSelection[oldPackedIndex])
    if (oldPackedLocation && oldPackedLocation.section === controller.section)
      previouslyPacked[oldSelection[oldPackedIndex]] = true
  }
  origin = reconcileLayoutOrigin(origin, layout, previouslyPacked)

  for (var addIndex = 0; addIndex < selected.length; addIndex++)
    insertNewOriginId(origin, layout, selected[addIndex])

  var selectedSet = {}
  var packedSet = {}
  var affectedSet = {}
  var held = {}
  for (var s = 0; s < selected.length; s++) {
    selectedSet[selected[s]] = true
    affectedSet[selected[s]] = true
    var selectedOrigin = originLocation(origin, selected[s])
    if (selectedOrigin && selectedOrigin.section === controller.section)
      packedSet[selected[s]] = true
  }
  // A duplicate id may have been entered through the advanced text setting.
  // It was never safely rearrangeable, so deselection must only remove it from
  // Omatender's settings and leave every live layout entry exactly in place.
  for (var o = 0; o < oldSelection.length; o++) {
    if (Number(occurrenceCounts[oldSelection[o]] || 0) <= 1)
      affectedSet[oldSelection[o]] = true
  }

  var sections = ["left", "center", "right"]
  for (var sectionIndex = 0; sectionIndex < sections.length; sectionIndex++) {
    var section = sections[sectionIndex]
    var remaining = []
    var entries = layout[section]
    for (var entryIndex = 0; entryIndex < entries.length; entryIndex++) {
      var entry = entries[entryIndex]
      var entryId = barEntryId(entry)
      if (affectedSet[entryId]) {
        if (!held[entryId]) held[entryId] = []
        held[entryId].push(entry)
      } else remaining.push(entry)
    }
    layout[section] = remaining
  }

  // Restore deselected widgets and selected widgets from other sections in
  // original order. Only widgets originating in Omatender's section remain
  // held for packing beside the controller.
  for (var restoreSectionIndex = 0; restoreSectionIndex < sections.length; restoreSectionIndex++) {
    var restoreSection = sections[restoreSectionIndex]
    var restoreOrder = origin.sections[restoreSection]
    for (var restoreIndex = 0; restoreIndex < restoreOrder.length; restoreIndex++) {
      var restoreId = restoreOrder[restoreIndex]
      var wasSelected = oldSelection.indexOf(restoreId) !== -1
      var restoreDeselected = wasSelected && !selectedSet[restoreId]
      var restoreRemoteSelected = selectedSet[restoreId] && !packedSet[restoreId]
      if (!restoreDeselected && !restoreRemoteSelected) continue
      insertRestoredEntries(layout, origin, restoreId, held[restoreId] || [], packedSet)
      delete held[restoreId]
    }
  }

  controller = currentLocation(layout, id)
  if (!controller) return { error: "Omatender disappeared while arranging widgets" }
  var controllerSection = layout[controller.section]
  var controllerIndex = controller.index
  var packOrder = []
  var packed = {}
  for (var packSectionIndex = 0; packSectionIndex < sections.length; packSectionIndex++) {
    var originOrder = origin.sections[sections[packSectionIndex]]
    for (var originIndex = 0; originIndex < originOrder.length; originIndex++) {
      var originId = originOrder[originIndex]
      if (packedSet[originId] && !packed[originId]) {
        packOrder.push(originId)
        packed[originId] = true
      }
    }
  }
  for (var selectedIndex = 0; selectedIndex < selected.length; selectedIndex++) {
    var selectedId = selected[selectedIndex]
    if (packedSet[selectedId] && !packed[selectedId]) {
      packOrder.push(selectedId)
      packed[selectedId] = true
    }
  }
  for (var packIndex = 0; packIndex < packOrder.length; packIndex++) {
    var packEntries = held[packOrder[packIndex]] || []
    for (var heldIndex = 0; heldIndex < packEntries.length; heldIndex++)
      controllerSection.splice(controllerIndex++, 0, packEntries[heldIndex])
  }

  controllerEntry.hiddenWidgets = selected.join(",")
  if (selected.length > 0) controllerEntry.omatenderLayoutOrigin = origin
  else delete controllerEntry.omatenderLayoutOrigin
  return { error: "", selectedIds: selected, origin: origin }
}

// Writes inline controller settings (policies, reveal duration, interaction
// mode) onto Omatender's own layout entry inside the same config transaction.
function setControllerSettings(config, values, pluginId) {
  var layout = layoutSections(config)
  var id = String(pluginId || controllerId)
  var location = layout ? currentLocation(layout, id) : null
  if (!location) return { error: "Omatender is not on the bar" }
  var entry = layout[location.section][location.index]
  if (!entry || typeof entry !== "object") return { error: "Omatender settings are unavailable" }
  var update = values || {}
  if (update.widgetPolicies !== undefined)
    entry.widgetPolicies = serializeWidgetPolicies(update.widgetPolicies)
  if (update.revealSeconds !== undefined)
    entry.revealSeconds = boundedInteger(update.revealSeconds, 8, 1, 300)
  if (update.interactionMode !== undefined) {
    var mode = String(update.interactionMode || "")
    entry.interactionMode = interactionModes.indexOf(mode) !== -1 ? mode : "Hover + click"
  }
  return { error: "" }
}

function setControllerPolicies(config, policies, pluginId) {
  return setControllerSettings(config, { widgetPolicies: policies }, pluginId)
}

function restoreAndRemove(config, pluginId) {
  var id = String(pluginId || controllerId)
  var restored = applySelectionLayout(config, [], id)
  if (restored.error) return restored
  var layout = layoutSections(config)
  var location = currentLocation(layout, id)
  if (!location) return { error: "Omatender is not on the bar" }
  layout[location.section].splice(location.index, 1)
  return { error: "", restored: true }
}

// Syntax: widget.id=property|nested.property;other.id=property
function parseWatchRules(raw) {
  var result = {}
  var rules = String(raw || "").split(/[;\n]+/)
  for (var i = 0; i < rules.length; i++) {
    var rule = rules[i].trim()
    if (!rule) continue
    var equals = rule.indexOf("=")
    if (equals < 1) continue
    var id = rule.slice(0, equals).trim()
    if (!id || id === controllerId) continue
    var paths = uniqueStrings(rule.slice(equals + 1).split("|"))
    if (paths.length > 0) result[id] = paths
  }
  return result
}

function boundedInteger(value, fallback, minimum, maximum) {
  var number = Number(value)
  if (!isFinite(number)) number = fallback
  number = Math.round(number)
  return Math.max(minimum, Math.min(maximum, number))
}

function boolValue(value, fallback) {
  if (value === true || value === false) return value
  if (value === "true" || value === 1 || value === "1") return true
  if (value === "false" || value === 0 || value === "0") return false
  return fallback
}

function safePath(object, path) {
  var current = object
  var parts = String(path || "").split(".")
  for (var i = 0; i < parts.length; i++) {
    if (!parts[i] || current === undefined || current === null)
      return { found: false, value: undefined }
    try {
      current = current[parts[i]]
    } catch (error) {
      return { found: false, value: undefined }
    }
  }
  return { found: current !== undefined, value: current }
}

function primitive(value) {
  var kind = typeof value
  return value === null || kind === "string" || kind === "number" || kind === "boolean"
}

function normalizeNumber(value) {
  if (typeof value !== "number") return value
  if (!isFinite(value)) return String(value)
  // Small floating point jitter is not a status update.
  return Math.round(value * 1000) / 1000
}

function stableContractValue(value, depth) {
  if (depth > 4) return "[depth]"
  if (primitive(value)) return normalizeNumber(value)
  if (Array.isArray(value)) {
    var array = []
    for (var i = 0; i < Math.min(value.length, 64); i++)
      array.push(stableContractValue(value[i], depth + 1))
    return array
  }
  if (!value || typeof value !== "object") return String(value)

  var object = {}
  var keys = []
  try { keys = Object.keys(value).sort() } catch (error) { return String(value) }
  for (var k = 0; k < Math.min(keys.length, 64); k++) {
    var key = keys[k]
    var member
    try { member = value[key] } catch (error2) { continue }
    if (typeof member === "function") continue
    object[key] = stableContractValue(member, depth + 1)
  }
  return object
}

var semanticNames = {
  active: true,
  activeprofile: true,
  activewanlabel: true,
  alarming: true,
  attention: true,
  authenticated: true,
  available: true,
  badgekind: true,
  batteryfull: true,
  batterypresent: true,
  busy: true,
  charging: true,
  connected: true,
  degraded: true,
  discharging: true,
  enabled: true,
  error: true,
  failed: true,
  fullycharged: true,
  hasalert: true,
  haserror: true,
  hasinput: true,
  hasoutput: true,
  healthy: true,
  installed: true,
  inputmuted: true,
  locked: true,
  needsattention: true,
  offline: true,
  online: true,
  outputmuted: true,
  paused: true,
  playing: true,
  prayersoon: true,
  reachable: true,
  recording: true,
  resyncrequired: true,
  reauthrequired: true,
  servicefailed: true,
  starting: true,
  summary: true,
  syncing: true,
  unavailable: true,
  updateavailable: true,
  urgent: true,
  warning: true,
  working: true
}

function canonicalName(name) {
  return String(name || "").replace(/[^A-Za-z0-9]/g, "").toLowerCase()
}

function semanticProperty(name) {
  var key = canonicalName(name)
  if (semanticNames[key]) return true
  // Counts matter when they describe attention or work, while generic timers,
  // rates and countdowns deliberately do not.
  return /^(attention|error|failure|pending|unread|warning|working|activeperson|connecteddevice)count$/.test(key)
}

// These are the properties that normally determine what a QML widget paints.
// Reading them recursively makes the fallback plugin-agnostic: a badge, icon,
// label, switch, progress value, or repeated row can change without its root
// widget exposing a specially named status property.
var visualPropertyNames = [
  "text", "displayText", "label", "title", "subtitle",
  "icon", "iconName", "iconText", "glyph", "source",
  "status", "statusText", "state", "summary",
  "badgeKind", "badgeGlyph", "checked", "selected", "active",
  "attention", "urgent", "warning", "error", "enabled",
  "value", "count", "progress", "indeterminate",
  "color", "foreground", "background", "fillColor", "borderColor"
]

function visualValue(name, value) {
  if (primitive(value)) return normalizeNumber(value)
  var key = canonicalName(name)
  // QML urls and colors are value objects. Their string representation is
  // stable and is what ultimately selects the image or paint color.
  if (value !== undefined && value !== null
      && (key.indexOf("color") !== -1 || key === "source" || key.indexOf("icon") !== -1)) {
    try { return String(value) } catch (error) { return undefined }
  }
  return undefined
}

function visualTreeSnapshot(item) {
  var rows = []
  var remaining = 256

  function visit(node, path, depth, rootNode) {
    if (!node || remaining <= 0 || depth > 12) return
    remaining--

    var properties = {}
    for (var i = 0; i < visualPropertyNames.length; i++) {
      var name = visualPropertyNames[i]
      var result = safePath(node, name)
      if (!result.found) continue
      var normalized = visualValue(name, result.value)
      if (normalized !== undefined) properties[name] = normalized
    }

    var childrenResult = safePath(node, "children")
    var children = childrenResult.found && childrenResult.value ? childrenResult.value : []
    var childCount = 0
    try { childCount = Number(children.length || 0) } catch (error2) { childCount = 0 }
    rows.push({ path: path, properties: properties, children: childCount })

    // Do not fingerprint `visible` or prune invisible descendants. QQuickItem
    // visibility is inherited from its parent, so collapsing the outer bar
    // slot would otherwise look like a widget status change and create a
    // reveal/hide feedback loop. Text/icon/state values remain readable while
    // the slot is collapsed.
    for (var childIndex = 0; childIndex < childCount && remaining > 0; childIndex++) {
      var child
      try { child = children[childIndex] } catch (error3) { child = null }
      visit(child, path + "." + childIndex, depth + 1, false)
    }
  }

  visit(item, "0", 0, true)
  return rows
}

var defaultPaths = {
  "omarchy.audio": ["outputMuted", "inputMuted", "hasOutput", "hasInput"],
  "omarchy.bluetooth": ["adapter.enabled", "connectedDevices.length"],
  "omarchy.network": ["kind", "info.iface", "info.type", "info.ip", "info.ssid", "wifiStationAvailable", "failureReason"],
  "omarchy.power": ["batteryPresent", "charging", "discharging", "batteryFull", "activeProfile"],
  "omarchy.system-update": ["updateAvailable"],
  "omarchy.tailscale": ["showConnections", "showPeers", "showExitNodes", "toggleHint"],
  "omarchy.tray": ["drawerCount", "pinnedItems.length", "drawerItems.length"]
}

function addPathSnapshot(snapshot, item, path) {
  var result = safePath(item, path)
  if (!result.found || !primitive(result.value)) return
  snapshot[path] = normalizeNumber(result.value)
}

function statusSnapshot(item, pluginId, watchRules) {
  if (!item) return ""

  // Exact contract for plugin authors. When present, it is authoritative and
  // avoids guessing which visual properties represent real status.
  var contract = safePath(item, "omatenderStatus")
  if (contract.found) {
    try { return JSON.stringify({ omatenderStatus: stableContractValue(contract.value, 0) }) }
    catch (error) { return String(contract.value) }
  }

  var snapshot = {}
  var keys = []
  try {
    for (var key in item) keys.push(key)
  } catch (error2) {
    keys = []
  }
  keys.sort()
  for (var i = 0; i < keys.length; i++) {
    var name = keys[i]
    if (!semanticProperty(name)) continue
    var value
    try { value = item[name] } catch (error3) { continue }
    if (primitive(value)) snapshot[name] = normalizeNumber(value)
  }

  var paths = defaultPaths[pluginId] || []
  var extras = watchRules && watchRules[pluginId] ? watchRules[pluginId] : []
  for (var p = 0; p < paths.length; p++) addPathSnapshot(snapshot, item, paths[p])
  for (var e = 0; e < extras.length; e++) addPathSnapshot(snapshot, item, extras[e])

  try {
    return JSON.stringify({
      status: snapshot,
      visual: visualTreeSnapshot(item)
    })
  }
  catch (error4) { return "" }
}

function describeStatusChange(beforeRaw, afterRaw) {
  var before
  var after
  try {
    before = JSON.parse(String(beforeRaw || "{}"))
    after = JSON.parse(String(afterRaw || "{}"))
  } catch (error) {
    return "visual state changed"
  }
  var changes = []

  function walk(left, right, path, depth) {
    if (changes.length >= 3 || depth > 7) return
    if (left === right) return
    var leftObject = left !== null && typeof left === "object"
    var rightObject = right !== null && typeof right === "object"
    if (!leftObject || !rightObject || Array.isArray(left) !== Array.isArray(right)) {
      changes.push(path || "status")
      return
    }
    var keys = {}
    for (var leftKey in left) keys[leftKey] = true
    for (var rightKey in right) keys[rightKey] = true
    for (var key in keys) {
      if (changes.length >= 3) break
      walk(left[key], right[key], path ? path + "." + key : key, depth + 1)
    }
  }

  walk(before, after, "", 0)
  if (changes.length === 0) return "visual state changed"
  var friendly = []
  for (var i = 0; i < changes.length; i++) {
    var path = changes[i]
      .replace(/^omatenderStatus\./, "")
      .replace(/^status\./, "")
      .replace(/^visual\.\d+\.properties\./, "")
      .replace(/^visual\.\d+\./, "visual ")
    if (friendly.indexOf(path) === -1) friendly.push(path)
  }
  return friendly.join(", ") + " changed"
}

function advanceObservation(previous, observed, now, settleMs, revealMs) {
  var state = previous ? {
    snapshot: String(previous.snapshot || ""),
    candidate: String(previous.candidate || ""),
    candidateSince: Number(previous.candidateSince || 0),
    revealUntil: Number(previous.revealUntil || 0),
    changeSerial: Number(previous.changeSerial || 0)
  } : { snapshot: "", candidate: "", candidateSince: 0, revealUntil: 0, changeSerial: 0 }

  if (!observed) return state
  if (!state.snapshot) {
    state.snapshot = observed
    return state
  }
  if (observed === state.snapshot) {
    state.candidate = ""
    state.candidateSince = 0
    return state
  }
  if (observed !== state.candidate) {
    state.candidate = observed
    state.candidateSince = now
    return state
  }
  if (now - state.candidateSince < settleMs) return state

  state.snapshot = observed
  state.candidate = ""
  state.candidateSince = 0
  state.revealUntil = now + revealMs
  state.changeSerial++
  return state
}
