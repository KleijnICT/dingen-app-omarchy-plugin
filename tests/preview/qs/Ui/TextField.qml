import QtQuick
import QtQuick.Controls.Basic as Basic
import qs.Commons as Commons

// Like Omarchy's Ui.TextField: control fill, a 1 px border, focus tint.
Basic.TextField {
  id: field
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  leftPadding: Commons.Style.spacing.controlPaddingX + 1
  rightPadding: Commons.Style.spacing.controlPaddingX + 1
  topPadding: Commons.Style.spacing.inputPaddingY + 1
  bottomPadding: Commons.Style.spacing.inputPaddingY + 1
  color: foreground
  placeholderTextColor: Qt.darker(foreground, 1.6)
  selectionColor: Commons.Style.selectionFillFor(foreground, accent)
  background: Rectangle {
    color: Commons.Style.controlFill(field.activeFocus, field.hovered, field.foreground, field.accent)
    border.width: 1
    border.color: Commons.Style.controlBorder(field.activeFocus, field.hovered, field.foreground, field.accent)
  }
}
