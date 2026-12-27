# Changelog

## 1.0.0-rc.3

- Open Dingen works again when `dingen` is in `~/.local/bin`, where Dingen
  for Linux installs it. The plugin passed the bare name to `uwsm-app`, and
  uwsm's app daemon looks commands up in its own PATH
  (`/usr/local/bin:/usr/bin`), so it said `Command not found: "dingen"`. The
  plugin now passes the full path that `which` finds in the shell's PATH.
  With a `command` setting that has arguments, only its first word is
  resolved this way.
- README: after updating a copy installed by hand, restart the shell; a
  rescan rebuilds the plugin from the code the shell compiled before.

## 1.0.0-rc.2

- Adding a task sends the title on stdin (`dingen add --stdin`), never as a
  process argument. It needs Dingen for Linux 1.0.0-rc.2 (`add-stdin` in
  `commands`); with an older one the field asks you to update Dingen for
  Linux.
- The shell log gets only fixed codes and exit statuses, never the command
  line's stderr.
- All command output is bounded while it is read: 2 MiB for `today --json`,
  64 KiB for other answers, the first 16 KiB of stderr.

## 1.0.0-rc.1

- First release for the Omarchy plugin marketplace: today's count in the bar,
  the Today panel with events, tasks and This Evening, checking tasks off,
  adding to the Inbox, and Open Dingen. Works with Omarchy 4.5 and 4.6.
