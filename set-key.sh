#!/bin/sh
# Save a key or a name the Booru plugin needs, where the plugin reads it.
#
#   ./set-key.sh                 what is saved (never the values)
#   ./set-key.sh gelbooru-key    asks for the value (a key is typed hidden)
#   ./set-key.sh --import        take them from expressive-pC / illogical-impulse's config.json
#   ./set-key.sh --remove NAME   forget one
#
# Names: danbooru-login  danbooru-key  gelbooru-user  gelbooru-key  rule34-user  rule34-key
# Files go in ~/.config/sekaipop/booru/, readable by you only. Then reload the plugins:
#   qs -c sekaipop ipc call plugins reload
# The value is asked for rather than taken as an argument, so it stays out of the shell's
# history and out of `ps`.

dir="${HOME}/.config/sekaipop/booru"
names="danbooru-login danbooru-key gelbooru-user gelbooru-key rule34-user rule34-key"

known() {
    for n in $names; do [ "$n" = "$1" ] && return 0; done
    return 1
}

if [ $# -eq 0 ]; then
    for n in $names; do
        if [ -s "$dir/$n" ]; then echo "  set      $n"; else echo "  not set  $n"; fi
    done
    echo
    echo "set-key.sh NAME to save one, --import to take them from expressive-pC, --remove NAME to forget one."
    exit 0
fi

if [ "$1" = "--import" ]; then
    shift
    src="$HOME/.config/illogical-impulse/config.json"
    force=""
    for a in "$@"; do
        if [ "$a" = "--force" ]; then force=1; else src="$a"; fi
    done
    command -v python3 >/dev/null 2>&1 || { echo "python3 is needed for --import." >&2; exit 1; }
    [ -f "$src" ] || { echo "No config file at $src" >&2; exit 1; }
    # The values go from one file to another and are never printed. A name that is already
    # saved is kept (--force replaces it).
    python3 - "$src" "$dir" "$force" <<'PY'
import json, os, sys

src, outdir, force = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
try:
    with open(src, encoding="utf-8") as f:
        data = json.load(f)
except (OSError, ValueError) as e:
    print("Could not read " + src + ": " + str(e), file=sys.stderr)
    sys.exit(1)

def dig(d, *path):
    for k in path:
        if not isinstance(d, dict):
            return None
        d = d.get(k)
    return d

# The file is the shell's options; some versions nest them under "options".
booru = dig(data, "sidebar", "booru") or dig(data, "options", "sidebar", "booru")
if not isinstance(booru, dict):
    print("No sidebar.booru section in " + src + ": nothing to import.")
    sys.exit(0)

wanted = [
    ("gelbooru-user", ("gelbooru", "userId")),
    ("gelbooru-key", ("gelbooru", "apiKey")),
    ("rule34-user", ("rule34", "userId")),
    ("rule34-key", ("rule34", "apiKey")),
    ("danbooru-login", ("danbooru", "login")),
    ("danbooru-key", ("danbooru", "apiKey")),
]
os.makedirs(outdir, mode=0o700, exist_ok=True)
os.chmod(outdir, 0o700)
done = kept = 0
for name, path in wanted:
    v = dig(booru, *path)
    v = str(v).strip() if isinstance(v, (str, int)) and not isinstance(v, bool) else ""
    if v == "" or v == "[unset]" or "\n" in v or "\r" in v:
        continue
    target = os.path.join(outdir, name)
    if os.path.isfile(target) and os.path.getsize(target) > 0 and not force:
        print("  kept      " + name + " (already saved)")
        kept += 1
        continue
    fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(v)
    os.chmod(target, 0o600)
    print("  imported  " + name)
    done += 1
if done == 0 and kept == 0:
    print("Nothing set in the booru section of " + src + ".")
else:
    print("Imported " + str(done) + ", kept " + str(kept) + ".")
    if done:
        print("Now: qs -c sekaipop ipc call plugins reload")
PY
    exit $?
fi

if [ "$1" = "--remove" ]; then
    known "$2" || { echo "Unknown name: $2 (one of: $names)" >&2; exit 2; }
    rm -f "$dir/$2" && echo "Removed $2."
    exit 0
fi

name="$1"
known "$name" || { echo "Unknown name: $name (one of: $names)" >&2; exit 2; }

if [ -t 0 ]; then
    printf '%s: ' "$name" >&2
    case "$name" in
        *-key)
            trap 'stty echo 2>/dev/null' EXIT INT TERM
            stty -echo 2>/dev/null
            IFS= read -r value
            stty echo 2>/dev/null
            trap - EXIT INT TERM
            printf '\n' >&2
            ;;
        *) IFS= read -r value ;;
    esac
else
    IFS= read -r value
fi

# One line, no stray spaces.
value=$(printf '%s' "$value" | tr -d '\r\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
[ -n "$value" ] || { echo "Nothing entered: nothing saved." >&2; exit 1; }

umask 077
mkdir -p "$dir" && chmod 700 "$dir" || exit 1
printf '%s' "$value" > "$dir/$name" || exit 1
chmod 600 "$dir/$name"
echo "Saved $name."
echo "Now: qs -c sekaipop ipc call plugins reload"
