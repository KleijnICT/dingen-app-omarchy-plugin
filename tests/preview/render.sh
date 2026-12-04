#!/bin/sh
# Renders the panel with the demo data to a PNG, offscreen: no compositor,
# no shell, nothing on screen. Usage: tests/preview/render.sh [out.png]
#
# The plugin's BarWidget.qml is copied to a temporary folder without its
# `import Quickshell` line (Quickshell's modules only load inside quickshell;
# the widget uses nothing from it) and rendered against the stand-in
# qs.Commons / qs.Ui modules in this folder.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=${1:-$root/preview.png}
case $out in /*) ;; *) out=$(pwd)/$out ;; esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
grep -v '^import Quickshell$' "$root/BarWidget.qml" > "$work/BarWidget.qml"
cp -r "$root/Model.js" "$root/i18n" "$work/"
QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1 QT_FORCE_STDERR_LOGGING=1 \
  "${QML:-/usr/lib/qt6/bin/qml}" -I "$here" "$here/main.qml" -- "$work/BarWidget.qml" "$out"
