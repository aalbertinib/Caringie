#!/usr/bin/env bash
# Run Godot on this project without taking focus or covering other windows
# (for --shot*, --trailer and other windowed test runs): a temporary
# override.cfg opens the main window unfocused, centred on another monitor
# (main.gd moves it off-screen when there is a single monitor).
# Usage: GODOT=/path/to/godot tools/godot_quiet.sh -- --shot
# shortcut: a game launched from this folder while it runs gets the same
# window (unfocusable); fine for dev runs, not for playing at the same time.
set -u
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.." || exit 1
if [ -e override.cfg ]; then
	echo "override.cfg already exists here: not touching it." >&2
	exit 1
fi
trap 'rm -f override.cfg' EXIT
# QUIET_SCREEN: Godot's index of the monitor to open on (default 1, the second one)
printf '[display]\nwindow/size/no_focus=true\nwindow/size/initial_position_type=3\nwindow/size/initial_screen=%s\n' "${QUIET_SCREEN:-1}" > override.cfg
"$GODOT" --path . "$@"
