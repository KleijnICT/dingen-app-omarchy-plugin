import QtQuick
import QtQuick.Window
import "../../Model.js" as Model

// Renders the plugin's real panel (BarWidget.qml) offscreen with the demo
// data in today.json, against the stand-in qs.Commons / qs.Ui modules in
// this folder, and saves it as a PNG. Run it with render.sh.
Window {
  id: win
  width: 600
  height: 900
  visible: true
  color: "transparent"

  readonly property var args: Qt.application.arguments
  readonly property string widgetFile: args[args.length - 2]
  readonly property string out: args[args.length - 1]
  readonly property real scale: 2

  function day(offset) {
    var d = new Date()
    d.setDate(d.getDate() + offset)
    return Model.dayKey(d)
  }

  function fixture() {
    var xhr = new XMLHttpRequest()
    xhr.open("GET", Qt.resolvedUrl("today.json"), false)
    xhr.send()
    return xhr.responseText.split("@TODAY@").join(day(0)).split("@YESTERDAY@").join(day(-1))
  }

  QtObject {
    id: service
    readonly property var today: Model.parseToday(win.fixture())
    property string status: today.ok ? "ready" : "error"
    property string lastError: ""
    property string actionError: ""
    property bool offline: false
    property var lastSynced: today.lastSynced
    property var events: today.events
    property var projects: today.projects
    property var tasks: today.tasks
    property bool canAdd: true
    property string addState: ""
    property string lastAdded: ""
    property string failedTitle: ""
    readonly property int openCount: Model.openCount(tasks)
    readonly property int overdueCount: Model.overdueCount(tasks)
    function configure(settings) {}
    function refresh() {}
    function toggle(id) {}
    function openApp(id) {}
    function add(title) { return true }
  }

  QtObject {
    id: bar
    property bool vertical: false
    property string position: "top"
    property color barForeground: "#a9b1d6"
    property color urgent: "#f7768e"
    property string fontFamily: "JetBrainsMono Nerd Font"
    property QtObject shell: QtObject {
      function serviceFor(id) { return service }
    }
  }

  Loader {
    id: widget
    source: "file://" + win.widgetFile
    onLoaded: {
      item.bar = bar
      item.popupOpen = true
    }
  }

  function panel(node) {
    for (var i = 0; node && i < node.children.length; i++) {
      var c = node.children[i]
      if (c.focusTarget !== undefined && c.contentWidth !== undefined) return c
      var deeper = panel(c)
      if (deeper) return deeper
    }
    return null
  }

  Timer {
    interval: 600
    running: true
    onTriggered: {
      var card = win.panel(widget.item)
      if (!card) { console.error("no panel found"); Qt.exit(1); return }
      card.parent = win.contentItem
      card.x = 0
      card.y = 0
      win.width = card.width
      win.height = card.height
      if (card.focusTarget) card.focusTarget.forceActiveFocus()
      grab.target = card
      grab.start()
    }
  }

  Timer {
    id: grab
    property Item target: null
    interval: 300
    onTriggered: target.grabToImage(function(result) {
      if (!result.saveToFile(win.out)) { console.error("could not save", win.out); Qt.exit(1); return }
      console.log("saved", win.out, target.width + "x" + target.height)
      Qt.quit()
    }, Qt.size(target.width * win.scale, target.height * win.scale))
  }
}
