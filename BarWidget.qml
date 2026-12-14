pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

// Dingen Today in the bar: a check icon with the number of open tasks for
// today, and a dot when one is overdue (urgent) or the app is offline or
// cannot answer (quiet). A click opens Today as the app shows it: the day's
// events, the tasks, This Evening, a box per task, and Open Dingen. A right
// click opens Dingen.
//
// The data comes from this plugin's own service (Service.qml), which the
// shell may load after this widget: until it is there the widget shows the
// loading state. Nothing here reaches into the host bar or shell beyond the
// PluginBarApi facade (`bar`).
Ui.BarWidget {
  id: root
  moduleName: "app.dingen.oma.plugin"

  readonly property string pluginId: "app.dingen.oma.plugin"
  // The PluginBarApi facade, the theme's font tokens and popup colours, read
  // untyped: they are QtObjects whose members tooling cannot see.
  readonly property var api: root.bar
  readonly property var fonts: Commons.Style.font
  readonly property var spacing: Commons.Style.spacing
  readonly property var popupColors: Commons.Color.popups

  readonly property var service: api && api.shell && typeof api.shell.serviceFor === "function"
    ? api.shell.serviceFor(root.pluginId) : null

  readonly property color barForeground: api ? api.barForeground : Commons.Color.foreground
  readonly property color foreground: popupColors.text
  readonly property color popupBackground: popupColors.background
  readonly property color muted: Commons.Util.alpha(root.foreground, 0.6)
  readonly property color urgent: api ? api.urgent : Commons.Color.urgent
  readonly property string fontFamily: api ? api.fontFamily : fonts.family

  // Omarchy 4.6+ sets the base BarWidget's underFullscreen when a fullscreen
  // window covers the bar. Read by name so 4.5, which has neither it nor the
  // bar facade's, still loads the widget; there this stays false.
  readonly property bool coveredByFullscreen: root["underFullscreen"] === true
    || (api ? api["underFullscreen"] === true : false)

  readonly property string status: service ? service.status : "loading"
  readonly property bool ready: status === "ready"
  readonly property bool canAdd: service ? service.canAdd === true : false
  readonly property int openCount: service ? service.openCount : 0
  readonly property int overdueCount: service ? service.overdueCount : 0
  readonly property bool offline: service ? service.offline === true : false
  readonly property var events: service ? service.events : []
  readonly property var projects: service ? service.projects : []
  readonly property var dayTasks: (service ? service.tasks : []).filter(function(t) { return !t.evening })
  readonly property var eveningTasks: (service ? service.tasks : []).filter(function(t) { return t.evening })
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  property bool popupOpen: false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function close() { root.popupOpen = false }

  function configureService() {
    if (root.service && typeof root.service.configure === "function") root.service.configure(root.settings)
  }

  onServiceChanged: configureService()
  onSettingsChanged: configureService()
  onCoveredByFullscreenChanged: if (coveredByFullscreen) root.close()

  function openDingen(taskId) {
    root.popupOpen = false
    if (root.service) root.service.openApp(taskId)
  }

  function togglePopup() {
    root.popupOpen = !root.popupOpen
    if (root.popupOpen && root.service) root.service.refresh()
  }

  function tooltip() {
    if (root.popupOpen) return ""
    switch (root.status) {
    case "missing": return strings.t("tooltip.missing")
    case "signedOut": return strings.t("tooltip.signedOut")
    case "unsupported": return strings.t("tooltip.unsupported")
    case "error": return strings.t("tooltip.error")
    case "loading": return strings.t("tooltip.loading")
    }
    var parts = [root.openCount > 0
      ? strings.tn("tooltip.open", root.openCount).arg(Commons.I18n.formatNumber(root.openCount))
      : strings.t("tooltip.none")]
    if (root.overdueCount > 0)
      parts.push(strings.tn("tooltip.overdue", root.overdueCount).arg(Commons.I18n.formatNumber(root.overdueCount)))
    if (root.offline) parts.push(strings.t("tooltip.offline"))
    return parts.join(" · ") + "\n" + strings.t("tooltip.hint")
  }

  function eventTime(ev) {
    if (ev.allDay || !ev.start) return strings.t("allDay")
    return ev.start.toLocaleTimeString(root.locale, Locale.ShortFormat)
  }

  function taskMeta(task) {
    var parts = []
    if (task.project !== "") parts.push(task.project)
    else if (task.area !== "") parts.push(task.area)
    if (task.checklist) parts.push(task.checklist.done + "/" + task.checklist.total)
    for (let i = 0; i < task.tags.length && i < 3; i++) parts.push("#" + task.tags[i])
    return parts.join(" · ")
  }

  // The reminder and the repeat mark, before the rest of the meta line.
  function taskMarks(task) {
    var parts = []
    if (task.reminder !== "") {
      let at = new Date(Model.dayKey(new Date()) + "T" + task.reminder)
      parts.push("󰀠 " + (isNaN(at.getTime()) ? task.reminder : at.toLocaleTimeString(root.locale, Locale.ShortFormat)))
    }
    if (task.repeats) parts.push("󰑖")
    return parts.join("  ")
  }

  function offlineText() {
    var synced = root.service ? root.service.lastSynced : null
    if (!synced) return strings.t("offline")
    var sameDay = Model.dayKey(synced) === Model.dayKey(new Date())
    var when = sameDay ? synced.toLocaleTimeString(root.locale, Locale.ShortFormat)
      : synced.toLocaleDateString(root.locale, "d MMM") + " " + synced.toLocaleTimeString(root.locale, Locale.ShortFormat)
    return strings.t("offlineSince").arg(when)
  }

  function addNote(state) {
    switch (String(state || "")) {
    case "adding": return strings.t("add.adding")
    case "added": return strings.t("add.added").arg(root.service ? root.service.lastAdded : "")
    case "unsupported": return strings.t("add.unsupported")
    case "signed-out": return strings.t("signedOutTitle")
    case "replica": return strings.t("replica")
    case "keyring": return strings.t("keyring")
    case "failed": return strings.t("add.failed")
    }
    return ""
  }

  function errorText(code) {
    switch (String(code || "")) {
    case "": return ""
    case "not-found": return strings.t("action.notFound")
    case "signed-out": return strings.t("signedOutTitle")
    case "replica": return strings.t("replica")
    case "keyring": return strings.t("keyring")
    default: return strings.t("action.failed")
    }
  }

  function deadlineText(task) {
    if (task.overdue) return strings.t("overdue")
    if (task.deadline === "") return ""
    if (task.deadline === Model.dayKey(new Date())) return strings.t("dueToday")
    var d = new Date(task.deadline + "T12:00:00")
    return strings.t("deadline").arg(d.toLocaleDateString(root.locale, "d MMM"))
  }

  // `omarchy-shell app.dingen.oma.plugin toggle` (or open, close,
  // refresh, add <title>): for a keybind or a script.
  Commons.ShellIpc {
    target: root.pluginId
    function toggle(): void { root.togglePopup() }
    function open(): void { if (!root.popupOpen) root.togglePopup() }
    function close(): void { root.close() }
    function refresh(): void { if (root.service) root.service.refresh() }
    // Adds a task to the Inbox, as Enter in the panel's field does.
    function add(title: string): bool { return root.service ? root.service.add(title) : false }
  }

  // ---------------------------------------------------------------- bar
  Ui.BarIconButton {
    id: button
    bar: root.bar
    // Content keeps to the edge the bar holds still while the widget grows.
    x: root.vertical || root.fixedEdge === "center" ? Math.round((root.width - width) / 2)
      : root.fixedEdge === "end" ? root.width - width : 0
    y: !root.vertical || root.fixedEdge === "center" ? Math.round((root.height - height) / 2)
      : root.fixedEdge === "end" ? root.height - height : 0
    text: "󰄲"
    // On a vertical bar the count would widen the bar; it rides as a badge.
    labelText: !root.vertical && root.ready && root.openCount > 0 ? Commons.I18n.formatNumber(root.openCount) : ""
    active: root.popupOpen
    tooltipText: root.tooltip()
    onPressed: function(b) {
      if (b === Qt.RightButton) root.openDingen()
      else root.togglePopup()
    }
  }

  Text {
    id: badge
    visible: root.vertical && root.ready && root.openCount > 0
    textFormat: Text.PlainText
    text: root.openCount > 99 ? "99+" : Commons.I18n.formatNumber(root.openCount)
    color: root.barForeground
    font.family: root.fontFamily
    font.pixelSize: root.fonts.caption
    font.bold: true
    anchors.right: button.right
    anchors.bottom: button.bottom
    anchors.rightMargin: Commons.Style.space(1)
  }

  // Overdue: the urgent colour. Offline or no answer: a quiet dot.
  Rectangle {
    readonly property bool warn: root.ready && root.overdueCount > 0
    readonly property bool quiet: root.offline || root.status === "error" || root.status === "signedOut"
    visible: warn || quiet
    width: Commons.Style.space(5)
    height: width
    radius: width / 2
    color: warn ? root.urgent : Commons.Util.alpha(root.barForeground, 0.55)
    anchors.top: button.top
    anchors.right: button.right
    anchors.topMargin: Commons.Style.space(root.vertical ? 4 : 5)
    anchors.rightMargin: Commons.Style.space(root.vertical ? 4 : 2)
  }

  // ---------------------------------------------------------- the panel
  component PlainText: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: root.fonts.body
    elide: Text.ElideRight
  }

  component SectionHeading: Item {
    id: heading
    property string label: ""
    property string glyph: ""
    property bool rule: false
    width: parent ? parent.width : 0
    height: headingText.implicitHeight + Commons.Style.space(rule ? 14 : 8)

    Rectangle {
      visible: heading.rule
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.topMargin: Commons.Style.space(4)
      height: Math.max(1, Commons.Style.space(1))
      color: Commons.Util.alpha(root.foreground, 0.15)
    }

    PlainText {
      id: glyphText
      visible: heading.glyph !== ""
      text: heading.glyph
      color: Commons.Color.accent
      anchors.left: parent.left
      anchors.leftMargin: Commons.Style.space(8)
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Commons.Style.space(3)
    }

    PlainText {
      id: headingText
      text: heading.label
      color: heading.rule ? root.foreground : root.muted
      font.pixelSize: root.fonts.bodySmall
      font.bold: true
      anchors.left: glyphText.visible ? glyphText.right : parent.left
      anchors.leftMargin: Commons.Style.space(glyphText.visible ? 6 : 8)
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Commons.Style.space(3)
    }
  }

  component EventRow: Item {
    id: eventRow
    required property var modelData
    width: parent ? parent.width : 0
    height: Math.max(eventTitle.implicitHeight, eventTimeText.implicitHeight) + Commons.Style.space(8)

    Rectangle {
      id: eventBar
      anchors.left: parent.left
      anchors.leftMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Commons.Style.space(3)
      height: parent.height - Commons.Style.space(10)
      radius: width / 2
      color: eventRow.modelData.color !== "" ? eventRow.modelData.color : Commons.Color.accent
    }

    PlainText {
      id: eventTimeText
      anchors.left: eventBar.right
      anchors.leftMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Commons.Style.space(52)
      text: root.eventTime(eventRow.modelData)
      color: root.muted
      font.pixelSize: root.fonts.bodySmall
    }

    PlainText {
      id: eventTitle
      anchors.left: eventTimeText.right
      anchors.leftMargin: Commons.Style.space(4)
      anchors.right: parent.right
      anchors.rightMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: eventRow.modelData.location !== ""
        ? eventRow.modelData.title + " · " + eventRow.modelData.location : eventRow.modelData.title
    }
  }

  component TaskRow: Ui.BorderSurface {
    id: taskRow
    required property var modelData
    readonly property bool done: modelData.done === true
    readonly property string meta: root.taskMeta(modelData)
    readonly property string due: root.deadlineText(modelData)
    readonly property string marks: root.taskMarks(modelData)

    width: parent ? parent.width : 0
    height: Math.max(Commons.Style.space(30), textColumn.implicitHeight + Commons.Style.space(10))
    radius: root.spacing.labelGap
    color: rowMouse.containsMouse ? Commons.Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent"

    // The box: an empty circle; checked, a filled one with a check.
    Rectangle {
      id: box
      anchors.left: parent.left
      anchors.leftMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Commons.Style.space(16)
      height: width
      radius: width / 2
      color: taskRow.done ? Commons.Color.accent : "transparent"
      border.width: taskRow.done ? 0 : Math.max(1, Commons.Style.space(1.5))
      border.color: taskRow.modelData.overdue ? root.urgent : Commons.Util.alpha(root.foreground, 0.55)
      Behavior on color { ColorAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic } }

      PlainText {
        anchors.centerIn: parent
        visible: taskRow.done
        text: "󰄬"
        color: root.popupBackground
        font.pixelSize: root.fonts.bodySmall
        font.bold: true
      }

      MouseArea {
        anchors.fill: parent
        anchors.margins: -Commons.Style.space(6)
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.service) root.service.toggle(taskRow.modelData.id)
      }
    }

    Column {
      id: textColumn
      anchors.left: box.right
      anchors.leftMargin: Commons.Style.space(10)
      anchors.right: parent.right
      anchors.rightMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Commons.Style.space(1)

      PlainText {
        width: parent.width
        text: taskRow.modelData.title
        color: taskRow.done ? root.muted : root.foreground
        font.strikeout: taskRow.done
      }

      Row {
        visible: taskRow.meta !== "" || taskRow.due !== "" || taskRow.marks !== ""
        spacing: Commons.Style.space(8)
        width: parent.width

        PlainText {
          id: dueText
          visible: taskRow.due !== ""
          text: taskRow.due
          color: taskRow.modelData.overdue ? root.urgent : root.muted
          font.pixelSize: root.fonts.caption
        }

        PlainText {
          id: marksText
          visible: taskRow.marks !== ""
          text: taskRow.marks
          color: root.muted
          font.pixelSize: root.fonts.caption
        }

        PlainText {
          visible: taskRow.meta !== ""
          width: Math.max(0, Math.min(implicitWidth, parent.width
            - (dueText.visible ? dueText.width + parent.spacing : 0)
            - (marksText.visible ? marksText.width + parent.spacing : 0)))
          text: taskRow.meta
          color: root.muted
          font.pixelSize: root.fonts.caption
        }
      }
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      anchors.leftMargin: box.x + box.width + Commons.Style.space(6)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      // The title opens the task in Dingen.
      onClicked: root.openDingen(taskRow.modelData.id)
    }
  }

  // A project planned for today: a ring, its title and its area. A click
  // opens Dingen on Today.
  component ProjectRow: Ui.BorderSurface {
    id: projectRow
    required property var modelData
    width: parent ? parent.width : 0
    height: Math.max(Commons.Style.space(30), projectTitle.implicitHeight + Commons.Style.space(10))
    radius: root.spacing.labelGap
    color: projectMouse.containsMouse ? Commons.Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent"

    Rectangle {
      id: ring
      anchors.left: parent.left
      anchors.leftMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Commons.Style.space(16)
      height: width
      radius: width / 2
      color: "transparent"
      border.width: Math.max(1, Commons.Style.space(2))
      border.color: Commons.Color.accent
    }

    PlainText {
      id: projectTitle
      anchors.left: ring.right
      anchors.leftMargin: Commons.Style.space(10)
      anchors.right: projectArea.left
      anchors.rightMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: projectRow.modelData.title
      font.bold: true
    }

    PlainText {
      id: projectArea
      anchors.right: parent.right
      anchors.rightMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, parent.width / 3)
      text: projectRow.modelData.area
      color: root.muted
      font.pixelSize: root.fonts.caption
    }

    MouseArea {
      id: projectMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.openDingen()
    }
  }

  component ActionRow: Ui.BorderSurface {
    id: actionRow
    property string label: ""
    property string glyph: ""
    signal activated()
    width: parent ? parent.width : 0
    height: actionLabel.implicitHeight + Commons.Style.space(12)
    radius: root.spacing.labelGap
    color: actionMouse.containsMouse ? Commons.Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent"

    PlainText {
      id: actionGlyph
      anchors.left: parent.left
      anchors.leftMargin: Commons.Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: actionRow.glyph
      color: Commons.Color.accent
    }

    PlainText {
      id: actionLabel
      anchors.left: actionGlyph.right
      anchors.leftMargin: Commons.Style.space(10)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: actionRow.label
    }

    MouseArea {
      id: actionMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: actionRow.activated()
    }
  }

  // A KeyboardPanel rather than a PopupCard: it takes the keyboard when it
  // opens, so a keybind (IPC toggle) opens straight into the Add field.
  Ui.KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    centerOnBar: false
    open: root.popupOpen && !root.coveredByFullscreen
    focusTarget: addField.visible ? addField : null
    contentWidth: popup.fittedContentWidth(Commons.Style.space(340))
    contentHeight: popup.fittedContentHeight(list.implicitHeight, Commons.Style.space(620))

    Flickable {
      anchors.fill: parent
      contentWidth: width
      contentHeight: list.implicitHeight
      interactive: contentHeight > height
      clip: interactive
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: list
        width: parent.width
        spacing: Commons.Style.space(2)

        // Head: Today and the date.
        Item {
          width: parent.width
          height: title.implicitHeight + Commons.Style.space(8)

          PlainText {
            id: title
            anchors.left: parent.left
            anchors.leftMargin: Commons.Style.space(8)
            anchors.top: parent.top
            text: strings.t("title")
            font.pixelSize: root.fonts.heading
            font.bold: true
          }

          PlainText {
            anchors.right: parent.right
            anchors.rightMargin: Commons.Style.space(8)
            anchors.left: title.right
            anchors.leftMargin: Commons.Style.space(12)
            anchors.baseline: title.baseline
            horizontalAlignment: Text.AlignRight
            text: new Date().toLocaleDateString(root.locale, "dddd d MMMM")
            color: root.muted
            font.pixelSize: root.fonts.bodySmall
          }
        }

        // Quick entry: Enter adds the text to the Inbox and leaves the field
        // empty and focused for the next one.
        Item {
          visible: root.ready
          width: parent.width
          height: addField.height + Commons.Style.space(8)

          Ui.TextField {
            id: addField
            x: Commons.Style.space(4)
            y: Commons.Style.space(2)
            width: parent.width - Commons.Style.space(8)
            enabled: root.canAdd
            foreground: root.foreground
            font.family: root.fontFamily
            font.pixelSize: root.fonts.body
            placeholderText: root.canAdd ? strings.t("add.placeholder") : strings.t("add.unsupported")
            maximumLength: Model.MAX_TITLE
            Keys.onEscapePressed: function(event) { root.close(); event.accepted = true }
            onAccepted: {
              if (root.service && root.service.add(addField.text)) addField.clear()
              addField.forceActiveFocus()
            }
          }
        }

        PlainText {
          id: addNote
          readonly property string addState: root.service ? root.service.addState : ""
          visible: root.ready && text !== ""
          x: Commons.Style.space(8)
          width: parent.width - Commons.Style.space(16)
          text: root.addNote(addState)
          color: addState === "added" || addState === "adding" ? root.muted : root.urgent
          font.pixelSize: root.fonts.caption
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          // A title that could not be added goes back into an empty field.
          onAddStateChanged: {
            var failed = addState !== "" && addState !== "adding" && addState !== "added"
            if (failed && addField.text === "" && root.service) addField.text = root.service.failedTitle
          }
        }

        PlainText {
          visible: root.ready && root.offline
          width: parent.width - Commons.Style.space(16)
          x: Commons.Style.space(8)
          text: root.offlineText()
          color: root.muted
          font.pixelSize: root.fonts.caption
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        // States without a Today.
        Column {
          visible: !root.ready
          width: parent.width
          spacing: Commons.Style.space(4)
          topPadding: Commons.Style.space(6)
          bottomPadding: Commons.Style.space(6)

          PlainText {
            x: Commons.Style.space(8)
            width: parent.width - Commons.Style.space(16)
            font.bold: true
            color: root.muted
            text: root.status === "missing" ? strings.t("missingTitle")
              : root.status === "unsupported" ? strings.t("unsupportedTitle")
              : root.status === "signedOut" ? strings.t("signedOutTitle")
              : root.status === "error" ? strings.t("errorTitle")
              : strings.t("loading")
          }

          PlainText {
            x: Commons.Style.space(8)
            width: parent.width - Commons.Style.space(16)
            visible: text !== ""
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            color: root.muted
            font.pixelSize: root.fonts.bodySmall
            text: root.status === "missing" ? strings.t("missingText")
              : root.status === "unsupported" ? strings.t("unsupportedText")
              : root.status === "signedOut" ? strings.t("signedOutText")
              : root.status === "error" && root.service
                ? (root.service.lastError === "replica" ? strings.t("replica")
                  : root.service.lastError === "keyring" ? strings.t("keyring")
                  : root.service.lastError)
              : ""
          }
        }

        // Events of the day, on top.
        Repeater {
          model: root.ready ? root.events : []
          EventRow { width: list.width }
        }

        Item {
          visible: root.ready && root.events.length > 0 && (root.projects.length > 0 || root.dayTasks.length > 0 || root.eveningTasks.length > 0)
          width: parent.width
          height: Commons.Style.space(6)
        }

        Repeater {
          model: root.ready ? root.projects : []
          ProjectRow { width: list.width }
        }

        Repeater {
          model: root.ready ? root.dayTasks : []
          TaskRow { width: list.width }
        }

        SectionHeading {
          visible: root.ready && root.eveningTasks.length > 0
          width: list.width
          label: strings.t("evening")
          glyph: "󰖔"
          rule: true
        }

        Repeater {
          model: root.ready ? root.eveningTasks : []
          TaskRow { width: list.width }
        }

        // Nothing at all today.
        Column {
          visible: root.ready && root.events.length === 0 && root.projects.length === 0 && root.dayTasks.length === 0 && root.eveningTasks.length === 0
          width: parent.width
          spacing: Commons.Style.space(2)
          topPadding: Commons.Style.space(10)
          bottomPadding: Commons.Style.space(10)

          PlainText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("emptyTitle")
            color: root.muted
            font.bold: true
          }

          PlainText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("emptyText")
            color: root.muted
            font.pixelSize: root.fonts.bodySmall
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }

        PlainText {
          visible: root.service ? root.service.actionError !== "" : false
          x: Commons.Style.space(8)
          width: parent.width - Commons.Style.space(16)
          text: root.errorText(root.service ? root.service.actionError : "")
          color: root.urgent
          font.pixelSize: root.fonts.caption
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Ui.PanelSeparator {
          foreground: root.foreground
        }

        ActionRow {
          visible: root.status !== "missing"
          width: list.width
          glyph: "󰏌"
          label: strings.t("openDingen")
          onActivated: root.openDingen()
        }
      }
    }
  }
}
