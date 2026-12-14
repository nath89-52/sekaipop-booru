#!/bin/sh
# Remove this checkout's Booru plugin link and revert its SekaiPop popup patch.
set -eu

PLUGIN_ID=booru
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
CONFIG_HOME=${XDG_CONFIG_HOME:-"$HOME/.config"}
PLUGINS_DIR=${SEKAIPOP_PLUGINS_DIR:-"$CONFIG_HOME/sekaipop/plugins"}
DEST="$PLUGINS_DIR/$PLUGIN_ID"

say() { printf '%s\n' "$*"; }
die() { say "Error: $*" >&2; exit 1; }

if [ -L "$DEST" ]; then
    CURRENT=$(readlink -f "$DEST" 2>/dev/null || true)
    [ "$CURRENT" = "$SCRIPT_DIR" ] || die "$DEST points to another checkout ($CURRENT); refusing to remove it."
    rm -- "$DEST"
    say 'Removed the Booru plugin link.'
elif [ -e "$DEST" ]; then
    die "$DEST is not a symlink. It may be an older copied installation; refusing to delete user files. Remove it manually after making a backup."
else
    say 'No Booru plugin link found; continuing with popup patch cleanup.'
fi

if [ -n "${SEKAIPOP_PLUGIN_POPUP:-}" ]; then
    POPUP_FILE=$SEKAIPOP_PLUGIN_POPUP
else
    POPUP_FILE=
    for candidate in \
        "$CONFIG_HOME/quickshell/sekaipop/modules/sekai/bar/PluginPopup.qml" \
        "$HOME/.config/quickshell/sekaipop/modules/sekai/bar/PluginPopup.qml" \
        "$CONFIG_HOME/sekaipop/modules/sekai/bar/PluginPopup.qml"; do
        if [ -f "$candidate" ] || [ -f "$candidate.booru-bak" ]; then POPUP_FILE=$candidate; break; fi
    done
fi

if [ -n "$POPUP_FILE" ] && [ -f "$POPUP_FILE.booru-bak" ]; then
    python3 "$SCRIPT_DIR/apply-centered-patch.py" --revert "$POPUP_FILE" || die 'Could not restore the original PluginPopup.qml.'
elif [ -n "$POPUP_FILE" ] && [ -f "$POPUP_FILE" ] && grep -q 'wantCentered' "$POPUP_FILE"; then
    say 'Warning: the popup appears patched, but its .booru-bak backup is missing.'
    say 'The shell file was left untouched. Restore it from your own backup or reinstall SekaiPop.'
else
    say 'No Booru popup patch backup found.'
fi

if command -v qs >/dev/null 2>&1; then
    qs -c sekaipop ipc call plugins reload >/dev/null 2>&1 || true
fi

say ''
say 'Booru was uninstalled.'
say 'Your API key files, plugin settings, downloads and image cache were kept.'
