#!/bin/sh
# Install or update the Booru SekaiPop plugin from this checkout.
set -eu

PLUGIN_ID=booru
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
CONFIG_HOME=${XDG_CONFIG_HOME:-"$HOME/.config"}
PLUGINS_DIR=${SEKAIPOP_PLUGINS_DIR:-"$CONFIG_HOME/sekaipop/plugins"}
DEST="$PLUGINS_DIR/$PLUGIN_ID"

say() { printf '%s\n' "$*"; }
die() { say "Error: $*" >&2; exit 1; }

[ -n "${HOME:-}" ] || die 'HOME is not set.'
[ -f "$SCRIPT_DIR/plugin.json" ] || die 'Run this script from the Booru repository; plugin.json is missing.'
command -v python3 >/dev/null 2>&1 || die 'python3 is required to apply the SekaiPop popup patch.'
command -v qs >/dev/null 2>&1 || die 'Quickshell (qs) was not found. Install SekaiPop/Quickshell first.'
command -v curl >/dev/null 2>&1 || die 'curl is required by Booru to fetch images and downloads.'

# Find SekaiPop's PluginPopup.qml. Override this when SekaiPop is installed elsewhere.
if [ -n "${SEKAIPOP_PLUGIN_POPUP:-}" ]; then
    POPUP_FILE=$SEKAIPOP_PLUGIN_POPUP
else
    POPUP_FILE=
    for candidate in \
        "$CONFIG_HOME/quickshell/sekaipop/modules/sekai/bar/PluginPopup.qml" \
        "$HOME/.config/quickshell/sekaipop/modules/sekai/bar/PluginPopup.qml" \
        "$CONFIG_HOME/sekaipop/modules/sekai/bar/PluginPopup.qml"; do
        if [ -f "$candidate" ]; then POPUP_FILE=$candidate; break; fi
    done
fi
[ -n "$POPUP_FILE" ] || die "Could not find SekaiPop's PluginPopup.qml. Set SEKAIPOP_PLUGIN_POPUP=/full/path/to/PluginPopup.qml and run again."
[ -f "$POPUP_FILE" ] || die "PluginPopup.qml does not exist: $POPUP_FILE"

# Never replace a real directory or a symlink owned by another checkout.
if [ -L "$DEST" ]; then
    CURRENT=$(readlink -f "$DEST" 2>/dev/null || true)
    [ "$CURRENT" = "$SCRIPT_DIR" ] || die "$DEST is already a symlink to another location ($CURRENT). Remove or move it manually first."
elif [ -e "$DEST" ]; then
    die "$DEST already exists and is not a symlink. Nothing was overwritten. Back it up or move it manually before installing."
fi

mkdir -p "$PLUGINS_DIR"
CREATED_LINK=0
if [ ! -L "$DEST" ]; then
    ln -s "$SCRIPT_DIR" "$DEST" || die "Could not create plugin link at $DEST"
    CREATED_LINK=1
fi

if ! python3 "$SCRIPT_DIR/apply-centered-patch.py" "$POPUP_FILE"; then
    if [ "$CREATED_LINK" -eq 1 ]; then rm -f "$DEST"; fi
    die 'The required centered-popup patch could not be applied. No existing plugin installation was changed.'
fi

say 'Reloading SekaiPop plugins...'
if ! qs -c sekaipop ipc call plugins reload; then
    say 'Warning: plugin reload failed. Restart SekaiPop or run: qs -c sekaipop ipc call plugins reload'
fi

say 'Enabling the Booru bar entry...'
if ! qs -c sekaipop ipc call plugins bar booru on; then
    say 'The plugin is installed, but automatic bar activation failed.'
    say 'Enable Booru in SekaiPop settings > Bar, or run: qs -c sekaipop ipc call plugins bar booru on'
fi

say ''
say 'Booru is installed/updated.'
say "Plugin: $DEST"
say "SekaiPop popup patch: $POPUP_FILE"
say 'API keys and plugin settings were not changed.'
say 'To update later: git pull, then run ./install.sh again.'
say 'To uninstall: run ./uninstall.sh from this repository.'
