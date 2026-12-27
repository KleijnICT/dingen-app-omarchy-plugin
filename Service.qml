import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// One poller for every bar on every monitor. It reads Today through the
// Dingen app's command line (`dingen today --json`) and checks tasks off or
// reopens them the same way (`dingen complete <id>`, `dingen reopen <id>`).
// It holds no token and signs nobody in: the app does that. Every command is
// an argv list, never a shell line, and each run has a deadline so a hung
// command cannot stop the refreshes.
Item {
  id: root

  // Set by the bar widget from its shell.json entry (configure()).
  property string command: "dingen"
  property int refreshIntervalSec: 120

  // "loading", "ready", "missing" (no dingen on PATH), "unsupported" (a
  // Dingen without the command line), "signedOut", "error".
  property string status: "loading"
  property string lastError: ""
  // "", or why the last check-off or reopen failed: "not-found",
  // "signed-out", "replica" or "failed".
  property string actionError: ""
  property bool offline: false
  property string account: ""
  property string date: ""
  property var events: []
  property var projects: []
  property var tasks: []
  property var lastSynced: null
  property string area: ""
  property double updatedAt: 0
  readonly property bool refreshing: whichProcess.running || todayProcess.running
  readonly property int openCount: Model.openCount(tasks)
  readonly property int overdueCount: Model.overdueCount(tasks)
  readonly property bool ready: status === "ready"

  // Quick entry (`dingen add --stdin`, the title on stdin, never in the
  // process arguments where other local processes could read it). canAdd only
  // when today --json lists "add-stdin" in `commands`; an older build is never
  // asked (one without `add` even reads the word as a plain start and brings
  // up its window), and the field says to update Dingen for Linux. addState:
  // "" | "adding" | "added" | "signed-out" | "replica" | "failed";
  // lastAdded: the title of the last task added.
  property var commands: null
  readonly property bool canAdd: ready && commands !== null && commands.indexOf("add-stdin") !== -1
  property string addState: ""
  property string lastAdded: ""
  // The title that could not be added, so the field can get it back.
  property string failedTitle: ""
  property var _addQueue: []

  // id -> time the check stops lingering (ms).
  property var lingering: ({})
  readonly property int lingerMs: 4000

  property var _queue: []
  property bool _installed: false
  // Absolute path of the command, as `which` found it in the shell's PATH.
  // uwsm-app starts apps from its daemon, whose PATH is bare (no
  // ~/.local/bin), so opening Dingen uses this path, not the bare name.
  property string _resolved: ""
  property bool _refreshAgain: false
  property string _today: Model.dayKey(new Date())

  function configure(settings) {
    var s = settings || {}
    var cmd = typeof s.command === "string" && s.command.trim() !== "" ? s.command.trim() : "dingen"
    var n = parseInt(String(s.refreshIntervalSec === undefined ? 120 : s.refreshIntervalSec), 10)
    if (!isFinite(n)) n = 120
    n = Math.max(30, Math.min(3600, n))
    var changed = cmd !== root.command
    root.command = cmd
    root.refreshIntervalSec = n
    if (changed) {
      root._installed = false
      root._resolved = ""
      root.refresh()
    }
  }

  function argv(extra) {
    var base = Model.argv(root.command)
    if (base.length === 0) base = ["dingen"]
    return base.concat(extra || [])
  }

  function refresh() {
    if (todayProcess.running || whichProcess.running) {
      root._refreshAgain = true
      return
    }
    if (!root._installed) {
      whichProcess.command = ["which", root.argv()[0]]
      whichProcess.running = true
    } else {
      todayProcess.command = root.argv(["today", "--json"])
      todayProcess.running = true
    }
    watchdog.restart()
  }

  function findTask(id) {
    for (let i = 0; i < root.tasks.length; i++) if (root.tasks[i].id === id) return i
    return -1
  }

  function setDone(id, done) {
    var i = findTask(id)
    if (i < 0) return
    var next = root.tasks.slice()
    var copy = {}
    for (let k in next[i]) copy[k] = next[i][k]
    copy.done = done
    next[i] = copy
    root.tasks = next
  }

  function setLingering(id, on) {
    var next = ({})
    for (let k in root.lingering) if (k !== id) next[k] = root.lingering[k]
    if (on) next[id] = Date.now() + root.lingerMs
    root.lingering = next
    lingerTimer.running = Object.keys(next).length > 0
  }

  // A click on a task's box: check it off, or reopen it while it lingers.
  function toggle(id) {
    if (!root.ready || !Model.isId(id)) return
    var i = findTask(id)
    if (i < 0) return
    if (root.tasks[i].done) reopen(id)
    else complete(id)
  }

  function complete(id) {
    setDone(id, true)
    setLingering(id, true)
    enqueue("complete", id)
  }

  function reopen(id) {
    setDone(id, false)
    setLingering(id, false)
    enqueue("reopen", id)
  }

  function enqueue(verb, id) {
    root._queue = root._queue.concat([{ verb: verb, id: id }])
    runNext()
  }

  function runNext() {
    if (actionProcess.running || root._queue.length === 0) return
    var next = root._queue[0]
    root._queue = root._queue.slice(1)
    actionProcess.current = next
    actionProcess.command = root.argv([next.verb, next.id])
    actionProcess.running = true
    actionWatchdog.restart()
  }

  // `dingen open today` brings the window up on Today, `dingen open task
  // <id>` on one task. A Dingen without the command line would read those
  // words as files, so it gets `dingen` alone, which presents its window.
  function openApp(taskId) {
    if (root.status === "missing") return
    var args
    if (!root.ready) args = root.argv([])
    else if (Model.isId(taskId)) args = root.argv(["open", "task", taskId])
    else args = root.argv(["open", "today"])
    if (root._resolved !== "") args[0] = root._resolved
    Quickshell.execDetached(["uwsm-app", "--"].concat(args))
  }

  // Adds a task with this title to the Inbox. Returns false when there is
  // nothing to add or the app cannot take it.
  function add(title) {
    var clean = Model.captureTitle(title)
    if (clean === "" || !root.canAdd) return false
    root._addQueue = root._addQueue.concat([clean])
    root.addState = "adding"
    runNextAdd()
    return true
  }

  function runNextAdd() {
    if (addProcess.running || root._addQueue.length === 0) return
    addProcess.title = root._addQueue[0]
    root._addQueue = root._addQueue.slice(1)
    // The title goes to stdin once the process runs (onStarted).
    addProcess.command = root.argv(["add", "--stdin"])
    addProcess.running = true
    addWatchdog.restart()
  }

  function addErrorCode(exitCode, stdout, stderr) {
    var code = ""
    try { code = String(JSON.parse(stdout).error || "") } catch (e) { code = "" }
    if (code === "signed-out" || exitCode === 3) return "signed-out"
    if (code === "replica" || exitCode === 1) return "replica"
    return "failed"
  }

  function actionErrorCode(exitCode, stdout) {
    var code = ""
    try { code = String(JSON.parse(stdout).error || "") } catch (e) { code = "" }
    if (code === "not-found" || exitCode === 4) return "not-found"
    if (code === "signed-out" || exitCode === 3) return "signed-out"
    if (code === "replica") return "replica"
    return "failed"
  }

  function looksSignedOut(textValue) {
    return /signed[- ]out|not signed in|sign in first/i.test(String(textValue || ""))
  }

  function looksUnsupported(textValue) {
    return /unknown option|unrecognized|can ?not open files|usage:/i.test(String(textValue || ""))
  }

  function applyToday(stdout, stderr, exitCode, failure) {
    var parsed = failure ? { ok: false, signedOut: false, error: "output too large" } : Model.parseToday(stdout)
    if (parsed.ok && exitCode === 0) {
      root.tasks = Model.mergeLingering(parsed.tasks, root.tasks, root.lingering)
      root.events = parsed.events
      root.projects = parsed.projects
      root.lastSynced = parsed.lastSynced
      root.area = parsed.area
      root.commands = parsed.commands
      root.offline = parsed.offline
      root.account = parsed.account
      root.date = parsed.date
      root.updatedAt = Date.now()
      root.lastError = ""
      root.status = "ready"
      return
    }
    if (parsed.signedOut || exitCode === 3 || looksSignedOut(stderr)) {
      root.status = "signedOut"
    } else if (looksUnsupported(stderr) || looksUnsupported(stdout)) {
      root.status = "unsupported"
    } else {
      root.status = "error"
      root.lastError = Model.text(parsed.error && stdout !== "" ? parsed.error : (stderr || parsed.error), 140)
    }
    root.events = []
    root.projects = []
    root.tasks = []
    root.lingering = ({})
  }

  Timer {
    id: refreshTimer
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  // A new day while the shell runs: read Today again at once.
  Timer {
    interval: 60000
    repeat: true
    running: true
    onTriggered: {
      var today = Model.dayKey(new Date())
      if (today !== root._today) {
        root._today = today
        root.refresh()
      }
    }
  }

  // Ends the lingering of checked-off tasks: they leave the list, and the
  // list is read again.
  Timer {
    id: lingerTimer
    interval: 250
    repeat: true
    running: false
    onTriggered: {
      var now = Date.now()
      var keep = ({})
      var gone = ({})
      var any = false
      for (let id in root.lingering) {
        if (root.lingering[id] > now) keep[id] = root.lingering[id]
        else { gone[id] = true; any = true }
      }
      if (!any) return
      root.lingering = keep
      root.tasks = root.tasks.filter(function(t) { return !gone[t.id] })
      lingerTimer.running = Object.keys(keep).length > 0
      root.refresh()
    }
  }

  // Any read still running after 20 s is stopped, so the next tick starts
  // clean.
  Timer {
    id: watchdog
    interval: 20000
    repeat: false
    onTriggered: {
      if (whichProcess.running) whichProcess.running = false
      if (todayProcess.running) todayProcess.running = false
    }
  }

  Timer {
    id: actionWatchdog
    interval: 20000
    repeat: false
    onTriggered: if (actionProcess.running) actionProcess.running = false
  }

  Timer {
    id: addWatchdog
    interval: 20000
    repeat: false
    onTriggered: if (addProcess.running) addProcess.running = false
  }

  // "added" shows for a moment, then the field is just a field again.
  Timer {
    id: addStateTimer
    interval: 2500
    repeat: false
    onTriggered: if (root.addState === "added") root.addState = ""
  }

  Timer {
    id: actionErrorTimer
    interval: 5000
    repeat: false
    onTriggered: root.actionError = ""
  }

  BoundedProcess {
    id: whichProcess
    outLimit: 4096
    onExited: function(exitCode) {
      root._installed = exitCode === 0
      root._resolved = exitCode === 0 && !whichProcess.overflow ? Model.absolutePath(whichProcess.out) : ""
      if (!root._installed) {
        root.status = "missing"
        root.events = []
        root.projects = []
        root.tasks = []
        return
      }
      todayProcess.command = root.argv(["today", "--json"])
      todayProcess.running = true
      watchdog.restart()
    }
  }

  BoundedProcess {
    id: todayProcess
    outLimit: Model.MAX_INPUT
    onExited: function(exitCode) {
      watchdog.stop()
      if (todayProcess.overflow) root.applyToday("", "", -1, "too-large")
      else root.applyToday(todayProcess.out, todayProcess.err, exitCode)
      if (root._refreshAgain) {
        root._refreshAgain = false
        Qt.callLater(root.refresh)
      }
    }
  }

  BoundedProcess {
    id: addProcess
    property string title: ""
    outLimit: Model.MAX_ANSWER
    stdinEnabled: true
    onStarted: {
      // One line, then end of input: the app reads the title from stdin.
      addProcess.write(addProcess.title + "\n")
      addProcess.stdinEnabled = false
    }
    onExited: function(exitCode) {
      addWatchdog.stop()
      addProcess.stdinEnabled = true
      var stdout = addProcess.overflow ? "" : addProcess.out
      var stderr = addProcess.err
      var answer = null
      try { answer = JSON.parse(stdout) } catch (e) { answer = null }
      if (exitCode === 0 && answer && answer.ok === true) {
        // The title as Dingen saved it, when it says.
        let saved = typeof answer.title === "string" ? Model.text(answer.title) : ""
        root.lastAdded = saved !== "" ? saved : addProcess.title
        if (root._addQueue.length === 0) {
          root.addState = "added"
          addStateTimer.restart()
        }
      } else {
        let code = root.addErrorCode(exitCode, stdout, stderr)
        root.failedTitle = addProcess.title
        root.addState = code
        root._addQueue = []
        // Only the fixed code and exit status: stderr can hold task or
        // account data, so it never goes to the shell log.
        console.warn("dingen-today: add failed:", code, "exit", exitCode)
      }
      root.runNextAdd()
    }
  }

  BoundedProcess {
    id: actionProcess
    property var current: null
    outLimit: Model.MAX_ANSWER
    onExited: function(exitCode) {
      actionWatchdog.stop()
      var done = actionProcess.current
      actionProcess.current = null
      if (exitCode !== 0 && done) {
        // Put the box back the way the app has it.
        if (done.verb === "complete") {
          root.setLingering(done.id, false)
          root.setDone(done.id, false)
        }
        root.actionError = actionProcess.overflow ? "failed" : root.actionErrorCode(exitCode, actionProcess.out)
        console.warn("dingen-today:", done.verb, "failed:", root.actionError, "exit", exitCode)
        actionErrorTimer.restart()
        root.refresh()
      }
      root.runNext()
    }
  }

  // A process whose output is read as it arrives and bounded while it is
  // read: stdout past outLimit bytes (UTF-8) stops the process and sets
  // overflow before anything is parsed; stderr is kept to its first
  // errLimit bytes and the rest is dropped.
  component BoundedProcess: Process {
    id: proc
    property int outLimit: Model.MAX_ANSWER
    property int errLimit: Model.MAX_STDERR
    property string out: ""
    property string err: ""
    property int outBytes: 0
    property int errBytes: 0
    property bool overflow: false
    running: false

    function reset() {
      proc.out = ""
      proc.err = ""
      proc.outBytes = 0
      proc.errBytes = 0
      proc.overflow = false
    }

    onRunningChanged: if (running) reset()

    stdout: SplitParser {
      splitMarker: ""
      onRead: function(data) {
        if (proc.overflow) return
        var n = Model.utf8Length(data)
        if (proc.outBytes + n > proc.outLimit) {
          proc.overflow = true
          proc.out = ""
          proc.running = false
          return
        }
        proc.outBytes += n
        proc.out += data
      }
    }

    stderr: SplitParser {
      splitMarker: ""
      onRead: function(data) {
        if (proc.errBytes >= proc.errLimit) return
        var kept = Model.utf8Prefix(data, proc.errLimit - proc.errBytes)
        proc.errBytes += Model.utf8Length(kept)
        proc.err += kept
      }
    }
  }
}
