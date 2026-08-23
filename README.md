# Omatender

Omatender is a Bartender-style controller for the Omarchy 4 Quickshell bar. It
collapses selected **bar widgets**, keeps them alive in the background, reveals
an individual widget when its status changes, and collapses it again after a
configurable delay.

Its bar presence is three dots with a count of what is tucked away; the dots
split into a double chevron whenever the group is open. Clicking toggles all
managed widgets, middle-clicking hides them, and right-clicking opens the
picker: every bar widget as a tile in one grid, where a filled tile under an
accent underline is tucked away and a hairline outline is still on the bar.
Clicking a tile moves it between the two, and a corner dot marks anything
currently out, so the grid doubles as a status readout. An inspector of fixed
height under the grid follows the pointer and holds still while you are inside
it. Hovering the mark peeks at Omatender's own section; moving onto a revealed
widget keeps that group open. Reveal/conceal uses fade and scale, neighboring
widgets slide into their new positions, interaction reveals are staggered, and
status-triggered updates pulse once.

Drag any bar widget onto the Omatender mark to start managing it. Reveal a
managed widget and drag it beside an unmanaged widget elsewhere on the bar to
stop managing it while keeping the new position. The mark highlights and
shows an insertion mark whenever it can accept the current drag.

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="assets/hover-reveal.png">
  <img src="assets/hover-reveal.gif" alt="Hovering the Omatender mark slides seven tucked widgets out of the bar; moving off folds them away again" width="700">
</picture>

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="assets/drag-to-manage.png">
  <img src="assets/drag-to-manage.gif" alt="Dragging Audio onto the Omatender mark tucks it away; revealing it and dragging it back beside another widget lets it go" width="700">
</picture>

<img src="assets/picker.png" alt="The Omatender picker: every bar widget as a tile, tucked ones filled, with a reveal-policy inspector below" width="470">

<img src="assets/bar-mark.png" alt="Omatender's mark on the bar: three dots" width="410">

## Why this shape

Omarchy 4's bar is not Waybar. It is the `omarchy.bar` plugin inside the
long-running `omarchy-shell` Quickshell process. A service plugin can therefore
control the live widget slots without copying or patching Omarchy's packaged
bar. The result lives entirely under the user's plugin directory and survives
Omarchy upgrades.

## Install

From a published git repository:

```bash
omarchy plugin add https://github.com/salemsayed/omatender.git --enable --yes
```

During local development, copy this repository into
`~/.config/omarchy/plugins/io.github.salemsayed.omatender`, rescan, then enable
it. Do not symlink it: Omarchy intentionally rejects symlinked plugin files.

```bash
omarchy-shell shell rescanPlugins
omarchy plugin enable io.github.salemsayed.omatender --section right
```

## Configure

Open **Setup → Bar**, select Omatender, and set:

- **Picker grid**: right-click the Omatender mark, click tiles to tuck widgets
  away or let them go, then choose **Apply**. Tucked tiles sort to the front so
  the set you curated stays together. Beyond four rows the grid scrolls rather
  than growing, so the inspector and Apply stay on screen however many widgets
  the bar carries. A plugin whose manifest category has no distinct glyph draws
  its initials instead, because several widgets sharing one generic icon is the
  failure mode that makes an icon grid unreadable.

  The inspector below the grid describes whatever the cursor is on and, for a
  tucked widget, sets Auto-reveal or Only-when-asked and overrides its reveal
  duration. Widgets from Omatender's own section are grouped immediately beside
  it; widgets from another section stay there and reveal in place. Omatender
  remembers every original section and relative position and restores the full
  layout when a widget is released.
- **Direct manipulation**: drag an unmanaged widget onto the mark to add it
  immediately. Omatender remembers where the drag began before grouping it.
  To remove one, reveal it and drag it beside any unmanaged widget on the bar;
  it stays exactly where you drop it. A drop inside the managed group keeps it
  managed.
- **Hidden widget ids (advanced)**: comma-separated manifest ids such as
  `omarchy.bluetooth, omarchy.tailscale, io.github.salemsayed.omaonedrive`
- **Reveal duration**: seconds to keep a changed widget visible
- **Animations**: fade, scale, reflow, stagger, and update pulse; disable this
  for reduced motion
- **Reveal interaction**: choose Hover + click, Hover only, Click only, or
  Disabled. Hover reveals the local group and remains open while the pointer
  crosses or rests on one of its widgets. Click reveals every managed section.
  Repeated clicks restart each widget's configured duration.
- **Extra watched properties**: optional rules for widgets whose status cannot
  be inferred, for example
  `my.widget=connectionState|unreadCount;other.widget=service.mode`

The same settings can be applied from the CLI:

```bash
omarchy bar set io.github.salemsayed.omatender hiddenWidgets \
  'omarchy.bluetooth,omarchy.tailscale'
omarchy bar set io.github.salemsayed.omatender revealSeconds 8 --json
```

