pragma Singleton
import QtQuick

// Stand-in for Omarchy's qs.Commons.Color with the stock tokyo-night theme.
QtObject {
  property color foreground: "#a9b1d6"
  property color background: "#1a1b26"
  property color accent: "#7aa2f7"
  property color urgent: "#f7768e"
  readonly property QtObject popups: QtObject {
    property color background: "#1a1b26"
    property color text: "#a9b1d6"
    property color border: "#7aa2f7"
  }
}
