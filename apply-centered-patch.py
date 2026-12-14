#!/usr/bin/env python3
"""Let a plugin's popup open in the middle of the screen (and be wider than 480).

SekaiPop's SekaiPopup already knows `centered`, the equalizer uses it, but PluginPopup.qml
never passes it on. This adds one rule to PluginPopup.qml: a plugin that declares a boolean
setting `popupCentered` and has it on gets a centered popup, up to 900 wide.

  python3 apply-centered-patch.py            patch ~/.config/quickshell/sekaipop
  python3 apply-centered-patch.py --revert   put the saved copy back
  python3 apply-centered-patch.py PATH       a PluginPopup.qml somewhere else

Safe to run twice. SekaiPop's own "Update now" replaces the file: run this again after it.
"""
import os, shutil, sys

CONFIG_HOME = os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config"))
DEFAULT = os.path.join(CONFIG_HOME, "quickshell/sekaipop/modules/sekai/bar/PluginPopup.qml")
OLD = "    contentWidth: Math.max(280, Math.min(480, slot.item ? slot.item.implicitWidth : 320))\n"
NEW = (
    "    // A plugin that declares a boolean setting `popupCentered` and has it on opens in the\n"
    "    // middle of the screen (SekaiPopup.centered) and may be wider (booru plugin patch).\n"
    "    readonly property bool wantCentered: !!root.st && root.st.settings.popupCentered === true\n"
    "    centered: root.wantCentered\n"
    "\n"
    "    contentWidth: Math.max(280, Math.min(root.wantCentered ? 900 : 480, slot.item ? slot.item.implicitWidth : 320))\n"
)
MARK = "wantCentered"


def main(argv):
    revert = "--revert" in argv
    args = [a for a in argv if not a.startswith("--")]
    path = args[0] if args else DEFAULT
    bak = path + ".booru-bak"

    if not os.path.isfile(path):
        print("PluginPopup.qml not found at " + path)
        print("Give its path as an argument.")
        return 1

    if revert:
        if not os.path.isfile(bak):
            print("No saved copy (" + bak + "): nothing to put back.")
            return 1
        shutil.copy2(bak, path)
        os.remove(bak)
        print("Put back the original PluginPopup.qml.")
        return 0

    text = open(path, encoding="utf-8").read()
    if MARK in text:
        print("Already patched. Nothing to do.")
        return 0
    if text.count(OLD) != 1:
        print("This PluginPopup.qml is not the one this patch was written for (the contentWidth line")
        print("is not there exactly once), so nothing was changed. SekaiPop may have been updated.")
        return 2

    shutil.copy2(path, bak)
    open(path, "w", encoding="utf-8").write(text.replace(OLD, NEW))
    print("Patched " + path)
    print("Saved the original as " + bak + " (python3 apply-centered-patch.py --revert puts it back).")
    print("Quickshell reloads by itself; if the popup is still under the bar, restart the shell.")
    return 0


sys.exit(main(sys.argv[1:]))
