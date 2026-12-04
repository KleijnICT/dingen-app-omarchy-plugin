import QtQuick
import qs.Commons as Commons

// Stand-in for Omarchy's layer-shell KeyboardPanel: the same card (popup
// colours, 2 px accent border, popup padding) drawn as a plain Item, so the
// panel can be rendered offscreen without a compositor.
Rectangle {
  id: card
  property Item anchorItem: null
  property QtObject bar: null
  property var owner: null
  property bool centerOnBar: false
  property bool open: false
  property Item focusTarget: null
  property int padding: Commons.Style.spacing.popupPadding
  property int contentWidth: 280
  property int contentHeight: 200
  default property alias contentItem: holder.children
  function fittedContentWidth(w, cap) { return cap !== undefined ? Math.min(w, cap) : w }
  function fittedContentHeight(h, cap) { return cap !== undefined ? Math.min(h, cap) : h }
  function close() { open = false }

  visible: open
  width: contentWidth + 2 * (padding + border.width)
  height: contentHeight + 2 * (padding + border.width)
  color: Commons.Color.popups.background
  border.color: Commons.Color.popups.border
  border.width: 2
  radius: Commons.Style.cornerRadius

  Item {
    id: holder
    x: card.padding + card.border.width
    y: card.padding + card.border.width
    width: card.contentWidth
    height: card.contentHeight
  }
}