Selected widgets must remain in `bar.layout`; Omatender collapses their live
slots instead of disabling them. Never include the Omatender id itself.

The inspector shows the latest automatic reveal and which status property
changed. Two maintenance buttons sit in the footer:

- **Re-learn layout** re-reads where every widget currently sits and saves that
  as the new baseline. You should rarely need it: Omatender already reconciles
  on startup and on every change to the bar config, so rearranging the bar by
  another route (`omarchy bar move`, editing `shell.json`, installing or
  removing a plugin) is picked up on its own. The button is there for the cases
  automatic reconciliation cannot see — a config edited while the shell was not
  running to observe it, or a layout you want re-baselined on demand. It never
  alters which widgets are tucked away.
- **Restore & remove** puts every tucked widget back where it came from and
  then takes Omatender off the bar entirely. It asks for confirmation first.

For a stationary hover target, Omatender automatically groups managed widgets
from its own section immediately before the mark. Widgets selected from
another section remain there and do not move the controller when they reveal.
You can still move Omatender to choose which section is considered local:

```bash
omarchy bar move io.github.salemsayed.omatender --after omarchy.audio
```

## Per-widget policies

- **Auto-reveal**: the widget comes out by itself when its status changes, and
  on hover or click.
- **Only when asked**: it never comes out on its own; hover and click still
  work. Use this for anything whose displayed value changes on its own — a
  clock or a countdown is unusable on Auto-reveal, because every tick counts
  as a status change.
- **Duration**: click the duration button to return to the global default, or
  use minus/plus to set an override from 1 to 300 seconds.

The picker is fully keyboard-driven: arrows or `j`/`k`/`h`/`l` walk the grid
(up and down cross a whole row), `Space` tucks or releases, `m` cycles the
policy, `+`/`-`/`0` set its duration, `r` toggles the live reveal, `Enter`
applies, and `Esc` steps back out.

## Tile marks for plugin authors

Every widget gets a distinct mark in the picker grid, and distinctness is
resolved across the whole bar rather than per plugin. In order:

1. **`barWidget.icon` in your manifest**, if you set one. A single character or
   a codepoint (`"U+F0493"`, `"0xF0493"`). Anything else — a word, a multi-char
   string — is ignored rather than drawn.
2. **A glyph for your `barWidget.category`**, but only while no other widget on
   the bar claims the same one. Install two `Network` plugins and neither keeps
   the antenna, because two identical tiles are worse than none.
3. **Initials**, deduplicated against every other mark on the bar.

So a category alone never guarantees your icon: it survives only while it is
unambiguous. If you want a mark you can count on, set `icon` explicitly — that
also frees the category glyph for whoever else was sharing it.

## Exact status contract for plugin authors

Automatic detection is plugin-agnostic. Omatender fingerprints the visible QML
tree under each selected widget: text, icons, badges, switches, progress values,
repeated children, and other stable visual state. A change must
settle briefly before it counts, which filters transient animation frames.

Plugins do not need an Omatender adapter. For exact semantic control, a plugin
may optionally expose one public property:

```qml
readonly property var omatenderStatus: ({
  connected: service.connected,
  attention: service.needsAttention,
  unread: service.unreadCount
})
```

When `omatenderStatus` exists it is authoritative. Visual animation, countdown,
geometry, hover, and panel-open changes will not accidentally trigger a reveal.

Widgets are rebuilt whenever the bar layout changes, and most report loading
values ("Offline", an empty count) for a moment before their real state. For
several seconds after a layout change — longer after the shell itself starts —
Omatender therefore holds each widget's last known state and ignores what it
says, so a bar rearrangement never makes every tucked widget pop out at once.
A genuine change that lands inside that window is not announced.

## Scope and limitations

- Multiple bar instances with the same plugin id cannot be managed safely
  because Omarchy's layout identifies them by plugin id rather than by an
  instance id. The picker marks these entries unavailable and leaves every
  instance untouched.
- Omatender manages whole Omarchy bar widgets. `omarchy.tray` is one widget, so
  Omatender can hide/reveal the tray as a unit, not individual StatusNotifier
  icons inside it. When Omatender reveals the tray it also opens the tray's own
  drawer, so a newly added or changed icon is actually visible. Omarchy's tray
  still owns its pinned/drawer/hidden classification.
- The controller targets the built-in `omarchy.bar` slot API. A replacement
  full-bar plugin must expose compatible `moduleSlots` objects.
- By default, a stable visual change is considered a status change. A clock or
  countdown therefore reveals when its displayed value changes if you choose
  to manage it. Use `omatenderStatus` only when you want a narrower definition.

## Development checks

```bash
omarchy plugin validate .
node tests/model.test.js
node tests/marks.test.js
node tests/stress.test.js
bash tests/check-qml.sh

# Or run the full launch-readiness suite:
bash tests/check-all.sh
```
