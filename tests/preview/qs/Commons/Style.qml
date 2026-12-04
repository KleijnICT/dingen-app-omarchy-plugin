pragma Singleton
import QtQuick
import "." as Commons

// Stand-in for Omarchy's qs.Commons.Style at its defaults (12 px base size,
// spacing scale 1, square corners).
QtObject {
  property int cornerRadius: 0
  property int gapsOut: 5
  function space(px) { return px <= 0 ? 0 : Math.max(1, Math.round(px)) }
  function duration(ms) { return ms }
  function hoverFillFor(fg, accent) { return Commons.Util.alpha(fg, 0.08) }
  function selectionFillFor(fg, accent) { return Commons.Util.alpha(fg, 0.35) }
  function controlFill(focused, hot, fg, accent) { return Commons.Util.alpha(fg, focused || hot ? 0.08 : 0.04) }
  function controlBorder(focused, hot, fg, accent) { return Commons.Util.alpha(fg, focused || hot ? 0.25 : 0.4) }
  readonly property QtObject font: QtObject {
    readonly property string family: "JetBrainsMono Nerd Font"
    readonly property int caption: 10
    readonly property int bodySmall: 11
    readonly property int body: 12
    readonly property int heading: 16
  }
  readonly property QtObject spacing: QtObject {
    readonly property int controlPaddingX: 10
    readonly property int inputPaddingY: 7
    readonly property int labelGap: 4
    readonly property int popupPadding: 14
  }
}
