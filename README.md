# Booru (SekaiPop plugin) 0.9.0

Search anime pictures from a bar popup. **Safe by default.** An NSFW switch (and, on Rule34, an
"Allow AI art" switch) sits in the popup's header; both are saved with the plugin's settings.

| Site | Needs | Notes |
|---|---|---|
| Danbooru | nothing (login + API key optional) | 2 tags per search without an account, and the safe filter uses one. A login + key also get past its Cloudflare protection. |
| Gelbooru | **API key + user id** | Gelbooru > account settings > Options. |
| yande.re | nothing | |
| Konachan | nothing | safe: the all-ages `konachan.net`. NSFW on: `konachan.com`. |
| Rule34 | **API key + user id** | rule34.xxx > Account > Options. Adult throughout: every rating, no NSFW switch (see below). |

## The switches

The popup's header shows one switch, which depends on the site:

- **NSFW** (Danbooru, Gelbooru, yande.re, Konachan). Off (default) = safe pictures only: the safe rating
  is in the request, a `rating:` typed by hand is dropped, and anything not positively rated safe is
  dropped again from the answer. On = every rating is shown, and the request carries no rating.
- **Allow AI art** (Rule34, in the same place). Rule34 has no NSFW switch: it shows every rating.
  Off (default) = posts tagged as AI generated are left out. The tags looked for: `ai`, `ai_generated`,
  `ai_assist`, `ai_assisted`, `ai_art`, `ai-created`, `stable_diffusion`, `novelai`, `midjourney` (the first
  five are also asked of the server as `-tag`). A post that carries none of them is kept, so this is only
  as good as the site's tagging.

Changing a switch searches again, so nothing from the other setting stays on screen. They are the
settings `nsfw` and `allowAi` (Settings > Booru > Search), so they keep across openings and restarts.
The two are independent of each other.

## What is never shown

Tags that name children or childlike characters (`loli`, `lolicon`, `shota`, `shotacon`, `toddlercon`,
`toddler`, `child`, `female_child`, `male_child`, `infant`, `underage`, `underage_sex`) are never shown, on
any site, in either mode: such a post is dropped from every answer, such a tag is never suggested, and a
search that asks for one is refused. This is not a setting. `-loli` and `-shota` are also asked of the
server where the site's tag limit leaves room (not Danbooru: a free account may search 2 tags only, so
there it is the answer that is filtered). It works by tag, so it is only as good as the sites' tagging.

## Use

Click a picture: it opens big in the card. Left / Right (or the arrows) go to the next one,
D downloads, Escape goes back to the grid. "Page" opens the post on the site. A picture not rated safe
carries a small NSFW mark; a video carries a play mark (its big picture is its thumbnail: "Page" plays it).

Download: the key in the corner of a picture, or in the viewer. Saved at full size as
`<site>-<post id>.<ext>`, by default in `~/Pictures/homework` (setting "Download folder"; `~` is your
home, the folder is made if it is not there). **A picture not rated safe is saved in a sub-folder named
`🌶️` of that folder** (`~/Pictures/homework/🌶️/`), the others directly in it.

## Install (or update)

Clone the repository, then run the installer:

```sh
git clone https://github.com/nath89-52/sekaipop-booru.git
cd sekaipop-booru
./install.sh
```

The installer checks for SekaiPop, `python3` and `curl`, installs the plugin as a symlink in
`~/.config/sekaipop/plugins/booru`, applies the required centered-popup patch to SekaiPop, reloads
plugins and tries to enable the bar entry. It refuses to overwrite an existing non-symlink plugin
folder. If your `PluginPopup.qml` is in a non-standard location, set `SEKAIPOP_PLUGIN_POPUP` to its
full path before running the installer.

To update, run `git pull` in the repository and then `./install.sh` again. To uninstall, run
`./uninstall.sh` from the repository. The uninstaller removes only this repository's plugin link
and restores the original `PluginPopup.qml` from its backup; API key files, settings, downloads
and cache are kept.

Open it from the bar entry, or bind a key to `qs -c sekaipop ipc call plugins popup booru`.

## Pictures that do not show (empty frames)

Every picture is fetched with `curl`, with the site as Referer, into `~/.cache/sekaipop-booru`
(safe to delete), at most 4 at a time, and shown from there: Qt's own loader sends no Referer, which some
sites turn away. If a frame stays empty anyway:

```sh
qs -c sekaipop log | grep booru       # "[booru] cannot show <address>" says which picture
```

If the address ends in `.webp`, Qt is missing its WebP reader: `sudo pacman -S qt6-imageformats`.

## Your keys and names

Three ways, the first one found wins (a saved file, then the shell's variables, then the field):

**1. Settings.** Plugin settings > Booru > Accounts: a field for the Gelbooru user id and key, the
Rule34 user id and key, the Danbooru login and key. Easiest, but the shell keeps
them as plain text in its settings and shows them in the field.

**2. set-key.sh**, from the plugin's folder. Files in `~/.config/sekaipop/booru/`, readable by you only;
the value is asked for (a key is typed hidden), so it stays out of your shell history.

```sh
cd ~/.config/sekaipop/plugins/booru
./set-key.sh                  # what is saved (never the values)
./set-key.sh rule34-user      # also: rule34-key  gelbooru-user  gelbooru-key  danbooru-login  danbooru-key
./set-key.sh --remove NAME
qs -c sekaipop ipc call plugins reload
```

**3. Import from expressive-pC.** They live in its own config (`~/.config/illogical-impulse/config.json`,
`sidebar.booru`), not in Hyprland. This copies them over without printing them; a name already saved is
kept (`--force` replaces it).

```sh
./set-key.sh --import                 # or --import PATH/config.json
```

The environment works too: `BOORU_RULE34_USER`, `BOORU_RULE34_KEY`, `BOORU_GELBOORU_USER`,
`BOORU_GELBOORU_KEY`, `BOORU_DANBOORU_LOGIN`, `BOORU_DANBOORU_KEY`.
A key is only ever sent to its own site. Without what a site needs, the popup says so instead of failing.

## Centered popup patch

The centered, wider popup is required for the intended Booru layout. The installer applies a small
patch to SekaiPop's `PluginPopup.qml`: plugins with `popupCentered: true` open centered and may be
up to 900 px wide. Before changing the file, the patch script saves the original as
`PluginPopup.qml.booru-bak` and refuses to modify an unrecognised version.

If SekaiPop replaces `PluginPopup.qml` during an update, run `./install.sh` again. To restore the
saved original manually, run:

```sh
python3 apply-centered-patch.py --revert /full/path/to/PluginPopup.qml
```

The installer detects the usual SekaiPop config locations. If yours is elsewhere, set
`SEKAIPOP_PLUGIN_POPUP=/full/path/to/PluginPopup.qml` when running the installer.

## Limits

- The live sites were never called from here: the tests use mocks, a local server and the real shell's
  manifest code. Rule34's request format (0-indexed `pid`, a plain JSON array, errors as a 200 with a text
  body, autocomplete on `autocomplete.php`) comes from expressive-pC's code and from client libraries,
  not from Rule34's own documentation page.
- The AI filter and the blocked-tag filter work by tag.
- Danbooru's free account allows 2 tags per search: with a typed tag and the safe rating that is the limit.

## Tests

```sh
node tests/booru_unit.js                                                      # the logic
QT_QPA_PLATFORM=offscreen qmltestrunner -input tests/tst_booru.qml -import tests/stubs   # Popup/Key/Toggle/Service in a QML engine
```
(`tests/stubs` stands in for Quickshell.Io, so the tests run without the shell.)
