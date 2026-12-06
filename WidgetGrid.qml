import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Every bar widget as an icon tile. Membership is a fill rather than a switch:
// a tucked widget sits on a filled tile under an accent underline, a loose one
// on a hairline outline. That reads as one block at a glance, where a column of
// eight identical toggles read as nothing.
//
// Tucked tiles come first so the set you curated stays together, and the grid
// keeps a fixed column count so a bar with twenty widgets grows downward
// instead of shrinking its tiles past recognition.
Item {
  id: root

  property var items: []
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property color dim: foreground
  property color faint: foreground
  // The ground the grid sits on; the scroll fades dissolve into it.
  property color surface: Commons.Color.popups.background
  property string fontFamily: Style.font.family
  property string cursorId: ""
  property string inspectId: ""
  property var liveIds: ({})

  signal tileClicked(string widgetId)
  signal tileEntered(string widgetId)

  // Beyond this many rows the grid scrolls instead of growing, so the inspector
  // and Apply stay on screen on a bar with twenty-odd widgets. Clamping to a
  // whole number of rows matters: a viewport that ends halfway through a row of
  // tiles reads as a rendering bug rather than as "there is more below".
  property int maximumRows: 4

  readonly property real gap: Style.space(6)

  // Columns are derived, not fixed: pick the most that still leave every tile
  // wide enough for a readable label line. The panel's width tracks the theme's
  // spacing scale and font size, so a hard 4 would mean cramped tiles on a
  // dense theme and a sea of padding on a roomy one.
  //
  // What stays fixed is that every tile is the same size. Sizing each tile to
  // its own label instead would make the filled block stop reading as one
  // group, break the icon alignment you scan down, and leave up/down with no
  // consistent meaning for the keyboard.
  FontMetrics {
    id: labelMetrics
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  readonly property real minimumCellWidth: Math.max(
    Style.space(52), Math.ceil(labelMetrics.averageCharacterWidth * 11) + Style.space(12))

  // Width is 0 before the first layout pass; 4 is the sane starting guess and
  // keeps keyboard navigation coherent until real geometry arrives.
  //
  // The floor is one column, not two. On a panel narrower than two legible
  // tiles, two columns would shrink both below the width their labels need —
  // the exact thing this derivation exists to prevent. One column is simply a
  // list, which is the correct shape for a panel that narrow, and up/down
  // still walks it because the step is the column count either way.
  readonly property int columns: width <= 0 ? 4 : Math.max(1, Math.min(6,
    Math.floor((width + gap) / (minimumCellWidth + gap))))

  readonly property real cellWidth: Math.floor((width - gap * (columns - 1)) / columns)
  readonly property real labelLines: 2
  readonly property real labelLineHeight: Math.ceil(Style.font.caption * 1.4)
  readonly property real cellHeight: Style.space(26) + labelLineHeight * labelLines
  readonly property int rowCount: Math.ceil(items.length / Math.max(1, columns))
  readonly property int visibleRows: Math.max(1, Math.min(maximumRows, rowCount))
  readonly property bool scrollable: rowCount > visibleRows

  implicitHeight: visibleRows * cellHeight + Math.max(0, visibleRows - 1) * gap

  Flickable {
    id: scroller
    anchors.fill: parent
    contentWidth: width
    contentHeight: grid.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    Grid {
      id: grid
      anchors.left: parent.left
      anchors.right: parent.right
      columns: root.columns
      columnSpacing: root.gap
      rowSpacing: root.gap

      Repeater {
        model: root.items

        delegate: Rectangle {
          id: cell
          required property var modelData

          readonly property string widgetId: String(modelData.id || "")
          readonly property bool tucked: modelData.managed === true
          readonly property bool blocked: modelData.duplicate === true && !tucked
          readonly property bool hasCursor: root.cursorId === widgetId
          readonly property bool inspected: root.inspectId === widgetId
          readonly property bool live: root.liveIds[widgetId] === true
          readonly property bool hasGlyph: String(modelData.icon || "") !== ""
          readonly property color glyphColor: tucked || hasCursor ? root.foreground : root.dim

          width: root.cellWidth
          height: root.cellHeight
          radius: Style.cornerRadius
          opacity: blocked ? 0.45 : 1

          // Membership is a step in fill, not a change of structure. Outlining
          // the loose tiles while filling the tucked ones gave the grid two
          // different kinds of rectangle and a stroke around every cell; one
          // shape at three values is quieter and reads faster.
          color: tucked
            ? Style.selectedFillFor(root.foreground, root.accent)
            : (hasCursor ? Style.hoverFillFor(root.foreground, root.accent)
              : Style.normalFillFor(root.foreground, root.accent))
          // The only stroke left in the grid marks the one tile the inspector
          // is describing, so it means something when it appears.
          border.width: inspected ? 1 : 0
          border.color: inspected ? root.accent : "transparent"

          Behavior on color { ColorAnimation { duration: 130 } }
          Behavior on border.color { ColorAnimation { duration: 130 } }

          Column {
            anchors.centerIn: parent
            width: parent.width - Style.space(8)
            spacing: Style.space(3)

            // A plugin whose category has no distinct glyph draws its
            // initials instead, set bare on the same optical centre a glyph
            // would use. Boxing the letters made them read as a broken-image
            // placeholder rather than a mark — and on a bar where most plugins
            // share a category, that placeholder becomes the panel's texture.
            Item {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.font.iconLarge + Style.space(6)
              height: Style.font.iconLarge + Style.space(2)

              Text {
                anchors.centerIn: parent
                visible: cell.hasGlyph
                text: cell.modelData.icon
                color: cell.glyphColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.iconLarge

                Behavior on color { ColorAnimation { duration: 130 } }
              }

              Text {
                anchors.centerIn: parent
                visible: !cell.hasGlyph
                text: cell.modelData.monogram || "?"
                color: cell.glyphColor
                font.family: root.fontFamily
                font.pixelSize: Math.round(Style.font.iconLarge * 0.86)
                font.letterSpacing: 0.6

                Behavior on color { ColorAnimation { duration: 130 } }
              }
            }

            Text {
              width: parent.width
              height: root.labelLineHeight * root.labelLines
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignTop
              text: cell.modelData.label
              color: cell.tucked ? root.foreground : root.faint
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              lineHeight: root.labelLineHeight
              lineHeightMode: Text.FixedHeight
              wrapMode: Text.Wrap
              maximumLineCount: root.labelLines
              elide: Text.ElideRight
            }
          }

          // Currently out on the bar — turns the grid into a status readout.
          Rectangle {
            visible: cell.live
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Style.space(4)
            width: Style.space(6)
            height: width
            radius: width / 2
            color: root.accent
          }

          HoverHandler {
            id: cellHover
            cursorShape: cell.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
            onHoveredChanged: if (hovered) root.tileEntered(cell.widgetId)
          }

          TapHandler {
            enabled: !cell.blocked
            onTapped: root.tileClicked(cell.widgetId)
          }
        }
      }
    }
  }

  // "There is more" has to be visible at rest. The scrollbar is not: the
  // Basic style fades it out whenever it is not being dragged, and a hairline
  // at 14% alpha vanished against a light theme. A short fade toward the
  // panel's own ground is the idiom every reader already knows, and it costs
  // nothing when the grid fits — it simply is not there.
  readonly property real fadeHeight: Math.round(cellHeight * 0.45)
  readonly property bool moreBelow: scrollable
    && scroller.contentY < scroller.contentHeight - scroller.height - 1
  readonly property bool moreAbove: scrollable && scroller.contentY > 1

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: root.fadeHeight
    opacity: root.moreBelow ? 1 : 0
    visible: opacity > 0
    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0) }
      GradientStop { position: 1.0; color: root.surface }
    }

    Behavior on opacity { NumberAnimation { duration: 130 } }
  }

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: root.fadeHeight
    opacity: root.moreAbove ? 1 : 0
    visible: opacity > 0
    gradient: Gradient {
      GradientStop { position: 0.0; color: root.surface }
      GradientStop { position: 1.0; color: Qt.rgba(root.surface.r, root.surface.g, root.surface.b, 0) }
    }

    Behavior on opacity { NumberAnimation { duration: 130 } }
  }
}
