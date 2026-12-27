# Dingen Today for Omarchy

An Omarchy shell plugin that puts your [Dingen](https://github.com/KleijnICT)
tasks for today in the bar.

- **In the bar:** a check icon with the number of tasks still open today. A
  red dot means a task is overdue. A quiet dot means Dingen is offline,
  signed out or not answering.
- **Click:** Today as the Dingen app shows it. The day's events come first,
  then the tasks, then *This Evening*. Each task has a box to check it off.
  A checked-off task stays for 4 seconds, and a second click on its box
  reopens it. **Open Dingen** is at the bottom.
- **Add to Inbox:** a field at the top of the panel. Type, press Enter, and
  the text becomes a task in Dingen's Inbox. The field empties and keeps
  focus for the next one, and a short line confirms it. Escape closes the
  panel.
- **Right click:** opens Dingen.

The plugin reads and changes tasks only through the Dingen app's own command
line. It holds no token, never signs in and never talks to a server itself.

Plugin id: `app.dingen.oma.plugin`. It needs Omarchy 4.5 or newer
and runs inside `omarchy-shell` (no second Quickshell process).

![Today in the panel, with demo data](preview.png)

## Dependencies

- **Omarchy 4.5+** (`omarchy-shell`).
- **Dingen for Linux 1.0.0-rc.2 or newer**, installed and signed in, for
  everything including adding tasks from the panel. Install it first, as
  [its README describes](https://github.com/KleijnICT/dingen-app-linux#installing),
  from the [releases page](https://github.com/KleijnICT/dingen-app-linux/releases).
  1.0.0-rc.1 also works for the count, the panel and checking tasks off, but
  it cannot read a title from stdin (`dingen add --stdin`, listed as
  `add-stdin`), so the Add field only asks you to update Dingen for Linux.
  See [The command line it uses](#the-command-line-it-uses). If `dingen` is
  missing, too old or signed out, the panel says so and changes nothing.
- `uwsm-app` (part of Omarchy), to open Dingen. The plugin passes it the full
  path that `which` finds for `dingen`, because uwsm starts apps with a PATH
  without `~/.local/bin`.
- For the tests only: `jq` and Node.js.

## Install

From the Omarchy plugin manager:

```sh
omarchy plugin add https://github.com/KleijnICT/dingen-app-omarchy-plugin --enable
```

By hand, as a copy (the shell refuses symlinked plugins), from a clone of
this repository in `dingen-app-omarchy-plugin`:

```sh
omarchy plugin validate dingen-app-omarchy-plugin
mkdir -p ~/.config/omarchy/plugins/app.dingen.oma.plugin
cp -r dingen-app-omarchy-plugin/{manifest.json,BarWidget.qml,Service.qml,Model.js,i18n,LICENSE,README.md} \
  ~/.config/omarchy/plugins/app.dingen.oma.plugin/
omarchy-shell shell rescanPlugins
omarchy plugin enable app.dingen.oma.plugin
```

The widget lands in `centerEnd`, next to the clock. To move it, use for example
`omarchy bar move app.dingen.oma.plugin --section right`.

## Usage and settings

| Setting              | Default  | What it does                                                                                          |
| -------------------- | -------- | ----------------------------------------------------------------------------------------------------- |
| `refreshIntervalSec` | `120`    | How often Today is read in the background (30–3600). Opening the panel always reads it again.         |
| `command`            | `dingen` | The Dingen executable, with fixed arguments if needed. It is split on spaces and run without a shell. |

Change them in Omarchy's bar settings, or in the widget's entry in
`~/.config/omarchy/shell.json`:

```json
{ "id": "app.dingen.oma.plugin", "refreshIntervalSec": 60 }
```

The plugin also reads Today again right after midnight and after every check,
when a checked-off task leaves the list. Every command has a 20-second
deadline, so the shell never waits on it.

The panel follows the Omarchy theme, a transparent bar, and top, bottom,
left or right bars. On a vertical bar the count is shown as a badge. It
follows the language picked in Omarchy; it ships English and Dutch.

### Keyboard

The plugin answers `omarchy-shell app.dingen.oma.plugin toggle`
(and `open`, `close`, `refresh`), so you can bind it to a key in
`~/.config/hypr/bindings.lua`, for example:

```lua
o.bind("SUPER + ALT + D", "Dingen Today", "omarchy-shell app.dingen.oma.plugin toggle")
```

Pick a key that is still free (`omarchy menu keybindings --print` lists the
ones in use). The panel opens with the keyboard in the Add field, so a keybind
is a quick capture: the key, the text, Enter, Escape.
`omarchy-shell app.dingen.oma.plugin add "Buy milk"` adds a task from a
script. Clicking a task's title opens that task in Dingen; clicking a project
opens Dingen on Today.

Before version 0.2.0 the plugin id was `io.github.kleijnict.dingen-today`.
Update a keybind or script that still uses it.

## The command line it uses

| Command                     | Expected                                                                                     |
| --------------------------- | -------------------------------------------------------------------------------------------- |
| `dingen today --json`       | Exit 0 and the JSON below. Not signed in: exit 3 or `{"error":"signed-out"}`.                |
| `dingen complete <task-id>` | Checks the task off. Exit 0 on success.                                                       |
| `dingen reopen <task-id>`   | Reopens it. Exit 0 on success.                                                                 |
| `dingen add --stdin`        | Adds a task to the Inbox with the title from stdin. Exit 0 with `{"version":1,"ok":true,"id":…,"title":…}`. |
| `dingen open today`         | Brings Dingen up on Today (`dingen open task <id>` on one task).                               |

```json
{
  "version": 1,
  "date": "2026-12-02",
  "account": "Name",
  "offline": false,
  "events": [{ "id": "…", "title": "…", "start": "2026-12-02T09:30:00+01:00", "end": "…", "allDay": false, "color": "#4f8fe8", "calendar": "Work" }],
  "tasks": [{ "id": "…", "title": "…", "evening": false, "overdue": false, "deadline": "2026-12-02", "project": "…", "area": "…", "checklist": { "done": 1, "total": 3 } }]
}
```

The full format, with `projects`, `tags`, `reminder`, `repeats`, `lastSynced`
and the error codes (exit 3 signed out, 4 no such task, 1 local data), is in
[docs/cli.md of Dingen for Linux](https://github.com/KleijnICT/dingen-app-linux/blob/main/docs/cli.md).
Tasks come in Today's own order. The plugin adds a task only when `today --json`
lists `add-stdin` in `commands`, and then sends the title on stdin, never as a
process argument (other local processes can read those). It never falls back to
an older form: without `add-stdin` the field only says to update Dingen for
Linux. Typed titles are made one line and cut at 500 characters.

Everything read is treated as untrusted. Output is read as it arrives and
bounded while it is read: `today --json` may be at most 2 MiB and any other
answer 64 KiB, or the command is stopped and nothing is parsed; of stderr only
the first 16 KiB are kept. At
most 100 events and 300 tasks are shown, texts are cut at 300 characters, task
ids must match `[A-Za-z0-9][A-Za-z0-9_-]*`, colours must be `#rrggbb`, and all
text is drawn as plain text, never as markup.

## Try it without an account

`tests/fake-dingen` stands in for the command line with demo data from
`tests/fixtures/today.json`. Its state is kept in
`$XDG_RUNTIME_DIR/dingen-today-fixture/`. Point the widget at it:

```json
{ "id": "app.dingen.oma.plugin", "command": "/path/to/dingen-app-omarchy-plugin/tests/fake-dingen" }
```

`env DINGEN_FAKE=offline /path/to/tests/fake-dingen` (or `signed-out`,
`error`, `empty`, `slow`) shows the other states; `no-add` and `no-stdin` act
as older builds, and `huge` answers more than the plugin reads.

## Development

```sh
omarchy plugin validate .
qmllint -I "$OMARCHY_PATH/shell" *.qml
node tests/model.test.mjs
```

Without Quickshell's virtual `qs` module on the import path, `qmllint` warns
that it cannot resolve `qs.Commons` and `qs.Ui`. Those warnings come from the
import path, not from the plugin's code. To lint with those modules resolved,
point a scratch directory's `qs/Commons` and `qs/Ui` at the folders in
`$OMARCHY_PATH/shell` and add it with a second `-I`. Do not put symlinks in
this repository.

`preview.png` is made with `tests/preview/render.sh`. It renders the real
`BarWidget.qml` offscreen (`QT_QPA_PLATFORM=offscreen`, Qt's `qml` tool) with
the demo data in `tests/preview/today.json`. Small stand-ins in
`tests/preview/qs/` replace Omarchy's `qs.Commons` and `qs.Ui`, using the stock
tokyo-night colours. Nothing appears on screen and no shell is needed. The
stand-ins approximate Omarchy's look; the real panel follows the theme you use.

## Update

Installed with `omarchy plugin add`: run `omarchy plugin update app.dingen.oma.plugin`.
Installed by hand: `git pull` in your clone, copy the files again as in Install,
then restart the shell with `omarchy restart shell` (or log in again). Do not
rely on `omarchy-shell shell rescanPlugins` or the reload after a file change:
the running shell rebuilds the plugin, but from the QML it compiled before, so
the old code keeps running until the shell restarts. A first install needs
only the rescan.

## Removal

```sh
omarchy plugin disable app.dingen.oma.plugin
omarchy plugin remove app.dingen.oma.plugin
```

Or by hand: disable it as above, then
`rm -r ~/.config/omarchy/plugins/app.dingen.oma.plugin` and run
`omarchy-shell shell rescanPlugins`. If you used the fake command line,
`rm -r "$XDG_RUNTIME_DIR/dingen-today-fixture"` removes its state. The plugin
leaves nothing else behind.

## Security

Safe by design: no network access, no downloads, and no files outside the
plugin's folder. No sudo or pkexec is required. The only write is the fake
command line's state in `$XDG_RUNTIME_DIR`. Commands are run as argument lists,
never through a shell, and task titles go to Dingen on stdin. The shell log
gets only fixed error codes and exit statuses, never the app's output, which
can hold task or account data.

## License

GPL-3.0-or-later, like the other Dingen apps. See [LICENSE](LICENSE).
