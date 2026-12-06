import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Omatender.js" as Model

// Omatender's bar presence: one optically-centered mark in the standard icon
// slot. Collapsed it is three stacked dots — "there is more here"; opened it
// splits into a double chevron pointing the way the group folds back. It
// holds the bar foreground throughout and dims only when nothing is managed
// yet. Left-click reveals, middle conceals, right-click opens the picker.
BarWidget {
  id: root

  moduleName: "io.github.salemsayed.omatender"
  property var controllerService: null
  property var controllerBar: null
  readonly property var dragBar: controllerBar || bar
  property var registeredService: null
  property string dragSourceId: ""
  property bool dragSourceSelected: false
  property var dragOrigin: null
  property bool dragOver: false
  readonly property var service: controllerService || ((bar && bar.shell && typeof bar.shell.serviceFor === "function")
    ? bar.shell.serviceFor(moduleName) : null)
  readonly property bool expanded: service ? service.peeking : false
  readonly property int hiddenCount: service ? service.hiddenCount : 0
  readonly property int revealedCount: service ? service.revealedCount : 0
  readonly property int revealedBeside: service ? service.groupedRevealedCount : 0
  readonly property int managedCount: service ? service.selectedIds.length : 0
  readonly property bool clickEnabled: service ? service.clickInteractionEnabled : false
  readonly property bool hoverEnabled: service ? service.hoverInteractionEnabled : false
  readonly property bool manuallyRevealed: service ? service.manualReveal === true : false
  readonly property bool vertical: bar ? bar.vertical === true : false
  readonly property bool dragActive: dragSourceId !== ""
  readonly property string tooltipText: {
    if (!service) return "Omatender is starting…"
    if (dragActive) {
      if (dragOver) return dragSourceSelected
        ? "Already managed · release to keep it in Omatender"
        : "Release to manage " + dragSourceId
      if (dragSourceSelected) return "Drop outside the managed group to release " + dragSourceId
      return "Drop on Omatender to manage " + dragSourceId
    }
    if (managedCount === 0) return "Omatender · right-click to choose widgets to hide"
    var summary = hiddenCount + " hidden"
    if (revealedBeside > 0) summary += " · " + revealedBeside + " visible"
    // The colour cannot report an in-place reveal, so the tooltip must.
    var elsewhere = revealedCount - revealedBeside
    if (elsewhere > 0) summary += " · " + elsewhere + " showing in place"
    var hints = []
    if (clickEnabled) hints.push("click reveals")
    if (hoverEnabled) hints.push("hover peeks")
    hints.push("right-click to manage")
    return summary + " · " + hints.join(" · ")
  }

  function interact() {
    if (service) service.revealTemporarily(false)
  }

  function reveal() {
    if (service) service.setManualReveal(true)
  }

  function conceal() {
    if (service) service.setManualReveal(false)
  }

  function dragEligible(slot) {
    if (!slot || !bar || String(slot.moduleName || "") === moduleName) return false
    var win = root.QsWindow && root.QsWindow.window ? root.QsWindow.window : null
    if (!win || !dragBar.barDragWindow) return false
    // QML can expose distinct wrapper objects for the same native window on
    // secondary monitors. Prefer the bar's screen-aware comparison instead of
    // relying solely on JavaScript object identity.
    return typeof dragBar.sameWindow === "function"
      ? dragBar.sameWindow(dragBar.barDragWindow, win)
      : dragBar.barDragWindow === win
  }

  function updateDragOver() {
    if (!dragEligible(bar ? dragBar.barDragSource : null)) {
      dragOver = false
      return
    }
    var origin
    try { origin = root.mapToItem(null, 0, 0) }
    catch (error) { dragOver = false; return }
    var padding = Style.space(5)
    dragOver = Model.pointInsideRect(
      dragBar.barDragSceneX, dragBar.barDragSceneY,
      origin.x, origin.y, root.width, root.height, padding
    )
  }

  function beginTrackedDrag(slot) {
    var eligible = dragEligible(slot)
    dragSourceId = eligible ? String(slot.moduleName || "") : ""
    dragSourceSelected = eligible && service
      ? service.selectedIds.indexOf(dragSourceId) !== -1 : false
    dragOrigin = eligible && service ? service.captureDragOrigin() : null
    updateDragOver()
  }

  function finishTrackedDrag(targetSlot) {
    var id = dragSourceId
    var selected = dragSourceSelected
    var over = dragOver
    var origin = dragOrigin
    var hasTarget = !!targetSlot
    var targetId = hasTarget ? String(targetSlot.moduleName || "") : ""
    var targetSelected = hasTarget && service
      ? service.selectedIds.indexOf(targetId) !== -1 : false
    var action = Model.barDropAction(selected, over, hasTarget, targetSelected)
    dragSourceId = ""
    dragSourceSelected = false
    dragOrigin = null
    dragOver = false
    if (action && service) service.queueWidgetDrop(id, action, origin)
    return action
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item
    ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function togglePicker() { if (panelLoader.item) panelLoader.item.toggle() }
  function arrangeCurrentSelection() {
    return panelLoader.item ? panelLoader.item.arrangeCurrentSelection() : false
  }
  function rebaseLayout() {
    return panelLoader.item ? panelLoader.item.rebaseLayout() : false
  }
  function restoreSelection() {
    return panelLoader.item ? panelLoader.item.arrangeSelection("") : false
  }
  function chooseSelection(widgetIds) {
    return panelLoader.item ? panelLoader.item.arrangeSelection(widgetIds) : false
  }
  function syncServiceRegistration() {
    if (registeredService === service) return
    if (registeredService && typeof registeredService.unregisterPanelHost === "function")
      registeredService.unregisterPanelHost(root)
    registeredService = service
    if (registeredService && typeof registeredService.registerPanelHost === "function")
      registeredService.registerPanelHost(root)
  }
  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: syncServiceRegistration()
  Component.onDestruction: {
    if (service) service.setHoverReveal(root, false)
    if (registeredService && typeof registeredService.unregisterPanelHost === "function")
      registeredService.unregisterPanelHost(root)
    root.close()
  }

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()
  onServiceChanged: syncServiceRegistration()
  onDragActiveChanged: if (dragActive && service) service.setHoverReveal(root, false)

  Connections {
    target: root.dragBar
    ignoreUnknownSignals: true

    function onBarDragSourceChanged() {
      var source = root.bar ? root.dragBar.barDragSource : null
      if (source) root.beginTrackedDrag(source)
      else if (root.dragSourceId)
        root.finishTrackedDrag(root.bar ? root.dragBar.barDragTarget : null)
    }

    function onBarDragSceneXChanged() { root.updateDragOver() }
    function onBarDragSceneYChanged() { root.updateDragOver() }
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  Rectangle {
    anchors.fill: parent
    anchors.margins: 1
    z: 20
    visible: root.dragOver
    radius: Math.min(Style.cornerRadius, Math.min(width, height) / 2)
    color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)
    border.color: Commons.Color.accent
    border.width: 1
  }

  // A compact insertion mark on the edge where managed widgets join the
  // group. The native bar marker remains visible too, so the user sees both
  // the ordinary drop position and that this chevron is a semantic target.
  Rectangle {
    z: 22
    visible: root.dragOver
    color: Commons.Color.accent
    radius: 1
    width: root.vertical ? Math.max(2, root.width - Style.space(8)) : 2
    height: root.vertical ? 2 : Math.max(2, root.height - Style.space(8))
    x: root.vertical ? Math.round((root.width - width) / 2) : 0
    y: root.vertical ? 0 : Math.round((root.height - height) / 2)
  }

  BarIconButton {
    id: button
    z: 21
    anchors.fill: parent
    bar: root.bar
    tooltipText: root.tooltipText
    // No accent for reveals, only for a pending drop. A reveal is already
    // reported by the widget itself appearing; painting the mark for it
    // means a mark that changes colour on its own several times a minute,
    // and for an in-place reveal in another bar section there is nothing
    // beside the mark to connect the colour to. The tooltip carries the
    // count instead.
    active: root.dragOver
    activeColor: Commons.Color.accent
    dimmed: !root.dragActive && root.service !== null && root.managedCount === 0

    // A left chevron read as "back". Three dots read as "there is more here",
    // which is what a collapsed group actually is — and they split into a
    // double chevron the moment you deliberately open the group. The dots run
    // across the bar rather than along it: widgets that draw status dots draw
    // them along the bar axis (omaherd's herd strip, for one), and a mark
    // sitting a few slots away in the same shape and size reads as one more
    // of their dots. Perpendicular, it never can.
    //
    // Deliberately is the operative word: a busy bar has some widget popping
    // out for its eight seconds most of the time, so keying this off
    // revealedCount would leave the mark permanently open and the dots would
    // be a state nobody ever sees. An automatic reveal reports itself by the
    // widget appearing; the chevron is reserved for hover, click, and drag.
    readonly property bool opening: root.dragOver || root.expanded || root.manuallyRevealed

    iconComponent: Item {
      // Both states are drawn at once and cross-faded, so the mark never
      // shifts inside its slot as the group opens and closes.
      Row {
        anchors.centerIn: parent
        spacing: Style.space(3)
        // Kebab in a horizontal bar, ellipsis in a vertical one — the axis
        // status dots are never on.
        rotation: root.vertical ? 0 : 90
        opacity: button.opening ? 0 : 1
        visible: opacity > 0

        Behavior on opacity { NumberAnimation { duration: 160 } }

        Repeater {
          model: 3

          delegate: Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(2, Style.space(3))
            height: width
            radius: width / 2
            color: markGlyph.color
          }
        }
      }

      Text {
        id: markGlyph
        anchors.centerIn: parent
        text: root.dragOver ? "\uf067" : "\uf053\uf053"
        color: button.active && button.useActiveColor ? button.activeColor : button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        font.letterSpacing: -Style.spaceReal(3)
        opacity: button.opening ? 1 : 0
        visible: opacity > 0
        rotation: root.dragOver ? 0 : (root.expanded ? 180 : 0) + (root.vertical ? 90 : 0)

        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on rotation {
          NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
      }
    }

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.togglePicker()
      else if (buttonCode === Qt.MiddleButton) root.conceal()
      else root.interact()
    }

    Behavior on textRotation {
      NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    HoverHandler {
      onHoveredChanged: if (root.service)
        root.service.setHoverReveal(root, hovered && !root.dragActive)
    }
  }
}
